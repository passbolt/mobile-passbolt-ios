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

import Crypto
import DatabaseOperations
import FeatureScopes
import Features
import Metadata
import OSFeatures
import Resources
import SessionData

// MARK: - Implementation

extension PasskeyCredentials {

  @MainActor fileprivate static func load(
    using features: Features
  ) throws -> Self {
    try features.ensureScope(SessionScope.self)
    let account: Account = try features.sessionAccount()
    let sessionData: SessionData = try features.instance()
    let resourceTypesFetchDatabaseOperation: ResourceTypesFetchDatabaseOperation = try features.instance()
    let passkeysFetchDatabaseOperation: PasskeysFetchDatabaseOperation = try features.instance()
    let resourceEditPreparation: ResourceEditPreparation = try features.instance()
    let metadataSettings: MetadataSettingsService = try features.instance()
    let metadataKeysService: MetadataKeysService = try features.instance()
    let randomness: OSRandomness = features.instance()

    @Sendable nonisolated func storedAvailability() async throws -> PasskeyAvailability {
      // checked first, the administrator's decision applies whatever else the server supports
      guard sessionData.passkeysInterceptionEnabled()
      else { return .disabledByAdministrator }
      let resourceTypes: Array<ResourceType> = try await resourceTypesFetchDatabaseOperation()
      guard
        resourceTypes.contains(where: { (type: ResourceType) -> Bool in
          type.specification.slug == .v5Passkey && !type.isDeleted
        })
      else { return .unsupportedServer }
      // v4 as the default resource types does not switch passkeys off, only disallowing v5 creation does
      guard metadataSettings.typesSettings().allowCreationOfV5Resources
      else { return .v5CreationNotAllowed }
      // a new passkey is personal, a shared key is needed only when personal keys are not allowed
      guard metadataKeysService.determineKeyType(false) != nil
      else { return .metadataKeyUnavailable }
      return .available
    }

    @Sendable nonisolated func availability() async throws -> PasskeyAvailability {
      // resource types and metadata settings are stored by the refresh, on the first connection there are none yet
      try await sessionData.refreshIfNeeded()
      return try await storedAvailability()
    }

    @Sendable nonisolated func isOwnPassboltServer(
      _ relyingPartyID: String
    ) -> Bool {
      account.isServer(relyingPartyID: relyingPartyID)
    }

    // domains are case-insensitive, passkeys may also be stored by other clients
    @Sendable nonisolated func isSameRelyingParty(
      _ stored: String,
      _ requested: String
    ) -> Bool {
      stored.lowercased() == requested.lowercased()
    }

    @Sendable nonisolated func register(
      _ parameters: PasskeyRegistrationParameters
    ) async throws -> PasskeyRegistrationOutcome {
      guard PasskeyAuthenticator.supportsES256(parameters.supportedAlgorithms)
      else { throw PasskeyCredentialError.error(.unsupportedAlgorithm) }

      // a passkey for the Passbolt server itself would be locked inside the vault it protects
      guard !isOwnPassboltServer(parameters.relyingPartyID)
      else { throw PasskeyCredentialError.error(.ownPassboltServer) }

      // data was refreshed by the availability check, which precedes every registration;
      // refreshed again if that check failed and stored data does not confirm passkey support
      var currentAvailability: PasskeyAvailability = try await storedAvailability()
      if currentAvailability == .disabledByAdministrator {
        // the known refusal is shown even when the refresh fails, e.g. offline
        currentAvailability = (try? await availability()) ?? currentAvailability
      }
      else if currentAvailability != .available {
        currentAvailability = try await availability()
      }  // else stored data is enough
      guard currentAvailability == .available
      else { throw PasskeyCredentialError.error(.unavailable(currentAvailability)) }

      // the relying party lists passkeys it already holds for this account, a second one must not be created;
      // checked after the vault was unlocked, so the refusal does not disclose stored passkeys without a user gesture
      if !parameters.excludedCredentialIDs.isEmpty {
        let alreadyStored: Bool = try await passkeysFetchDatabaseOperation()
          .contains { (item: PasskeyCredentialDSV) -> Bool in
            isSameRelyingParty(item.passkey.relyingPartyID, parameters.relyingPartyID)
              && parameters.excludedCredentialIDs.contains(item.passkey.credentialID)
          }
        guard !alreadyStored
        else { throw PasskeyCredentialError.error(.excludedCredential) }
      }  // else nothing to exclude

      var generator: OSRandomness = randomness
      let registration: PasskeyAuthenticator.Registration = PasskeyAuthenticator.makeCredential(
        relyingPartyID: parameters.relyingPartyID,
        using: &generator
      )
      let credentialID: String = registration.credentialID.base64URLEncodedString()
      // stored in lowercase as required by the resource type, the attestation keeps the requested ID
      let storedRelyingPartyID: String = parameters.relyingPartyID.lowercased()

      let editingContext: ResourceEditingContext = try await resourceEditPreparation.prepareNew(
        .v5Passkey,
        .none,
        URLString(rawValue: "https://\(storedRelyingPartyID)")
      )
      let editFeatures: Features = try await features.branch(
        scope: ResourceEditScope.self,
        context: editingContext
      )
      let resourceEditForm: ResourceEditForm = try await editFeatures.instance()
      let storedUserName: String = PasskeyCredential.storedUserName(parameters.userName)
      resourceEditForm.update(\.meta.name, to: storedRelyingPartyID)
      resourceEditForm.update(\.meta.username, to: storedUserName)
      resourceEditForm.update(\.meta.passkey.rp_id, to: storedRelyingPartyID)
      resourceEditForm.update(\.meta.passkey.credential_id, to: credentialID)
      resourceEditForm.update(\.meta.passkey.user_handle, to: parameters.userHandle.base64URLEncodedString())
      // every passkey created here has PRF secrets
      resourceEditForm.update(\.meta.passkey.prf_support, to: JSON.bool(true))
      resourceEditForm.update(\.secret.username, to: storedUserName)
      resourceEditForm.update(\.secret.resource_type_slug, to: ResourceSpecification.Slug.v5Passkey)
      resourceEditForm.update(\.secret.passkey.rp_id, to: storedRelyingPartyID)
      resourceEditForm.update(\.secret.passkey.credential_id, to: credentialID)
      resourceEditForm.update(\.secret.passkey.private_key, to: registration.privateKey.base64URLEncodedString())
      resourceEditForm.update(\.secret.passkey.algorithm, to: PasskeyCredential.Algorithm.es256.rawValue)
      resourceEditForm.update(\.secret.passkey.hmac_credentials, to: registration.hmacCredentials.asJSON)

      let resource: Resource = try await resourceEditForm.sendForm()
      guard let resourceID: Resource.ID = resource.id
      else {
        throw
          InternalInconsistency
          .error("Created passkey resource has no ID")
      }

      // every passkey has PRF secrets, so PRF is supported whenever the relying party asks
      let prf: PasskeyPRFRegistrationOutput? = parameters.prf.map {
        (input: PasskeyPRFRegistrationInput) -> PasskeyPRFRegistrationOutput in
        .init(
          output: input.salts.map { (salts: PasskeyPRFSalts) -> PasskeyPRFOutput in
            PasskeyAuthenticator.evaluatePRF(
              hmacSecret: registration.hmacCredentials.withUserVerification,
              salts: salts
            )
          }
        )
      }

      return .init(
        resourceID: resourceID,
        credentialID: registration.credentialID,
        attestationObject: registration.attestationObject,
        prf: prf
      )
    }

    // Passbolt never answers requests of its own server, they belong to the user's other authenticators
    @Sendable nonisolated func accepts(
      _ passkey: PasskeyCredential,
      _ parameters: PasskeyAssertionParameters
    ) -> Bool {
      !isOwnPassboltServer(parameters.relyingPartyID)
        && isSameRelyingParty(passkey.relyingPartyID, parameters.relyingPartyID)
        && (parameters.allowedCredentialIDs.isEmpty
          || parameters.allowedCredentialIDs.contains(passkey.credentialID))
    }

    @Sendable nonisolated func matching(
      _ parameters: PasskeyAssertionParameters
    ) async throws -> Array<PasskeyCredentialDSV> {
      // no passkey is offered, lists keep showing other resources
      guard sessionData.passkeysInterceptionEnabled()
      else { return .init() }

      return try await passkeysFetchDatabaseOperation()
        .filter { (item: PasskeyCredentialDSV) -> Bool in
          accepts(item.passkey, parameters)
        }
    }

    @Sendable nonisolated func signAssertion(
      _ resourceID: Resource.ID,
      _ parameters: PasskeyAssertionParameters
    ) async throws -> PasskeyAssertionOutcome {
      guard sessionData.passkeysInterceptionEnabled()
      else { throw PasskeyCredentialError.error(.unavailable(.disabledByAdministrator)) }

      // rejected before the secret is fetched, `accepts` below checks it again together with the other rules
      guard !isOwnPassboltServer(parameters.relyingPartyID)
      else { throw PasskeyCredentialError.error(.requestMismatch) }

      let resourceFeatures: Features = try await features.branchIfNeeded(
        scope: ResourceScope.self,
        context: resourceID
      )
      let resourceController: ResourceController = try await resourceFeatures.instance()
      try await resourceController.fetchSecretIfNeeded(force: true)
      let resource: Resource = try await resourceController.state.value

      // the secret copies bind the private key to the metadata used for matching
      guard
        let passkey: PasskeyCredential = resource.passkey,
        accepts(passkey, parameters),
        resource.secret.passkey.rp_id == resource.meta.passkey.rp_id,
        resource.secret.passkey.credential_id == resource.meta.passkey.credential_id
      else { throw PasskeyCredentialError.error(.requestMismatch) }
      guard let privateKey: Data = resource.passkeyPrivateKey
      else { throw PasskeyCredentialError.error(.invalidSecret) }

      // the requested ID, the relying party verifies the hash of the exact ID it asked with
      let assertion: PasskeyAuthenticator.Assertion
      do {
        assertion = try PasskeyAuthenticator.signAssertion(
          relyingPartyID: parameters.relyingPartyID,
          clientDataHash: parameters.clientDataHash,
          privateKey: privateKey
        )
      }
      catch {
        // a key in another format or of another curve
        throw PasskeyCredentialError.error(.invalidSecret)
      }
      // PRF secrets are used only after the secret was verified to be bound to this passkey,
      // the user is always verified, so the secret for user verification is the one evaluated
      let prfOutput: PasskeyPRFOutput?
      if let salts: PasskeyPRFSalts = parameters.prf?.salts(for: passkey.credentialID),
        let hmacSecret: Data = resource.passkeyHMACCredentialWithUserVerification
      {
        prfOutput = PasskeyAuthenticator.evaluatePRF(hmacSecret: hmacSecret, salts: salts)
      }
      else {
        prfOutput = .none  // not requested, or a passkey stored without PRF secrets
      }

      return .init(
        userHandle: passkey.userHandle,
        credentialID: passkey.credentialID,
        authenticatorData: assertion.authenticatorData,
        signature: assertion.signature,
        prfOutput: prfOutput
      )
    }

    return .init(
      availability: availability,
      register: register(_:),
      matching: matching(_:),
      signAssertion: signAssertion(_:_:)
    )
  }
}

extension FeaturesRegistry {

  internal mutating func usePassboltPasskeyCredentials() {
    self.use(
      .disposable(
        PasskeyCredentials.self,
        load: PasskeyCredentials.load(using:)
      ),
      in: SessionScope.self
    )
  }
}

extension PasskeyAuthenticator.HMACCredentials {

  /// `hmac_credentials` secret structure, secrets as base64url without padding.
  fileprivate var asJSON: JSON {
    .object([
      ResourceFieldName.passkeyHMACAlgorithm.rawValue: .string(PasskeyCredential.HMACAlgorithm.hmacSHA256.rawValue),
      ResourceFieldName.passkeyHMACCredentialWithUserVerification.rawValue: .string(
        self.withUserVerification.base64URLEncodedString()
      ),
      ResourceFieldName.passkeyHMACCredentialWithoutUserVerification.rawValue: .string(
        self.withoutUserVerification.base64URLEncodedString()
      ),
    ])
  }
}
