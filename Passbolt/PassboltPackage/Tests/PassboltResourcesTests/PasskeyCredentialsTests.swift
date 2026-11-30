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

import CryptoKit
import Metadata
import TestExtensions

@testable import PassboltResources
@testable import Resources

// swift-format-ignore: AlwaysUseLowerCamelCase
final class PasskeyCredentialsTests: FeaturesTestCase {

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    register(
      { $0.usePassboltPasskeyCredentials() },
      for: PasskeyCredentials.self
    )
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default
      )
    )
    patch(
      \SessionData.refreshIfNeeded,
      with: always(Void())
    )
    patch(
      \ResourceTypesFetchDatabaseOperation.execute,
      with: always([passkeyType])
    )
    patch(
      \MetadataSettingsService.typesSettings,
      with: always(.init(defaultResourceTypes: .v5, allowV4ToV5Upgrade: false, allowCreationOfV5Resources: true))
    )
    patch(
      \MetadataKeysService.determineKeyType,
      with: always(.userKey)
    )
    patch(
      \OSRandomness.nextValue,
      with: { () -> UInt64 in
        var rng: SystemRandomNumberGenerator = .init()
        return rng.next()
      }
    )
    patch(
      \SessionData.passkeysInterceptionEnabled,
      with: always(true)
    )
  }

  // MARK: - Administrator kill switch

  func test_availability_isDisabledByAdministrator_beforeOtherChecks() async throws {
    patch(
      \SessionData.passkeysInterceptionEnabled,
      with: always(false)
    )
    // a server without the passkey type would otherwise be reported
    patch(
      \ResourceTypesFetchDatabaseOperation.execute,
      with: always([.mock_v5_default])
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let availability: PasskeyAvailability = try await feature.availability()

    XCTAssertEqual(availability, .disabledByAdministrator)
  }

  func test_availability_readsSettingUpdatedByRefresh() async throws {
    let interceptionEnabled: CriticalState<Bool> = .init(true)
    patch(
      \SessionData.refreshIfNeeded,
      with: {
        // the administrator switched passkeys off since the last refresh
        interceptionEnabled.set(false)
      }
    )
    patch(
      \SessionData.passkeysInterceptionEnabled,
      with: { () -> Bool in
        interceptionEnabled.get()
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let availability: PasskeyAvailability = try await feature.availability()

    XCTAssertEqual(availability, .disabledByAdministrator)
  }

  func test_register_throwsDisabledByAdministrator_withoutPreparingResource() async throws {
    patch(
      \SessionData.passkeysInterceptionEnabled,
      with: always(false)
    )
    patch(
      \ResourceEditPreparation.prepareNew,
      with: { (_: ResourceSpecification.Slug, _: ResourceFolder.ID?, _: URLString?) -> ResourceEditingContext in
        XCTFail("Passkey resource should not be prepared when passkeys are switched off.")
        throw MockIssue.error()
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .unavailable(.disabledByAdministrator),
      try await feature.register(registrationParameters())
    )
  }

  func test_register_throwsDisabledByAdministrator_whenRefreshFails() async throws {
    // e.g. offline, the setting known from the last refresh is still reported
    patch(
      \SessionData.passkeysInterceptionEnabled,
      with: always(false)
    )
    patch(
      \SessionData.refreshIfNeeded,
      with: alwaysThrow(MockIssue.error())
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .unavailable(.disabledByAdministrator),
      try await feature.register(registrationParameters())
    )
  }

  func test_matching_returnsNothing_whenDisabledByAdministrator() async throws {
    patch(
      \SessionData.passkeysInterceptionEnabled,
      with: always(false)
    )
    self.useStoredPasskeys([
      passkeyItem(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01]))
    ])

    let feature: PasskeyCredentials = try self.testedInstance()
    let passkeys: Array<PasskeyCredentialDSV> = try await feature.matching(assertionParameters())

    XCTAssertTrue(passkeys.isEmpty)
  }

  func test_signAssertion_throwsDisabledByAdministrator_withoutFetchingSecret() async throws {
    patch(
      \SessionData.passkeysInterceptionEnabled,
      with: always(false)
    )
    patch(
      \ResourceController.fetchSecretIfNeeded,
      with: { (_: Bool) -> JSON in
        XCTFail("Secret should not be fetched when passkeys are switched off.")
        throw MockIssue.error()
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .unavailable(.disabledByAdministrator),
      try await feature.signAssertion(.mock_1, assertionParameters())
    )
  }

  // MARK: - Availability

  func test_availability_refreshesSessionData_beforeCheckingStoredData() async throws {
    let refreshed: CriticalState<Bool> = .init(false)
    patch(
      \SessionData.refreshIfNeeded,
      with: {
        refreshed.set(true)
      }
    )
    patch(
      \ResourceTypesFetchDatabaseOperation.execute,
      with: { (_: Void) -> Array<ResourceType> in
        XCTAssertTrue(refreshed.get(\.self), "Resource types should be read after the refresh.")
        return [passkeyType]
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let availability: PasskeyAvailability = try await feature.availability()

    XCTAssertEqual(availability, .available)
  }

  func test_availability_isUnsupportedServer_withoutPasskeyResourceType() async throws {
    patch(
      \ResourceTypesFetchDatabaseOperation.execute,
      with: always([.mock_v5_default])
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let availability: PasskeyAvailability = try await feature.availability()

    XCTAssertEqual(availability, .unsupportedServer)
  }

  func test_availability_isUnsupportedServer_whenPasskeyResourceTypeIsDeleted() async throws {
    patch(
      \ResourceTypesFetchDatabaseOperation.execute,
      with: always([ResourceType(id: .mock_1, isDeleted: true, slug: .v5Passkey)])
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let availability: PasskeyAvailability = try await feature.availability()

    XCTAssertEqual(availability, .unsupportedServer)
  }

  func test_availability_isAvailable_whenDefaultTypesAreV4() async throws {
    // only the passkey resource type switches passkeys off, same as on Android
    patch(
      \MetadataSettingsService.typesSettings,
      with: always(.init(defaultResourceTypes: .v4, allowV4ToV5Upgrade: false, allowCreationOfV5Resources: true))
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let availability: PasskeyAvailability = try await feature.availability()

    XCTAssertEqual(availability, .available)
  }

  func test_availability_isV5CreationNotAllowed_whenOrganisationDoesNotAllowV5Resources() async throws {
    patch(
      \MetadataSettingsService.typesSettings,
      with: always(
        .init(defaultResourceTypes: .v5, allowV4ToV5Upgrade: false, allowCreationOfV5Resources: false)
      )
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let availability: PasskeyAvailability = try await feature.availability()

    XCTAssertEqual(availability, .v5CreationNotAllowed)
  }

  func test_register_throwsV5CreationNotAllowed_withoutPreparingResource() async throws {
    patch(
      \MetadataSettingsService.typesSettings,
      with: always(
        .init(defaultResourceTypes: .v4, allowV4ToV5Upgrade: false, allowCreationOfV5Resources: false)
      )
    )
    patch(
      \ResourceEditPreparation.prepareNew,
      with: { (_: ResourceSpecification.Slug, _: ResourceFolder.ID?, _: URLString?) -> ResourceEditingContext in
        XCTFail("Passkey resource should not be prepared when v5 resources cannot be created.")
        throw MockIssue.error()
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .unavailable(.v5CreationNotAllowed),
      try await feature.register(registrationParameters())
    )
  }

  func test_availability_isMetadataKeyUnavailable_withoutKeyForPersonalResource() async throws {
    let requestedForSharedResource: CriticalState<Bool?> = .init(.none)
    patch(
      \MetadataKeysService.determineKeyType,
      with: { (sharedResource: Bool) -> MetadataKeysService.EncryptionType? in
        requestedForSharedResource.set(sharedResource)
        return .none
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let availability: PasskeyAvailability = try await feature.availability()

    XCTAssertEqual(availability, .metadataKeyUnavailable)
    XCTAssertEqual(requestedForSharedResource.get(\.self), false)
  }

  func test_register_throwsMetadataKeyUnavailable_withoutPreparingResource() async throws {
    patch(
      \MetadataKeysService.determineKeyType,
      with: always(.none)
    )
    patch(
      \ResourceEditPreparation.prepareNew,
      with: { (_: ResourceSpecification.Slug, _: ResourceFolder.ID?, _: URLString?) -> ResourceEditingContext in
        XCTFail("Passkey resource should not be prepared without a metadata key.")
        throw MockIssue.error()
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .unavailable(.metadataKeyUnavailable),
      try await feature.register(registrationParameters())
    )
  }

  // MARK: - Registration

  func test_register_throwsUnsupportedAlgorithm_withoutES256() async throws {
    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .unsupportedAlgorithm,
      try await feature.register(registrationParameters(supportedAlgorithms: [-257]))
    )
  }

  func test_register_throwsOwnPassboltServer_forPassboltServerDomain() async throws {
    let feature: PasskeyCredentials = try self.testedInstance()

    // Account.mock_ada uses https://passbolt.com, the comparison ignores case
    await self.verifyPasskeyError(
      .ownPassboltServer,
      try await feature.register(registrationParameters(relyingPartyID: "Passbolt.COM"))
    )
  }

  func test_register_throwsExcludedCredential_whenVaultHoldsExcludedPasskey() async throws {
    self.useStoredPasskeys([
      passkeyItem(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01]))
    ])
    patch(
      \ResourceEditPreparation.prepareNew,
      with: { (_: ResourceSpecification.Slug, _: ResourceFolder.ID?, _: URLString?) -> ResourceEditingContext in
        XCTFail("Passkey resource should not be prepared for an excluded credential.")
        throw MockIssue.error()
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .excludedCredential,
      try await feature.register(registrationParameters(excludedCredentialIDs: [Data([0x02]), Data([0x01])]))
    )
  }

  func test_register_throwsExcludedCredential_whenRelyingPartyIDDiffersInCaseOnly() async throws {
    self.useStoredPasskeys([
      passkeyItem(.mock_1, relyingPartyID: "WebAuthn.io", credentialID: Data([0x01]))
    ])

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .excludedCredential,
      try await feature.register(
        registrationParameters(relyingPartyID: "webauthn.io", excludedCredentialIDs: [Data([0x01])])
      )
    )
  }

  func test_register_ignoresExcludedCredential_storedForOtherRelyingParty() async throws {
    // the same credential ID under another relying party is a different credential
    self.useStoredPasskeys([
      passkeyItem(.mock_1, relyingPartyID: "other.io", credentialID: Data([0x01]))
    ])
    let prepared: CriticalState<Bool> = .init(false)
    patch(
      \ResourceEditPreparation.prepareNew,
      with: { (_: ResourceSpecification.Slug, _: ResourceFolder.ID?, _: URLString?) -> ResourceEditingContext in
        prepared.set(true)
        throw MockIssue.error()  // stops the registration right after the exclusion check
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    do {
      _ = try await feature.register(registrationParameters(excludedCredentialIDs: [Data([0x01])]))
      XCTFail("Expected the prepared registration to stop.")
    }
    catch is MockIssue {
      // expected
    }
    XCTAssertTrue(prepared.get(\.self))
  }

  func test_register_throwsOwnPassboltServer_forPassboltServerDomain_beforeExclusionCheck() async throws {
    patch(
      \PasskeysFetchDatabaseOperation.execute,
      with: { () -> Array<PasskeyCredentialDSV> in
        XCTFail("Stored passkeys should not be read for the Passbolt server domain.")
        return .init()
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .ownPassboltServer,
      try await feature.register(
        registrationParameters(relyingPartyID: "passbolt.com", excludedCredentialIDs: [Data([0x01])])
      )
    )
  }

  func test_register_refreshesAndThrowsUnavailable_whenStoredDataDoesNotSupportPasskeys() async throws {
    patch(
      \ResourceTypesFetchDatabaseOperation.execute,
      with: always([.mock_v5_default])
    )
    let refreshCalled: XCTestExpectation = .init(description: "Session data should be refreshed again.")
    patch(
      \SessionData.refreshIfNeeded,
      with: {
        refreshCalled.fulfill()
      }
    )
    patch(
      \ResourceEditPreparation.prepareNew,
      with: { (_: ResourceSpecification.Slug, _: ResourceFolder.ID?, _: URLString?) -> ResourceEditingContext in
        XCTFail("Passkey resource should not be prepared when passkeys are unavailable.")
        throw MockIssue.error()
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .unavailable(.unsupportedServer),
      try await feature.register(registrationParameters())
    )
    await fulfillment(of: [refreshCalled], timeout: 1)
  }

  func test_register_storesPasskeyResource_andReturnsCredential() async throws {
    let preparedRequest:
      CriticalState<(slug: ResourceSpecification.Slug, folderID: ResourceFolder.ID?, uri: URLString?)?> =
        .init(.none)
    patch(
      \ResourceEditPreparation.prepareNew,
      with: {
        (slug: ResourceSpecification.Slug, folderID: ResourceFolder.ID?, uri: URLString?) -> ResourceEditingContext in
        preparedRequest.set((slug: slug, folderID: folderID, uri: uri))
        return .init(
          editedResource: .init(type: passkeyType),
          availableTypes: [passkeyType]
        )
      }
    )
    let editedResource: CriticalState<Resource> = .init(.init(type: passkeyType))
    patch(
      \ResourceEditForm.updateField,
      with: { @Sendable (field: Resource.FieldPath, value: JSON) -> Validated<JSON> in
        editedResource.access { (resource: inout Resource) -> Validated<JSON> in
          resource.update(field, to: value)
        }
      }
    )
    patch(
      \ResourceEditForm.sendForm,
      with: { () -> Resource in
        var resource: Resource = editedResource.get(\.self)
        resource.id = .mock_1
        return resource
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyRegistrationOutcome = try await feature.register(registrationParameters())

    XCTAssertEqual(preparedRequest.get(\.self)?.slug, .v5Passkey)
    // always the vault root
    XCTAssertNil(preparedRequest.get(\.self)?.folderID)
    XCTAssertEqual(preparedRequest.get(\.self)?.uri, URLString(rawValue: "https://webauthn.io"))
    XCTAssertEqual(outcome.resourceID, .mock_1)
    XCTAssertFalse(outcome.attestationObject.isEmpty)

    let stored: Resource = editedResource.get(\.self)
    XCTAssertEqual(stored.meta.name.stringValue, "webauthn.io")
    XCTAssertEqual(
      stored.passkey,
      PasskeyCredential(
        relyingPartyID: "webauthn.io",
        credentialID: outcome.credentialID,
        userHandle: userHandle,
        userName: "alice"
      )
    )
    // secret copies have to equal the metadata, validation rejects the resource otherwise
    XCTAssertEqual(stored.secret.passkey.rp_id, stored.meta.passkey.rp_id)
    XCTAssertEqual(stored.secret.passkey.credential_id, stored.meta.passkey.credential_id)
    XCTAssertEqual(stored.secret.username, stored.meta.username)
    XCTAssertEqual(stored.secret.resource_type_slug, .string("v5-passkey"))
    XCTAssertEqual(stored.secret.passkey.algorithm, .integer(-7))
    // passkey attributes are nested, never stored next to the other fields
    XCTAssertEqual(stored.meta.rp_id, .null)
    XCTAssertEqual(stored.secret.private_key, .null)
    XCTAssertEqual(stored.secret.passkey.resource_type_slug, .null)
    let privateKey: Data = try XCTUnwrap(stored.passkeyPrivateKey)
    XCTAssertNoThrow(try P256.Signing.PrivateKey(derRepresentation: privateKey))
    // PRF secrets, 32 bytes each as base64url without padding, announced in metadata
    XCTAssertTrue(stored.passkeySupportsPRF)
    XCTAssertEqual(stored.secret.passkey.hmac_credentials.algorithm, .string("hmac-sha256"))
    let withUV: String = try XCTUnwrap(stored.secret.passkey.hmac_credentials.cred_with_uv.stringValue)
    let withoutUV: String = try XCTUnwrap(stored.secret.passkey.hmac_credentials.cred_without_uv.stringValue)
    XCTAssertEqual(Data(base64URLEncoded: withUV)?.count, 32)
    XCTAssertEqual(Data(base64URLEncoded: withoutUV)?.count, 32)
    XCTAssertNotEqual(withUV, withoutUV)
    // the same validation runs when the form is sent
    var sent: Resource = stored
    sent.createSecretMetadata()
    XCTAssertNoThrow(try sent.validate())
  }

  func test_register_storesEmptyUsername_givenByRelyingParty() async throws {
    let stored: CriticalState<Resource> = self.useRegistrationStorage()

    let feature: PasskeyCredentials = try self.testedInstance()
    _ = try await feature.register(registrationParameters(userName: ""))

    // the resource type requires the field to be present, also when empty
    XCTAssertEqual(stored.get(\.self).meta.username, .string(""))
    XCTAssertEqual(stored.get(\.self).secret.username, .string(""))
  }

  func test_register_storesUserNameCutToLimit() async throws {
    let stored: CriticalState<Resource> = self.useRegistrationStorage()

    let feature: PasskeyCredentials = try self.testedInstance()
    _ = try await feature.register(registrationParameters(userName: String(repeating: "a", count: 300)))

    XCTAssertEqual(stored.get(\.self).meta.username, .string(String(repeating: "a", count: 255)))
    XCTAssertEqual(stored.get(\.self).secret.username, .string(String(repeating: "a", count: 255)))
  }

  func test_register_storesRelyingPartyIDInLowercase_andAttestsRequestedID() async throws {
    let stored: CriticalState<Resource> = self.useRegistrationStorage()

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyRegistrationOutcome = try await feature.register(
      registrationParameters(relyingPartyID: "WebAuthn.IO")
    )

    let resource: Resource = stored.get(\.self)
    XCTAssertEqual(resource.meta.passkey.rp_id, .string("webauthn.io"))
    XCTAssertEqual(resource.secret.passkey.rp_id, .string("webauthn.io"))
    XCTAssertEqual(resource.meta.name, .string("webauthn.io"))
    // the relying party verifies the hash of the exact ID it asked with,
    // authenticator data follows the 28 bytes of the attestation header and 2 bytes of its length
    XCTAssertEqual(
      outcome.attestationObject.dropFirst(30).prefix(32),
      Data(SHA256.hash(data: Data("WebAuthn.IO".utf8)))
    )
  }

  func test_register_doesNotRefreshAgain_whenStoredDataConfirmsPasskeys() async throws {
    patch(
      \SessionData.refreshIfNeeded,
      with: {
        XCTFail("Stored data confirms passkey support, no refresh is needed.")
      }
    )
    patch(
      \ResourceEditPreparation.prepareNew,
      with: always(
        .init(
          editedResource: .init(type: passkeyType),
          availableTypes: [passkeyType]
        )
      )
    )
    patch(
      \ResourceEditForm.updateField,
      with: { @Sendable (_: Resource.FieldPath, value: JSON) -> Validated<JSON> in
        .valid(value)
      }
    )
    patch(
      \ResourceEditForm.sendForm,
      with: always(.init(id: .mock_1, type: passkeyType))
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyRegistrationOutcome = try await feature.register(registrationParameters())

    XCTAssertEqual(outcome.resourceID, .mock_1)
  }

  func test_register_throws_whenCreatedResourceHasNoID() async throws {
    patch(
      \ResourceEditPreparation.prepareNew,
      with: always(
        .init(
          editedResource: .init(type: passkeyType),
          availableTypes: [passkeyType]
        )
      )
    )
    patch(
      \ResourceEditForm.updateField,
      with: { @Sendable (_: Resource.FieldPath, value: JSON) -> Validated<JSON> in
        .valid(value)
      }
    )
    patch(
      \ResourceEditForm.sendForm,
      with: always(.init(type: passkeyType))
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await verifyIf(
      try await feature.register(registrationParameters()),
      throws: InternalInconsistency.self
    )
  }

  // MARK: - Matching

  func test_matching_returnsPasskeys_withExactRelyingPartyID_only() async throws {
    self.useStoredPasskeys([
      passkeyItem(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01])),
      passkeyItem(.mock_2, relyingPartyID: "login.webauthn.io", credentialID: Data([0x02])),
    ])

    let feature: PasskeyCredentials = try self.testedInstance()
    let passkeys: Array<PasskeyCredentialDSV> = try await feature.matching(assertionParameters())

    XCTAssertEqual(passkeys.map(\.resourceID), [.mock_1])
  }

  func test_matching_ignoresRelyingPartyIDCase() async throws {
    self.useStoredPasskeys([
      passkeyItem(.mock_1, relyingPartyID: "WebAuthn.IO", credentialID: Data([0x01])),
      passkeyItem(.mock_2, relyingPartyID: "login.webauthn.io", credentialID: Data([0x02])),
    ])

    let feature: PasskeyCredentials = try self.testedInstance()
    let passkeys: Array<PasskeyCredentialDSV> = try await feature.matching(
      assertionParameters(relyingPartyID: "webauthn.io")
    )

    XCTAssertEqual(passkeys.map(\.resourceID), [.mock_1])
  }

  func test_matching_appliesAllowedCredentialIDs_whenNotEmpty() async throws {
    self.useStoredPasskeys([
      passkeyItem(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01])),
      passkeyItem(.mock_2, relyingPartyID: "webauthn.io", credentialID: Data([0x02])),
    ])

    let feature: PasskeyCredentials = try self.testedInstance()
    let passkeys: Array<PasskeyCredentialDSV> = try await feature.matching(
      assertionParameters(allowedCredentialIDs: [Data([0x02])])
    )

    XCTAssertEqual(passkeys.map(\.resourceID), [.mock_2])
  }

  func test_matching_returnsNothing_forPassboltServerDomain() async throws {
    // Account.mock_ada uses https://passbolt.com, the comparison ignores case
    self.useStoredPasskeys([
      passkeyItem(.mock_1, relyingPartyID: "Passbolt.COM", credentialID: Data([0x01]))
    ])

    let feature: PasskeyCredentials = try self.testedInstance()
    let passkeys: Array<PasskeyCredentialDSV> = try await feature.matching(
      assertionParameters(relyingPartyID: "Passbolt.COM")
    )

    XCTAssertTrue(passkeys.isEmpty)
  }

  // MARK: - Assertion

  func test_signAssertion_forcesSecretFetch_andSignsWithStoredKey() async throws {
    let privateKey: P256.Signing.PrivateKey = .init()
    let resource: Resource = withSecret(
      passkeyResource(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01])),
      privateKey: privateKey
    )
    let forcedFetch: CriticalState<Bool?> = .init(.none)
    patch(
      \ResourceController.fetchSecretIfNeeded,
      with: { (force: Bool) -> JSON in
        forcedFetch.set(force)
        return resource.secret
      }
    )
    patch(
      \ResourceController.state,
      with: Constant(resource).asAnyUpdatable()
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyAssertionOutcome = try await feature.signAssertion(.mock_1, assertionParameters())

    XCTAssertEqual(forcedFetch.get(\.self), true)
    XCTAssertEqual(outcome.credentialID, Data([0x01]))
    XCTAssertEqual(outcome.userHandle, userHandle)
    var signedData: Data = outcome.authenticatorData
    signedData.append(clientDataHash)
    let signature: P256.Signing.ECDSASignature = try .init(derRepresentation: outcome.signature)
    XCTAssertTrue(privateKey.publicKey.isValidSignature(signature, for: signedData))
  }

  func test_signAssertion_signsRequestedRelyingPartyID_whenStoredIDDiffersInCaseOnly() async throws {
    let privateKey: P256.Signing.PrivateKey = .init()
    self.useResource(
      withSecret(
        passkeyResource(.mock_1, relyingPartyID: "WebAuthn.IO", credentialID: Data([0x01])),
        privateKey: privateKey
      )
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyAssertionOutcome = try await feature.signAssertion(
      .mock_1,
      assertionParameters(relyingPartyID: "webauthn.io")
    )

    // authenticatorData starts with SHA-256 of the relying party ID the request was made with
    let requestedIDHash: Data = Data(SHA256.hash(data: Data("webauthn.io".utf8)))
    XCTAssertEqual(outcome.authenticatorData.prefix(32), requestedIDHash)
    var signedData: Data = outcome.authenticatorData
    signedData.append(clientDataHash)
    let signature: P256.Signing.ECDSASignature = try .init(derRepresentation: outcome.signature)
    XCTAssertTrue(privateKey.publicKey.isValidSignature(signature, for: signedData))
  }

  func test_signAssertion_throwsRequestMismatch_forOtherRelyingParty() async throws {
    self.useResource(
      withSecret(
        passkeyResource(.mock_1, relyingPartyID: "other.io", credentialID: Data([0x01])),
        privateKey: .init()
      )
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .requestMismatch,
      try await feature.signAssertion(.mock_1, assertionParameters())
    )
  }

  func test_signAssertion_throwsRequestMismatch_forPassboltServerDomain_withoutFetchingSecret() async throws {
    patch(
      \ResourceController.fetchSecretIfNeeded,
      with: { (_: Bool) -> JSON in
        XCTFail("Secret should not be fetched for the Passbolt server domain.")
        throw MockIssue.error()
      }
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .requestMismatch,
      try await feature.signAssertion(.mock_1, assertionParameters(relyingPartyID: "passbolt.com"))
    )
  }

  func test_signAssertion_throwsRequestMismatch_whenSecretIsBoundToOtherCredential() async throws {
    var resource: Resource = withSecret(
      passkeyResource(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01])),
      privateKey: .init()
    )
    resource.secret.passkey.credential_id = .string(Data([0x02]).base64URLEncodedString())
    self.useResource(resource)

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .requestMismatch,
      try await feature.signAssertion(.mock_1, assertionParameters())
    )
  }

  func test_signAssertion_throwsRequestMismatch_whenCredentialIsNotAllowed() async throws {
    self.useResource(
      withSecret(
        passkeyResource(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01])),
        privateKey: .init()
      )
    )

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .requestMismatch,
      try await feature.signAssertion(.mock_1, assertionParameters(allowedCredentialIDs: [Data([0x02])]))
    )
  }

  func test_signAssertion_throwsRequestMismatch_whenSecretIsBoundToOtherRelyingParty() async throws {
    var resource: Resource = withSecret(
      passkeyResource(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01])),
      privateKey: .init()
    )
    resource.secret.passkey.rp_id = .string("other.io")
    self.useResource(resource)

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .requestMismatch,
      try await feature.signAssertion(.mock_1, assertionParameters())
    )
  }

  func test_signAssertion_throwsInvalidSecret_withoutPrivateKey() async throws {
    var resource: Resource = withSecret(
      passkeyResource(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01])),
      privateKey: .init()
    )
    resource.secret.passkey.private_key = .null
    self.useResource(resource)

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .invalidSecret,
      try await feature.signAssertion(.mock_1, assertionParameters())
    )
  }

  func test_signAssertion_throwsInvalidSecret_withPrivateKeyNotInPKCS8() async throws {
    var resource: Resource = withSecret(
      passkeyResource(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01])),
      privateKey: .init()
    )
    // SEC1 DER: SEQUENCE, INTEGER 1 (version), OCTET STRING (32-byte key), [0] prime256v1
    var sec1: Data = .init([0x30, 0x31, 0x02, 0x01, 0x01, 0x04, 0x20])
    sec1.append(P256.Signing.PrivateKey().rawRepresentation)
    sec1.append(contentsOf: [0xA0, 0x0A, 0x06, 0x08, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07])
    resource.secret.passkey.private_key = .string(sec1.base64URLEncodedString())
    self.useResource(resource)

    let feature: PasskeyCredentials = try self.testedInstance()

    await self.verifyPasskeyError(
      .invalidSecret,
      try await feature.signAssertion(.mock_1, assertionParameters())
    )
  }

  // MARK: - PRF

  func test_register_withoutPRFInput_returnsNoPRFResult() async throws {
    self.useRegistrationStorage()

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyRegistrationOutcome = try await feature.register(registrationParameters())

    XCTAssertNil(outcome.prf)
  }

  func test_register_withPRFInputWithoutSalts_reportsSupportWithoutOutput() async throws {
    self.useRegistrationStorage()

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyRegistrationOutcome = try await feature.register(
      registrationParameters(prf: .init(salts: .none))
    )

    XCTAssertEqual(outcome.prf, PasskeyPRFRegistrationOutput(output: .none))
  }

  func test_register_withPRFSalts_evaluatesThemWithSecretForUserVerification() async throws {
    let stored: CriticalState<Resource> = self.useRegistrationStorage()

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyRegistrationOutcome = try await feature.register(
      registrationParameters(prf: .init(salts: prfSalts))
    )

    let hmacSecret: Data = try XCTUnwrap(stored.get(\.self).passkeyHMACCredentialWithUserVerification)
    XCTAssertEqual(
      outcome.prf?.output,
      PasskeyAuthenticator.evaluatePRF(hmacSecret: hmacSecret, salts: prfSalts)
    )
  }

  func test_signAssertion_withPRFSalts_evaluatesThemWithSecretForUserVerification() async throws {
    let hmacSecret: Data = .init(repeating: 0x42, count: 32)
    self.useResource(prfPasskeyResource(credentialID: Data([0x01]), hmacSecret: hmacSecret))

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyAssertionOutcome = try await feature.signAssertion(
      .mock_1,
      assertionParameters(prf: .init(salts: prfSalts, perCredentialSalts: [:]))
    )

    XCTAssertEqual(outcome.prfOutput, PasskeyAuthenticator.evaluatePRF(hmacSecret: hmacSecret, salts: prfSalts))
  }

  func test_signAssertion_evaluatesSaltsGivenForCredential_overDefaultSalts() async throws {
    let hmacSecret: Data = .init(repeating: 0x42, count: 32)
    let credentialSalts: PasskeyPRFSalts = .init(first: Data("credential".utf8), second: .none)
    self.useResource(prfPasskeyResource(credentialID: Data([0x01]), hmacSecret: hmacSecret))

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyAssertionOutcome = try await feature.signAssertion(
      .mock_1,
      assertionParameters(prf: .init(salts: prfSalts, perCredentialSalts: [Data([0x01]): credentialSalts]))
    )

    XCTAssertEqual(
      outcome.prfOutput,
      PasskeyAuthenticator.evaluatePRF(hmacSecret: hmacSecret, salts: credentialSalts)
    )
  }

  func test_signAssertion_evaluatesDefaultSalts_whenSaltsAreGivenForOtherCredential() async throws {
    let hmacSecret: Data = .init(repeating: 0x42, count: 32)
    let otherCredentialSalts: PasskeyPRFSalts = .init(first: Data("other".utf8), second: .none)
    self.useResource(prfPasskeyResource(credentialID: Data([0x01]), hmacSecret: hmacSecret))

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyAssertionOutcome = try await feature.signAssertion(
      .mock_1,
      assertionParameters(prf: .init(salts: prfSalts, perCredentialSalts: [Data([0x02]): otherCredentialSalts]))
    )

    XCTAssertEqual(outcome.prfOutput, PasskeyAuthenticator.evaluatePRF(hmacSecret: hmacSecret, salts: prfSalts))
  }

  func test_signAssertion_withPRFSalts_returnsNoOutput_forPasskeyWithoutPRFSecrets() async throws {
    self.useResource(
      withSecret(
        passkeyResource(.mock_1, relyingPartyID: "webauthn.io", credentialID: Data([0x01])),
        privateKey: .init()
      )
    )

    let feature: PasskeyCredentials = try self.testedInstance()
    let outcome: PasskeyAssertionOutcome = try await feature.signAssertion(
      .mock_1,
      assertionParameters(prf: .init(salts: prfSalts, perCredentialSalts: [:]))
    )

    // the assertion itself still succeeds, only the PRF result is missing
    XCTAssertFalse(outcome.signature.isEmpty)
    XCTAssertNil(outcome.prfOutput)
  }

  /// Registration stores the edited resource in memory and "sends" it with `.mock_1` as its ID.
  @discardableResult
  private func useRegistrationStorage() -> CriticalState<Resource> {
    patch(
      \ResourceEditPreparation.prepareNew,
      with: { (_: ResourceSpecification.Slug, _: ResourceFolder.ID?, _: URLString?) -> ResourceEditingContext in
        .init(
          editedResource: .init(type: passkeyType),
          availableTypes: [passkeyType]
        )
      }
    )
    let editedResource: CriticalState<Resource> = .init(.init(type: passkeyType))
    patch(
      \ResourceEditForm.updateField,
      with: { @Sendable (field: Resource.FieldPath, value: JSON) -> Validated<JSON> in
        editedResource.access { (resource: inout Resource) -> Validated<JSON> in
          resource.update(field, to: value)
        }
      }
    )
    patch(
      \ResourceEditForm.sendForm,
      with: { () -> Resource in
        var resource: Resource = editedResource.get(\.self)
        resource.id = .mock_1
        return resource
      }
    )
    return editedResource
  }

  private func useStoredPasskeys(
    _ passkeys: Array<PasskeyCredentialDSV>
  ) {
    patch(
      \PasskeysFetchDatabaseOperation.execute,
      with: always(passkeys)
    )
  }

  private func useResource(
    _ resource: Resource
  ) {
    patch(
      \ResourceController.fetchSecretIfNeeded,
      with: always(resource.secret)
    )
    patch(
      \ResourceController.state,
      with: Constant(resource).asAnyUpdatable()
    )
  }

  private func verifyPasskeyError<Value>(
    _ expectedReason: PasskeyCredentialError.Reason,
    _ operation: @autoclosure () async throws -> Value,
    file: StaticString = #filePath,
    line: UInt = #line
  ) async {
    do {
      _ = try await operation()
      XCTFail("Expected \(expectedReason) error.", file: file, line: line)
    }
    catch let error as PasskeyCredentialError {
      XCTAssertEqual(error.reason, expectedReason, file: file, line: line)
    }
    catch {
      XCTFail("Unexpected error: \(error)", file: file, line: line)
    }
  }
}

private let passkeyType: ResourceType = .init(id: .mock_1, slug: .v5Passkey)

private let userHandle: Data = .init([0xFB, 0xFF])

private func registrationParameters(
  relyingPartyID: String = "webauthn.io",
  userName: String = "alice",
  supportedAlgorithms: Array<Int> = [PasskeyAuthenticator.es256],
  excludedCredentialIDs: Array<Data> = .init(),
  prf: PasskeyPRFRegistrationInput? = .none
) -> PasskeyRegistrationParameters {
  .init(
    relyingPartyID: relyingPartyID,
    userName: userName,
    userHandle: userHandle,
    supportedAlgorithms: supportedAlgorithms,
    excludedCredentialIDs: excludedCredentialIDs,
    prf: prf
  )
}

private let clientDataHash: Data = .init(repeating: 0xCD, count: 32)

private let prfSalts: PasskeyPRFSalts = .init(first: Data("first".utf8), second: Data("second".utf8))

private func assertionParameters(
  relyingPartyID: String = "webauthn.io",
  allowedCredentialIDs: Array<Data> = .init(),
  prf: PasskeyPRFAssertionInput? = .none
) -> PasskeyAssertionParameters {
  .init(
    relyingPartyID: relyingPartyID,
    clientDataHash: clientDataHash,
    allowedCredentialIDs: allowedCredentialIDs,
    prf: prf
  )
}

private func passkeyItem(
  _ id: Resource.ID,
  relyingPartyID: String,
  credentialID: Data
) -> PasskeyCredentialDSV {
  .init(
    resourceID: id,
    name: "webauthn.io",
    passkey: .init(
      relyingPartyID: relyingPartyID,
      credentialID: credentialID,
      userHandle: userHandle,
      userName: "alice"
    )
  )
}

private func passkeyResource(
  _ id: Resource.ID,
  relyingPartyID: String,
  credentialID: Data
) -> Resource {
  var resource: Resource = .init(id: id, type: passkeyType)
  resource.meta.name = .string("webauthn.io")
  resource.meta.username = .string("alice")
  resource.meta.passkey.rp_id = .string(relyingPartyID)
  resource.meta.passkey.credential_id = .string(credentialID.base64URLEncodedString())
  resource.meta.passkey.user_handle = .string(userHandle.base64URLEncodedString())
  return resource
}

/// Secret as stored at registration: copies bound to the metadata, the key and its algorithm.
private func withSecret(
  _ resource: Resource,
  privateKey: P256.Signing.PrivateKey
) -> Resource {
  var resource: Resource = resource
  resource.secret.resource_type_slug = .string(ResourceSpecification.Slug.v5Passkey.rawValue)
  resource.secret.username = resource.meta.username
  resource.secret.passkey.rp_id = resource.meta.passkey.rp_id
  resource.secret.passkey.credential_id = resource.meta.passkey.credential_id
  resource.secret.passkey.private_key = .string(privateKey.derRepresentation.base64URLEncodedString())
  resource.secret.passkey.algorithm = .integer(PasskeyCredential.Algorithm.es256.rawValue)
  return resource
}

/// Passkey with a private key and PRF secrets, `hmacSecret` is the one for user verification.
private func prfPasskeyResource(
  credentialID: Data,
  hmacSecret: Data
) -> Resource {
  var resource: Resource = withSecret(
    passkeyResource(.mock_1, relyingPartyID: "webauthn.io", credentialID: credentialID),
    privateKey: .init()
  )
  resource.secret.passkey.hmac_credentials = .object([
    "algorithm": .string("hmac-sha256"),
    "cred_with_uv": .string(hmacSecret.base64URLEncodedString()),
    "cred_without_uv": .string(Data(repeating: 0x24, count: 32).base64URLEncodedString()),
  ])
  return resource
}
