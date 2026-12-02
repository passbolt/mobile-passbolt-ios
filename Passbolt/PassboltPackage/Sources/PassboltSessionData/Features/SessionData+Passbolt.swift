//
// Passbolt - Open source password manager for teams
// Copyright (c) 2021 Passbolt SA
//
// This program is free software: you can redistribute it and/or modify it under the terms of the GNU Affero General
// Public License (AGPL) as published by the Free Software Foundation version 3.
//
// The name "Passbolt" is a registered trademark of Passbolt SA, and Passbolt SA hereby declines to grant a trademark
// license to "Passbolt" pursuant to the GNU Affero General Public License version 3 Section 7(e), without a separate
// agreement with Passbolt SA.
//
// This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License along with this program. If not,
// see GNU Affero General Public License v3 (http://www.gnu.org/licenses/agpl-3.0.html).
//
// @copyright     Copyright (c) Passbolt SA (https://www.passbolt.com)
// @license       https://opensource.org/licenses/AGPL-3.0 AGPL License
// @link          https://www.passbolt.com Passbolt (tm)
// @since         v1.0
//

import DatabaseOperations
import FeatureScopes
import Features
import Metadata
import NetworkOperations
import OSFeatures
import Resources
import Session
import SessionData

import struct Foundation.Data
import struct Foundation.URL

extension SessionData {

  @MainActor fileprivate static func load(
    features: Features
  ) throws -> Self {
    let configuration: SessionConfiguration = try features.sessionConfiguration()
    let account: Account = try features.sessionAccount()

    let time: OSTime = features.instance()
    let session: Session = try features.instance()
    let preferences: OSPreferences = features.instance()

    let usersStoreDatabaseOperation: UsersStoreDatabaseOperation = try features.instance()
    let userGroupsStoreDatabaseOperation: UserGroupsStoreDatabaseOperation = try features.instance()
    let resourceFoldersStoreDatabaseOperation: ResourceFoldersStoreDatabaseOperation = try features.instance()
    let usersFetchNetworkOperation: UsersFetchNetworkOperation = try features.instance()
    let userGroupsFetchNetworkOperation: UserGroupsFetchNetworkOperation = try features.instance()
    let resourceFoldersFetchNetworkOperation: ResourceFoldersFetchNetworkOperation = try features.instance()
    let metadataKeysService: MetadataKeysService = try features.instance()
    let metadataSettings: MetadataSettingsService = try features.instance()
    let resourceUpdater: ResourceUpdater = try features.instance()
    let resourcesListFetchDatabaseOperation: ResourcesListFetchDatabaseOperation = try features.instance()
    let passkeysFetchDatabaseOperation: PasskeysFetchDatabaseOperation = try features.instance()
    let credentialIdentityStore: OSCredentialIdentityStore = features.instance()
    let serverConfigurationFetchNetworkOperation: ServerConfigurationFetchNetworkOperation = try features.instance()

    // when diffing endpoint becomes available
    // we could store last update time and reuse it to avoid
    // fetching all the data when initializing
    let lastUpdate: Variable<Timestamp> = .init(initial: 0)
    // `nil` = idle, `.some(fraction)` = refreshing at that progress. One stream carries both the
    // "is refreshing" flag and the determinate progress (see `SessionData.refreshProgress`).
    let refreshProgress: Variable<Double?> = .init(initial: .none)

    let refreshTask: CriticalState<Task<Void, Error>?> = .init(.none)
    let usersAndGroupsRefreshTask: CriticalState<Task<Void, Error>?> = .init(.none)
    // configuration of the session scope is fixed at sign in, the refresh keeps this value current
    let passkeysInterceptionEnabled: CriticalState<Bool> = .init(configuration.passkeys.interceptionEnabled)

    Task {  // initial refresh after loading
      do {
        try await refreshIfNeeded()
      }
      catch {
        error.logged()
      }
    }

    /// Publishes a refresh step's progress. `fraction` is how far the step itself has advanced
    /// (`1` = done; paginated steps pass `pagesDone / totalPages`).
    ///
    /// Forward-only and applied only while a refresh is active (`refreshProgress != nil`), so each
    /// stage — including the concurrently-run `prepareMetadata` — can report independently without
    /// moving the bar backwards or resurrecting it after the run finished.
    @Sendable nonisolated func reportRefreshProgress(_ step: RefreshStep, fraction: Double = 1) {
      let target: Double = step.fraction(fraction)
      refreshProgress.mutate { (value: inout Double?) in
        guard let current: Double = value
        else { return }  // idle — ignore late reports
        value = max(current, target)
      }
    }

    // Fetch and store are split so `refreshIfNeeded` can run the (independent) network fetches
    // concurrently while keeping the stores in FK order (users → groups → folders → resources).

    @Sendable nonisolated func refreshUsers(_ fetchedUsers: Array<UserDTO>) async throws {
      Diagnostics.logger.info("Storing users data...")
      do {
        try await usersStoreDatabaseOperation(fetchedUsers.compactMap(\.asFilteredDSO))
        Diagnostics.logger.info("...users data store finished!")
      }
      catch {
        Diagnostics.logger.info("...users data store failed!")
        throw error
      }
      reportRefreshProgress(.users)
    }

    @Sendable nonisolated func refreshUserGroups(_ fetchedUserGroups: Array<UserGroupDTO>) async throws {
      Diagnostics.logger.info("Storing user groups data...")
      do {
        try await userGroupsStoreDatabaseOperation(fetchedUserGroups)
        Diagnostics.logger.info("...user groups data store finished!")
      }
      catch {
        Diagnostics.logger.info("...user groups data store failed!")
        throw error
      }
      reportRefreshProgress(.userGroups)
    }

    /// Fetches folders only when the feature is enabled; returns an empty set (and skips every request)
    /// otherwise, so the concurrent fetch is always safe to start.
    ///
    /// Paginated by `ResourceFoldersFetch`, which owns the completeness rules the single-shot store
    /// depends on: it deletes every folder absent from its input, so a set that cannot be shown to be
    /// complete fails the refresh instead of being stored.
    @Sendable nonisolated func fetchFolders() async throws -> Array<ResourceFolderDTO> {
      guard configuration.folders.enabled
      else {
        Diagnostics.logger.info("Fetching folders skipped, feature disabled!")
        return []
      }

      let foldersFetch: ResourceFoldersFetch = .init(
        configuration: isInApplicationContext ? .application : .extension,
        fetchPage: { (pagination: PaginationData) async throws -> ResourceFoldersFetchNetworkOperationResult in
          try await resourceFoldersFetchNetworkOperation(pagination)
        },
        reportProgress: { (fraction: Double) in
          // Paginated step: fills its equal-weight segment as pages arrive.
          reportRefreshProgress(.folders, fraction: fraction)
        }
      )
      return try await foldersFetch.execute()
    }

    @Sendable nonisolated func refreshFolders(_ fetchedFolders: Array<ResourceFolderDTO>) async throws {
      // Folders left untouched when disabled — never store an empty set — but the step still reports
      // as completed so a skipped feature-flagged step advances the bar (matching the Android model).
      if configuration.folders.enabled {
        Diagnostics.logger.info("Storing folders data...")
        do {
          try await resourceFoldersStoreDatabaseOperation(fetchedFolders)
          Diagnostics.logger.info("...folders data store finished!")
        }
        catch {
          Diagnostics.logger.info("...folders data store failed!")
          throw error
        }
      }
      reportRefreshProgress(.folders)
    }

    /// Fetches metadata settings and initializes metadata keys. Independent of users/groups/folders, so
    /// it is run concurrently with them; it must complete before resources are decrypted.
    @Sendable nonisolated func prepareMetadata() async throws {
      if configuration.metadata.enabled {
        try await metadataSettings.fetchSettings()
        try await metadataKeysService.initialize()
      }
      // Reports as completed even when disabled; `reportRefreshProgress` is forward-only, so this
      // concurrently-run step can land here in any order without moving the bar backwards.
      reportRefreshProgress(.metadata)
    }

    @Sendable nonisolated func refreshResources() async throws {
      Diagnostics.logger.info("Refreshing resources data...")
      do {
        try await resourceUpdater.updateResources(
          isInApplicationContext ? .application : .extension
        ) { (fraction: Double) in
          // Paginated step: fills its equal-weight segment as pages are processed.
          reportRefreshProgress(.resources, fraction: fraction)
        }
        Diagnostics.logger.info("...resources data refresh finished!")
      }
      catch {
        Diagnostics.logger.info("...resources data refresh failed!")
        throw error
      }
    }

    /// Passkeys are registered from metadata only, no secret is needed.
    /// Passkeys of the Passbolt server itself are skipped, signing them is refused,
    /// so the system sheet must not offer them.
    @Sendable nonisolated func loadPasskeyIdentities() async throws
      -> Array<OSCredentialIdentityStore.CredentialIdentity>
    {
      // switched off by the administrator, the system must not offer passkeys of this account
      guard passkeysInterceptionEnabled.get()
      else { return .init() }

      return try await passkeysFetchDatabaseOperation()
        .filter { (item: PasskeyCredentialDSV) -> Bool in
          !account.isServer(relyingPartyID: item.passkey.relyingPartyID)
        }
        .map {
          (item: PasskeyCredentialDSV) -> OSCredentialIdentityStore.CredentialIdentity in
          .passkey(
            relyingPartyID: item.passkey.relyingPartyID,
            userName: item.passkey.userName,
            credentialID: item.passkey.credentialID,
            userHandle: item.passkey.userHandle,
            recordIdentifier: CredentialRecordIdentifier(
              accountID: account.localID,
              resourceID: item.resourceID
            )
            .rawValue
          )
        }
    }

    @Sendable nonisolated func refreshAutofillIdentities() async {
      do {
        let otpResources: Array<ResourceListItemDSV> = try await resourcesListFetchDatabaseOperation(
          .init(
            sorting: .nameAlphabetically,
            includedTypeSlugs: ResourceSpecification.Slug.allTOTPTypes
          )
        )
        // one identity for each distinct domain of all resource URIs
        let otpIdentities: Array<OSCredentialIdentityStore.CredentialIdentity> = otpResources.flatMap {
          (resource: ResourceListItemDSV) -> Array<OSCredentialIdentityStore.CredentialIdentity> in
          let domains: OrderedSet<String> = .init(resource.uris.compactMap(autofillDomain(from:)))
          return domains.map { (domain: String) -> OSCredentialIdentityStore.CredentialIdentity in
            .oneTimeCode(
              domain: domain,
              label: resource.name,
              recordIdentifier: CredentialRecordIdentifier(
                accountID: account.localID,
                resourceID: resource.id
              )
              .rawValue
            )
          }
        }
        let passkeyIdentities: Array<OSCredentialIdentityStore.CredentialIdentity> = try await loadPasskeyIdentities()
        // session might be closed or switched while refreshing,
        // identities of an account that is no longer signed in must not reach the store
        guard
          !Task.isCancelled,
          let currentAccount: Account = try? await session.currentAccount(),
          currentAccount.localID == account.localID
        else {
          Diagnostics.logger.info("Skipping autofill identities of inactive session.")
          return
        }
        // replacing clears the whole store, all identity kinds have to be registered at once
        await credentialIdentityStore.replaceIdentities(otpIdentities + passkeyIdentities)
        preferences.save(account.localID, for: .autofillIdentitiesOwner)
        Diagnostics.logger.info(
          "Registered \(otpIdentities.count) one-time code and \(passkeyIdentities.count) passkey autofill identities."
        )
      }
      catch {
        error.logged()
      }
    }

    @Sendable nonisolated func refreshPasskeysInterception() async {
      let enabled: Bool
      do {
        let serverConfiguration: ServerConfiguration = try await serverConfigurationFetchNetworkOperation()
        // servers without the setting intercept passkeys, as the server default does
        enabled = serverConfiguration.plugins.passkeyResources?.interceptionEnabled ?? true
      }
      catch {
        error.logged()
        return
      }
      let changed: Bool = passkeysInterceptionEnabled.access { (current: inout Bool) -> Bool in
        defer { current = enabled }
        return current != enabled
      }
      if changed {
        await refreshAutofillIdentities()
      }  // else identities are refreshed with the rest of the data
    }

    /// Users and user groups only - everything a recipient picker needs, without the cost of a full refresh.
    ///
    /// Deduplicated the same way `refreshIfNeeded` is: a full refresh already in flight covers both stores and is
    /// awaited instead, and concurrent callers share a single partial refresh. A full refresh started *after* this
    /// one began still overlaps it - both write the same server state through upserts, so the outcome is the same.
    @Sendable nonisolated func refreshUsersAndGroups() async throws {
      if let runningRefresh: Task<Void, Error> = refreshTask.get() {
        return try await runningRefresh.value
      }

      let task: Task<Void, Error> =
        usersAndGroupsRefreshTask
        .access { (task: inout Task<Void, Error>?) -> Task<Void, Error> in
          if let runningTask: Task<Void, Error> = task {
            return runningTask
          }
          else {
            let runningTask: Task<Void, Error> = session.execute {
              defer {
                usersAndGroupsRefreshTask.access { task in
                  task = .none
                }
              }
              // Fetches are independent, so they overlap on the wire; the stores keep the FK order
              // (users → groups) the full refresh keeps.
              async let fetchedUsers: Array<UserDTO> = usersFetchNetworkOperation()
              async let fetchedUserGroups: Array<UserGroupDTO> = userGroupsFetchNetworkOperation()

              try await refreshUsers(fetchedUsers)
              try await refreshUserGroups(fetchedUserGroups)
            }
            task = runningTask
            return runningTask
          }
        }

      return try await task.value
    }

    @Sendable nonisolated func updateResource(_ resource: ResourceDTO) async throws {
      try await session.execute {
        try await resourceUpdater.updateResource(resource)
        lastUpdate.mutate { (lastUpdate: inout Timestamp) in
          lastUpdate = time.timestamp()
        }
        await refreshAutofillIdentities()
      }
      .value
    }

    @Sendable nonisolated func refreshIfNeeded() async throws {
      let task: Task<Void, Error> = refreshTask.access { (task: inout Task<Void, Error>?) -> Task<Void, Error> in
        if let runningTask: Task<Void, Error> = task {
          return runningTask
        }
        else {
          // Enter the active state at 0 progress (this is the only backwards move — a fresh start).
          refreshProgress.assign(.some(0))
          let runningTask: Task<Void, Error> = session.execute {
            defer {
              refreshTask.access { task in
                task = .none
              }
              // Back to idle regardless of how the body terminated (success pins 1.0 just before this).
              refreshProgress.assign(.none)
            }
            // when diffing endpoint becomes available
            // there should be some additional logic
            // to selectively update database data
            //
            // The refresh fetches are independent (no fetch consumes another's response), so start them
            // concurrently — they overlap on the wire — then store in FK order (users → groups → folders
            // → resources). Metadata prep (settings + the RSA key init, the largest non-resource cost) is
            // independent too, so it overlaps the whole store chain; only the brief SessionActor request
            // prep and the DB stores themselves serialize.
            async let fetchedUsers: Array<UserDTO> = usersFetchNetworkOperation()
            async let fetchedUserGroups: Array<UserGroupDTO> = userGroupsFetchNetworkOperation()
            async let fetchedFolders: Array<ResourceFolderDTO> = fetchFolders()
            async let preparedMetadata: Void = prepareMetadata()
            // unstructured, a failure of the other steps must not cancel it, a changed setting still updates identities
            let passkeysInterceptionRefresh: Task<Void, Never> = .init {
              await refreshPasskeysInterception()
            }

            try await refreshUsers(fetchedUsers)
            try await refreshUserGroups(fetchedUserGroups)
            try await refreshFolders(fetchedFolders)
            // Metadata keys must be ready before resources are decrypted.
            try await preparedMetadata
            try await refreshResources()
            // identities follow the current setting, a change is applied without signing in again
            await passkeysInterceptionRefresh.value
            await refreshAutofillIdentities()

            if configuration.metadata.enabled {
              try await metadataKeysService.sendSessionKeys()
            }
            // when diffing endpoint becomes available
            // we should use server time instead
            lastUpdate.mutate { (lastUpdate: inout Timestamp) in
              lastUpdate = time.timestamp()
            }
            // Final step; reported even when metadata is disabled (skipped counts as completed), so
            // a successful refresh pins progress to 1.0 before the defer returns it to idle.
            reportRefreshProgress(.sessionKeys)
          }
          // Return to idle on completion regardless of how the task body terminated, in case the
          // body threw before the defer above ran.
          Task { @Sendable in
            _ = try? await runningTask.value
            refreshProgress.assign(.none)
          }
          task = runningTask
          return runningTask
        }
      }

      return try await task.value
    }

    return Self(
      lastUpdate: lastUpdate.asAnyUpdatable(),
      refreshProgress: refreshProgress.asAnyUpdatable(),
      refreshIfNeeded: refreshIfNeeded,
      refreshUsersAndGroups: refreshUsersAndGroups,
      updateResource: updateResource,
      passkeysInterceptionEnabled: { () -> Bool in
        passkeysInterceptionEnabled.get()
      }
    )
  }
}

extension FeaturesRegistry {

  internal mutating func usePassboltSessionData() {
    self.use(
      .lazyLoaded(
        SessionData.self,
        load: SessionData.load(features:)
      ),
      in: SessionScope.self
    )
  }
}

extension ResourceUpdater.Configuration {

  fileprivate static let application: Self = .init(
    maximumChunkSize: 5_000,
    maximumConcurrentTasks: 5,
    maximumConcurrentDecryptions: 4
  )

  fileprivate static let `extension`: Self = .init(
    maximumChunkSize: 3_000,
    maximumConcurrentTasks: 5,
    maximumConcurrentDecryptions: 4
  )
}

/// The top-level steps of a full refresh, each owning an equal `1 / allCases.count` slice of the
/// progress bar (the Android model). A step's progress is `(index + stepFraction) / total`, so
/// completing step *k* pins the bar at `(k + 1) / total`; paginated steps fill their own slice
/// gradually via `stepFraction = pagesDone / totalPages`. Feature-flagged steps that don't run
/// still report as completed, so the bar simply jumps forward.
///
/// Order defines the slice each step occupies. iOS decomposes the refresh into fewer requests than
/// Android (e.g. metadata setup is one step here), so the step count differs while the model — equal
/// weight, skipped-counts-as-done, paginated-fill — matches.
// Internal (not private) so the equal-step math can be unit-tested directly.
internal enum RefreshStep: Int, CaseIterable {

  case users
  case userGroups
  case folders  // paginated
  case metadata
  case resources  // paginated
  case sessionKeys

  /// Progress fraction (`0...1`) once this step has advanced by `stepFraction`
  /// (`1` = done; paginated steps pass `pagesDone / totalPages`).
  internal func fraction(_ stepFraction: Double) -> Double {
    let clamped: Double = min(max(stepFraction, 0.0), 1.0)
    return (Double(self.rawValue) + clamped) / Double(Self.allCases.count)
  }
}

/// Extracts the domain used for autofill matching, accepting URLs stored without a scheme.
private func autofillDomain(
  from url: String
) -> String? {
  let urlString: String = url.contains("://") ? url : "https://\(url)"
  guard let host: String = URL(string: urlString)?.host(), !host.isEmpty
  else { return .none }
  // hosts are case insensitive, lowercased to register each domain once
  return host.lowercased()
}
