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

import CoreTest
import Metadata
import TestExtensions

@testable import PassboltSessionData

// swift-format-ignore: AlwaysUseLowerCamelCase
final class SessionDataAutofillIdentitiesTests: FeaturesTestCase {

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    register(
      { $0.usePassboltSessionData() },
      for: SessionData.self
    )
    // every full refresh reads the passkey setting again
    patch(
      \ServerConfigurationFetchNetworkOperation.execute,
      with: always(ServerConfiguration.mock_default)
    )
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default.with { $0.metadata = .init(enabled: false) }
      )
    )
    patch(
      \UsersFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \UsersStoreDatabaseOperation.execute,
      with: always(Void())
    )
    patch(
      \UserGroupsFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \UserGroupsStoreDatabaseOperation.execute,
      with: always(Void())
    )
    patch(
      \OSTime.timestamp,
      with: always(0)
    )
    patch(
      \ResourceTypesFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \ResourceTypesStoreDatabaseOperation.execute,
      with: always(Void())
    )
    patch(
      \MetadataKeysService.cleanupDecryptionCache,
      with: always(Void())
    )
    patch(
      \ResourceUpdater.updateResources,
      with: { _, _ in }
    )
    patch(
      \Session.execute,
      with: { .init(operation: $0) }
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always([])
    )
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: always(Void())
    )
    patch(
      \PasskeysFetchDatabaseOperation.execute,
      with: always([])
    )
    patch(
      \Session.currentAccount,
      with: always(Account.mock_ada)
    )
    patch(
      \OSPreferences.save,
      with: always(Void())
    )
  }

  func test_refreshIfNeeded_doesNotRegisterIdentities_whenSessionAccountChangedDuringRefresh() async throws {
    patch(
      \Session.currentAccount,
      with: always(Account.mock_frances)
    )
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (_: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        XCTFail("Identities of a closed session must not be written to the store")
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()
  }

  func test_refreshIfNeeded_doesNotRegisterIdentities_whenSessionClosedDuringRefresh() async throws {
    patch(
      \Session.currentAccount,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (_: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        XCTFail("Identities of a closed session must not be written to the store")
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()
  }

  func test_refreshIfNeeded_storesIdentitiesOwner_afterRegisteringIdentities() async throws {
    let savedOwner: CriticalState<String?> = .init(.none)
    patch(
      \OSPreferences.save,
      with: { (value: Sendable, key: OSPreferences.Key) in
        guard key == .autofillIdentitiesOwner else { return }
        savedOwner.access { (stored: inout String?) in
          stored = value as? String
        }
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertEqual(savedOwner.get(\.self), Account.mock_ada.localID.rawValue)
  }

  func test_refreshIfNeeded_registersIdentities_forResourcesWithHost() async throws {
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always(
        [
          .mockTOTP(id: .mock_1, name: "With scheme", uris: ["https://sub.example.com/login?a=b"]),
          .mockTOTP(id: .mock_2, name: "Without scheme", uris: ["example.org/path"]),
          .mockTOTP(id: .mock_3, name: "Without URL", uris: []),
          .mockTOTP(id: .mock_3, name: "Without host", uris: [""]),
        ]
      )
    )
    let registered: CriticalState<Array<OSCredentialIdentityStore.CredentialIdentity>?> = .init(.none)
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (identities: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        registered.access { (stored: inout Array<OSCredentialIdentityStore.CredentialIdentity>?) in
          stored = identities
        }
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertEqual(
      registered.get(\.self),
      [
        .oneTimeCode(
          domain: "sub.example.com",
          label: "With scheme",
          recordIdentifier: CredentialRecordIdentifier(
            accountID: Account.mock_ada.localID,
            resourceID: .mock_1
          )
          .rawValue
        ),
        .oneTimeCode(
          domain: "example.org",
          label: "Without scheme",
          recordIdentifier: CredentialRecordIdentifier(
            accountID: Account.mock_ada.localID,
            resourceID: .mock_2
          )
          .rawValue
        ),
      ],
      "Only resources with a host in their URL are registered, a missing scheme is accepted"
    )
  }

  func test_refreshIfNeeded_registersIdentity_forEachDistinctDomainOfResourceURIs() async throws {
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always(
        [
          .mockTOTP(
            id: .mock_1,
            name: "Multiple URIs",
            uris: [
              "https://example.com",
              "https://example.com/login",
              "https://EXAMPLE.com",
              "accounts.example.org",
              "",
            ]
          )
        ]
      )
    )
    let registered: CriticalState<Array<OSCredentialIdentityStore.CredentialIdentity>?> = .init(.none)
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (identities: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        registered.access { (stored: inout Array<OSCredentialIdentityStore.CredentialIdentity>?) in
          stored = identities
        }
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertEqual(
      registered.get(\.self),
      [
        .oneTimeCode(
          domain: "example.com",
          label: "Multiple URIs",
          recordIdentifier: CredentialRecordIdentifier(
            accountID: Account.mock_ada.localID,
            resourceID: .mock_1
          )
          .rawValue
        ),
        .oneTimeCode(
          domain: "accounts.example.org",
          label: "Multiple URIs",
          recordIdentifier: CredentialRecordIdentifier(
            accountID: Account.mock_ada.localID,
            resourceID: .mock_1
          )
          .rawValue
        ),
      ],
      "Each distinct domain is registered once regardless of case, URIs without a host are skipped"
    )
  }

  func test_refreshIfNeeded_fetchesOnlyTOTPResources_forIdentities() async throws {
    let requestedTypes: CriticalState<Array<Set<ResourceSpecification.Slug>?>> = .init(.init())
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (filter: ResourcesDatabaseFilter) -> Array<ResourceListItemDSV> in
        requestedTypes.access { (types: inout Array<Set<ResourceSpecification.Slug>?>) in
          types.append(filter.includedTypeSlugs)
        }
        return []
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    // the initial refresh started on load may run separately, so identities can be refreshed more than once
    XCTAssertFalse(requestedTypes.get(\.self).isEmpty)
    // passkeys come from their own query
    XCTAssertTrue(
      requestedTypes.get(\.self)
        .allSatisfy { (types: Set<ResourceSpecification.Slug>?) -> Bool in
          types == ResourceSpecification.Slug.allTOTPTypes
        }
    )
  }

  func test_refreshIfNeeded_registersPasskeyIdentities_afterOneTimeCodes() async throws {
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always([.mockTOTP(id: .mock_1, name: "TOTP", uris: ["https://example.com"])])
    )
    patch(
      \PasskeysFetchDatabaseOperation.execute,
      with: always(
        [
          PasskeyCredentialDSV(
            resourceID: .mock_2,
            name: "webauthn.io",
            passkey: .init(
              relyingPartyID: "webauthn.io",
              credentialID: Data([0x01, 0x02]),
              userHandle: Data([0xFB, 0xFF]),
              userName: "alice"
            )
          )
        ]
      )
    )
    let registered: CriticalState<Array<OSCredentialIdentityStore.CredentialIdentity>?> = .init(.none)
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (identities: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        registered.access { (stored: inout Array<OSCredentialIdentityStore.CredentialIdentity>?) in
          stored = identities
        }
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertEqual(
      registered.get(\.self),
      [
        .oneTimeCode(
          domain: "example.com",
          label: "TOTP",
          recordIdentifier: CredentialRecordIdentifier(
            accountID: Account.mock_ada.localID,
            resourceID: .mock_1
          )
          .rawValue
        ),
        .passkey(
          relyingPartyID: "webauthn.io",
          userName: "alice",
          credentialID: Data([0x01, 0x02]),
          userHandle: Data([0xFB, 0xFF]),
          recordIdentifier: CredentialRecordIdentifier(
            accountID: Account.mock_ada.localID,
            resourceID: .mock_2
          )
          .rawValue
        ),
      ],
      "One-time codes and passkeys are registered together in one replacement"
    )
  }

  func test_refreshIfNeeded_skipsPasskeyIdentities_ofOwnPassboltServer() async throws {
    patch(
      \PasskeysFetchDatabaseOperation.execute,
      with: always(
        [
          PasskeyCredentialDSV(
            resourceID: .mock_1,
            name: "passbolt.com",
            passkey: .init(
              relyingPartyID: "PASSBOLT.com",
              credentialID: Data([0x01]),
              userHandle: Data([0xFB]),
              userName: "ada"
            )
          ),
          PasskeyCredentialDSV(
            resourceID: .mock_2,
            name: "webauthn.io",
            passkey: .init(
              relyingPartyID: "webauthn.io",
              credentialID: Data([0x02]),
              userHandle: Data([0xFF]),
              userName: "alice"
            )
          ),
        ]
      )
    )
    let registered: CriticalState<Array<OSCredentialIdentityStore.CredentialIdentity>?> = .init(.none)
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (identities: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        registered.access { (stored: inout Array<OSCredentialIdentityStore.CredentialIdentity>?) in
          stored = identities
        }
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertEqual(
      registered.get(\.self),
      [
        .passkey(
          relyingPartyID: "webauthn.io",
          userName: "alice",
          credentialID: Data([0x02]),
          userHandle: Data([0xFF]),
          recordIdentifier: CredentialRecordIdentifier(
            accountID: Account.mock_ada.localID,
            resourceID: .mock_2
          )
          .rawValue
        )
      ],
      "Signing is refused for the Passbolt server, so its passkeys are not offered in the system sheet"
    )
  }

  func test_refreshIfNeeded_doesNotReplaceIdentities_whenFetchingPasskeysFails() async throws {
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always([.mockTOTP(id: .mock_1, name: "TOTP", uris: ["https://example.com"])])
    )
    patch(
      \PasskeysFetchDatabaseOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (_: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        XCTFail("Replacing without passkeys would remove them from the store")
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()
  }

  func test_updateResource_registersIdentities_ofUpdatedData() async throws {
    patch(
      \ResourceUpdater.updateResource,
      with: always(Void())
    )
    patch(
      \PasskeysFetchDatabaseOperation.execute,
      with: always(
        [
          PasskeyCredentialDSV(
            resourceID: .mock_2,
            name: "webauthn.io",
            passkey: .init(
              relyingPartyID: "webauthn.io",
              credentialID: Data([0x01, 0x02]),
              userHandle: Data([0xFB, 0xFF]),
              userName: "alice"
            )
          )
        ]
      )
    )
    let registered: CriticalState<Array<OSCredentialIdentityStore.CredentialIdentity>?> = .init(.none)
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (identities: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        registered.access { (stored: inout Array<OSCredentialIdentityStore.CredentialIdentity>?) in
          stored = identities
        }
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.updateResource(.mock_1)

    // a newly registered passkey is suggested without waiting for a full refresh
    XCTAssertEqual(registered.get(\.self)?.count, 1)
  }

  func test_refreshIfNeeded_doesNotRegisterIdentities_whenResourcesRefreshFails() async throws {
    patch(
      \ResourceUpdater.updateResources,
      with: { _, _ in
        throw MockIssue.error()
      }
    )
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (_: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        XCTFail("Identities must not be replaced after a failed resources refresh")
      }
    )

    let feature: SessionData = try self.testedInstance()
    await verifyIf(
      try await feature.refreshIfNeeded(),
      throws: MockIssue.self
    )
  }

  func test_refreshIfNeeded_succeeds_whenFetchingIdentitiesFails() async throws {
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (_: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        XCTFail("Identities must stay unchanged when they could not be read")
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()
  }

  func test_refreshIfNeeded_registersOnlyOneTimeCodeIdentities_whenPasskeysInterceptionDisabled() async throws {
    patch(
      \ServerConfigurationFetchNetworkOperation.execute,
      with: always(
        ServerConfiguration.mock_default.with { (configuration: inout ServerConfiguration) in
          configuration.plugins.passkeyResources = .init(interceptionEnabled: false)
        }
      )
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always([.mockTOTP(id: .mock_1, name: "TOTP", uris: ["https://example.com"])])
    )
    patch(
      \PasskeysFetchDatabaseOperation.execute,
      with: always([PasskeyCredentialDSV.mock_webauthn])
    )
    let registered: CriticalState<Array<OSCredentialIdentityStore.CredentialIdentity>?> = .init(.none)
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (identities: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        registered.set(identities)
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertEqual(
      registered.get(\.self),
      [
        .oneTimeCode(
          domain: "example.com",
          label: "TOTP",
          recordIdentifier: CredentialRecordIdentifier(
            accountID: Account.mock_ada.localID,
            resourceID: .mock_1
          )
          .rawValue
        )
      ],
      "Passkeys switched off by the administrator are removed from the store, one-time codes stay"
    )
    XCTAssertFalse(feature.passkeysInterceptionEnabled())
  }

  func test_refreshIfNeeded_registersPasskeyIdentities_whenInterceptionEnabledDuringSession() async throws {
    // signed in while the setting was off
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default.with { (configuration: inout SessionConfiguration) in
          configuration.metadata = .init(enabled: false)
          configuration.passkeys = .init(interceptionEnabled: false)
        }
      )
    )
    patch(
      \PasskeysFetchDatabaseOperation.execute,
      with: always([PasskeyCredentialDSV.mock_webauthn])
    )
    let registered: CriticalState<Array<OSCredentialIdentityStore.CredentialIdentity>?> = .init(.none)
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (identities: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        registered.set(identities)
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertEqual(
      registered.get(\.self),
      [
        .passkey(
          relyingPartyID: "webauthn.io",
          userName: "alice",
          credentialID: Data([0x01, 0x02]),
          userHandle: Data([0xFB, 0xFF]),
          recordIdentifier: CredentialRecordIdentifier(
            accountID: Account.mock_ada.localID,
            resourceID: .mock_2
          )
          .rawValue
        )
      ],
      "A setting switched back on applies with the next refresh, without signing in again"
    )
    XCTAssertTrue(feature.passkeysInterceptionEnabled())
  }

  func test_refreshIfNeeded_keepsPasskeysInterceptionSetting_whenFetchingSettingsFails() async throws {
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default.with { (configuration: inout SessionConfiguration) in
          configuration.metadata = .init(enabled: false)
          configuration.passkeys = .init(interceptionEnabled: false)
        }
      )
    )
    let fetches: CriticalState<Int> = .init(0)
    patch(
      \ServerConfigurationFetchNetworkOperation.execute,
      with: { (_: Void) -> ServerConfiguration in
        fetches.access { (count: inout Int) in count += 1 }
        throw MockIssue.error()
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertGreaterThan(fetches.get(\.self), 0, "The refresh should read the setting again")
    XCTAssertFalse(
      feature.passkeysInterceptionEnabled(),
      "A failed fetch must not switch passkeys back on"
    )
  }

  func test_refreshIfNeeded_removesPasskeyIdentities_whenInterceptionDisabled_andResourcesRefreshFails() async throws {
    patch(
      \ServerConfigurationFetchNetworkOperation.execute,
      with: always(
        ServerConfiguration.mock_default.with { (configuration: inout ServerConfiguration) in
          configuration.plugins.passkeyResources = .init(interceptionEnabled: false)
        }
      )
    )
    patch(
      \ResourceUpdater.updateResources,
      with: { _, _ in
        throw MockIssue.error()
      }
    )
    patch(
      \PasskeysFetchDatabaseOperation.execute,
      with: always([PasskeyCredentialDSV.mock_webauthn])
    )
    let replaced: XCTestExpectation = expectation(description: "Identities replaced without passkeys")
    replaced.assertForOverFulfill = false
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (identities: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        XCTAssertEqual(identities, [], "Passkeys switched off must leave the store")
        replaced.fulfill()
      }
    )

    let feature: SessionData = try self.testedInstance()
    await verifyIf(
      try await feature.refreshIfNeeded(),
      throws: MockIssue.self
    )

    await fulfillment(of: [replaced], timeout: 1.0)
  }
}

extension ResourceListItemDSV {

  fileprivate static func mockTOTP(
    id: Resource.ID,
    name: String,
    uris: Array<String>
  ) -> Self {
    .init(
      id: id,
      type: .mock_totp,
      permission: .owner,
      parentFolderID: .none,
      name: name,
      username: .none,
      uris: uris,
      icon: .none
    )
  }
}

extension PasskeyCredentialDSV {

  fileprivate static let mock_webauthn: Self = .init(
    resourceID: .mock_2,
    name: "webauthn.io",
    passkey: .init(
      relyingPartyID: "webauthn.io",
      credentialID: Data([0x01, 0x02]),
      userHandle: Data([0xFB, 0xFF]),
      userName: "alice"
    )
  )
}
