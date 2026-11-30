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

import Commons
import Foundation
import XCTest

@testable import CommonModels

// swift-format-ignore: AlwaysUseLowerCamelCase
final class PasskeyResourceSpecificationTests: XCTestCase {

  private let resourceType: ResourceType = .init(id: .init(), slug: .v5Passkey)

  func test_v5Passkey_isSupportedV5Type() {
    XCTAssertTrue(ResourceSpecification.Slug.v5Passkey.isSupported)
    XCTAssertTrue(ResourceSpecification.Slug.v5Passkey.isV5Type)
    XCTAssertEqual(ResourceSpecification.specification(for: .v5Passkey).slug, .v5Passkey)
  }

  func test_v5Passkey_passkeyStructuresAndSecretFields_areHidden() {
    let paths: Array<Resource.FieldPath> = [
      \.meta.passkey,
      \.secret.username,
      \.secret.passkey,
      \.secret.resource_type_slug,
      \.secret.passkey.private_key,
      \.secret.passkey.algorithm,
      \.secret.passkey.rp_id,
      \.secret.passkey.credential_id,
      \.secret.passkey.user_display_name,
      \.secret.passkey.hmac_credentials,
      \.secret.passkey.hmac_credentials.algorithm,
      \.secret.passkey.hmac_credentials.cred_with_uv,
      \.secret.passkey.hmac_credentials.cred_without_uv,
    ]
    for path: Resource.FieldPath in paths {
      guard case .hidden = self.resourceType.fieldSpecification(for: path)?.semantics
      else { return XCTFail("Expected hidden semantics for \(path)") }
    }
  }

  func test_v5Passkey_passkeyAttributes_areReadOnly() {
    let paths: Array<Resource.FieldPath> = [
      \.meta.passkey.rp_id, \.meta.passkey.credential_id, \.meta.passkey.user_handle,
    ]
    for path: Resource.FieldPath in paths {
      guard case .readOnlyText = self.resourceType.fieldSpecification(for: path)?.semantics
      else { return XCTFail("Expected read-only semantics for \(path)") }
    }
  }

  func test_v5Passkey_prfSupport_isRequiredHiddenFlag() {
    let specification: ResourceFieldSpecification? = self.resourceType
      .fieldSpecification(for: \.meta.passkey.prf_support)

    XCTAssertEqual(specification?.content, .bool)
    XCTAssertEqual(specification?.required, true)
    guard case .hidden = specification?.semantics
    else { return XCTFail("Expected hidden semantics for the PRF support flag") }
  }

  func test_passkeySupportsPRF_readsMetadataFlag() {
    var resource: Resource = .init(type: self.resourceType)
    XCTAssertFalse(resource.passkeySupportsPRF)

    resource.meta.passkey.prf_support = .bool(true)
    XCTAssertTrue(resource.passkeySupportsPRF)

    resource.meta.passkey.prf_support = .bool(false)
    XCTAssertFalse(resource.passkeySupportsPRF)
  }

  func test_validate_rejectsPasskeySecret_inUnstructuredSecretOfOtherType() {
    for isV5: Bool in [false, true] {
      var resource: Resource = .init(type: .init(id: .init(), specification: .password(isV5: isV5)))
      resource.meta.name = "webauthn.io"
      resource.secret = .string(
        #"{"object_type":"PASSBOLT_SECRET_DATA","resource_type_slug":"v5-passkey"}"#
      )

      XCTAssertThrowsError(try resource.validate()) { (error: Error) in
        XCTAssertTrue(error is InvalidInputData, "Unexpected error: \(error)")
      }
    }
  }

  func test_validate_rejectsPasskeySecret_inStructuredSecretOfOtherType() {
    var resource: Resource = .init(type: .init(id: .init(), specification: .passwordWithDescription(isV5: true)))
    resource.meta.name = "webauthn.io"
    resource.secret = ["object_type": "PASSBOLT_SECRET_DATA", "resource_type_slug": "v5-passkey"]

    XCTAssertThrowsError(try resource.validate()) { (error: Error) in
      XCTAssertTrue(error is InvalidInputData, "Unexpected error: \(error)")
    }
  }

  func test_validate_rejectsStructuredSecret_markedWithOtherType() {
    var resource: Resource = .init(type: .init(id: .init(), specification: .passwordWithDescription(isV5: true)))
    resource.meta.name = "example"

    resource.secret = ["object_type": "PASSBOLT_SECRET_DATA", "resource_type_slug": "v5-password-string"]
    XCTAssertThrowsError(try resource.validate()) { (error: Error) in
      XCTAssertTrue(error is InvalidInputData, "Unexpected error: \(error)")
    }

    resource.secret = ["object_type": "PASSBOLT_SECRET_DATA", "resource_type_slug": 1]
    XCTAssertThrowsError(try resource.validate()) { (error: Error) in
      XCTAssertTrue(error is InvalidInputData, "Unexpected error: \(error)")
    }
  }

  func test_validate_acceptsStructuredSecret_markedWithOwnTypeOrUnmarked() {
    var resource: Resource = .init(type: .init(id: .init(), specification: .passwordWithDescription(isV5: true)))
    resource.meta.name = "example"

    resource.secret = ["object_type": "PASSBOLT_SECRET_DATA", "resource_type_slug": "v5-default"]
    XCTAssertNoThrow(try resource.validate())

    resource.secret = ["object_type": "PASSBOLT_SECRET_DATA"]
    XCTAssertNoThrow(try resource.validate())
  }

  func test_validate_acceptsUnstructuredSecret_withoutPasskeyMarker() {
    var resource: Resource = .init(type: .init(id: .init(), specification: .password(isV5: true)))
    resource.meta.name = "example"

    resource.secret = .string("{not a passkey}")
    XCTAssertNoThrow(try resource.validate())

    resource.secret = .string(#"{"resource_type_slug":"v5-default"}"#)
    XCTAssertNoThrow(try resource.validate())
  }

  func test_storedUserName_keepsNameWithinLimit() {
    XCTAssertEqual(PasskeyCredential.storedUserName(""), "")
    let atLimit: String = String(repeating: "a", count: 255)
    XCTAssertEqual(PasskeyCredential.storedUserName(atLimit), atLimit)
  }

  func test_storedUserName_cutsLongName_withoutSplittingCharacter() {
    let prefix: String = String(repeating: "a", count: 254)
    // "e" with a combining acute accent is one character of two scalars
    let name: String = prefix + "e\u{0301}" + "b"

    XCTAssertEqual(PasskeyCredential.storedUserName(name), prefix)
  }

  func test_v5Passkey_hasNoUndefinedFields() {
    XCTAssertFalse(self.resourceType.containsUndefinedFields)
  }

  func test_v5Passkey_doesNotDefineDroppedAttributes() {
    XCTAssertNil(self.resourceType.fieldSpecification(for: \.meta.rp_name))
    XCTAssertNil(self.resourceType.fieldSpecification(for: \.meta.user_display_name))
    XCTAssertNil(self.resourceType.fieldSpecification(for: \.secret.hmac_secret))
  }

  func test_passkey_decodesMetadataAndSecret() throws {
    var resource: Resource = .init(type: self.resourceType)
    resource.meta.username = .string("alice")
    resource.meta.passkey.rp_id = .string("webauthn.io")
    resource.meta.passkey.credential_id = .string(Data([0x01, 0x02]).base64URLEncodedString())
    resource.meta.passkey.user_handle = .string(Data([0xFB, 0xFF]).base64URLEncodedString())
    resource.secret.passkey.private_key = .string(Data([0x0A]).base64URLEncodedString())
    resource.secret.passkey.algorithm = .integer(-7)

    XCTAssertEqual(
      resource.passkey,
      PasskeyCredential(
        relyingPartyID: "webauthn.io",
        credentialID: Data([0x01, 0x02]),
        userHandle: Data([0xFB, 0xFF]),
        userName: "alice"
      )
    )
    XCTAssertEqual(resource.passkeyPrivateKey, Data([0x0A]))
  }

  func test_passkeyPrivateKey_isNil_forUnsupportedAlgorithm() {
    var resource: Resource = .init(type: self.resourceType)
    resource.secret.passkey.private_key = .string(Data([0x0A]).base64URLEncodedString())
    resource.secret.passkey.algorithm = .integer(-257)

    XCTAssertNil(resource.passkeyPrivateKey)
  }

  func test_passkeyPrivateKey_isNil_forAlgorithmName() {
    var resource: Resource = .init(type: self.resourceType)
    resource.secret.passkey.private_key = .string(Data([0x0A]).base64URLEncodedString())
    resource.secret.passkey.algorithm = .string("ES256")

    XCTAssertNil(resource.passkeyPrivateKey)
  }

  func test_passkeyHMACCredentialWithUserVerification_returnsDecodedCredentialWithUserVerification() {
    var resource: Resource = .init(type: self.resourceType)
    resource.secret.passkey.hmac_credentials = validHMACCredentials

    XCTAssertEqual(resource.passkeyHMACCredentialWithUserVerification, Data(repeating: 0x03, count: 32))
  }

  func test_passkeyHMACCredentialWithUserVerification_isNil_forOtherAlgorithm() {
    var resource: Resource = .init(type: self.resourceType)
    resource.secret.passkey.hmac_credentials = validHMACCredentials
    resource.secret.passkey.hmac_credentials.algorithm = .string("hmac-sha512")

    XCTAssertNil(resource.passkeyHMACCredentialWithUserVerification)
  }

  func test_passkeyHMACCredentialWithUserVerification_isNil_forOtherLength() {
    var resource: Resource = .init(type: self.resourceType)
    resource.secret.passkey.hmac_credentials = validHMACCredentials
    resource.secret.passkey.hmac_credentials.cred_with_uv = .string(
      Data(repeating: 0x03, count: 31).base64URLEncodedString()
    )

    XCTAssertNil(resource.passkeyHMACCredentialWithUserVerification)
  }

  func test_passkeyHMACCredentialWithUserVerification_isNil_withoutHMACCredentials() {
    let resource: Resource = .init(type: self.resourceType)

    XCTAssertNil(resource.passkeyHMACCredentialWithUserVerification)
  }

  func test_passkey_isNil_whenRequiredMetadataIsMissing() {
    let paths: Array<ResourceType.FieldPath> = [
      \.meta.passkey.rp_id,
      \.meta.passkey.credential_id,
      \.meta.passkey.user_handle,
    ]
    for path: ResourceType.FieldPath in paths {
      var resource: Resource = .init(type: self.resourceType)
      resource.meta.passkey.rp_id = .string("webauthn.io")
      resource.meta.passkey.credential_id = .string(Data([0x01, 0x02]).base64URLEncodedString())
      resource.meta.passkey.user_handle = .string(Data([0xFB, 0xFF]).base64URLEncodedString())
      // an empty value stands for a missing one
      resource[keyPath: path] = .string("")

      XCTAssertNil(resource.passkey, "Expected no passkey without \(path)")
    }
  }

  func test_passkey_isNil_forOtherResourceTypes() {
    var resource: Resource = .init(type: .init(id: .init(), slug: .v5Default))
    resource.meta.passkey.rp_id = .string("webauthn.io")

    XCTAssertNil(resource.passkey)
  }

  func test_validate_acceptsPasskeyDTO_withPasskeyMetadata() throws {
    let resource: ResourceDTO = try self.passkeyDTO(metadata: validPasskeyMetadata)

    XCTAssertNoThrow(try resource.validate(resourceTypes: [self.resourceType]))
  }

  func test_validate_acceptsPasskeyDTO_withEmptyUsername() throws {
    var metadata: JSON = validPasskeyMetadata
    metadata.username = ""
    let resource: ResourceDTO = try self.passkeyDTO(metadata: metadata)

    XCTAssertNoThrow(try resource.validate(resourceTypes: [self.resourceType]))
  }

  func test_validate_rejectsPasskeyDTO_withoutUsername() throws {
    var metadata: JSON = validPasskeyMetadata
    metadata.username = .null
    let resource: ResourceDTO = try self.passkeyDTO(metadata: metadata)

    XCTAssertThrowsError(try resource.validate(resourceTypes: [self.resourceType]))
  }

  func test_validate_rejectsPasskeyDTO_withPasskeyAttributesOutsidePasskeyObject() throws {
    let resource: ResourceDTO = try self.passkeyDTO(
      metadata: [
        "name": "webauthn.io",
        "username": "alice",
        "rp_id": "webauthn.io",
        "credential_id": .string(credentialID),
        "user_handle": "-_8",
        "prf_support": true,
      ]
    )

    XCTAssertThrowsError(try resource.validate(resourceTypes: [self.resourceType]))
  }

  func test_validate_rejectsStoredPasskeySecret_withoutObjectType() {
    var resource: Resource = self.passkeyWithSecret()
    resource.id = .init(rawValue: PassboltID())
    XCTAssertNoThrow(try resource.validate())

    resource.secret.object_type = .null
    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_acceptsNewPasskeySecret_withoutObjectType() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.object_type = .null

    // added when the form is sent
    XCTAssertNoThrow(try resource.validate())
  }

  func test_validate_rejectsPasskeyDTO_withPRFSupportNotStoredAsBoolean() throws {
    var metadata: JSON = validPasskeyMetadata
    metadata.passkey.prf_support = "true"
    let resource: ResourceDTO = try self.passkeyDTO(metadata: metadata)

    XCTAssertThrowsError(try resource.validate(resourceTypes: [self.resourceType]))
  }

  func test_validate_rejectsPasskeyDTO_withoutPRFSupport() throws {
    var metadata: JSON = validPasskeyMetadata
    metadata.passkey.prf_support = .null
    let resource: ResourceDTO = try self.passkeyDTO(metadata: metadata)

    XCTAssertThrowsError(try resource.validate(resourceTypes: [self.resourceType]))
  }

  func test_validate_rejectsPasskeyDTO_withoutRelyingPartyID() throws {
    var metadata: JSON = validPasskeyMetadata
    metadata.passkey.rp_id = .null
    let resource: ResourceDTO = try self.passkeyDTO(metadata: metadata)

    XCTAssertThrowsError(try resource.validate(resourceTypes: [self.resourceType]))
  }

  func test_validate_rejectsPasskeyDTO_withShortCredentialID() throws {
    var metadata: JSON = validPasskeyMetadata
    metadata.passkey.credential_id = "AQI"
    let resource: ResourceDTO = try self.passkeyDTO(metadata: metadata)

    XCTAssertThrowsError(try resource.validate(resourceTypes: [self.resourceType]))
  }

  func test_validate_acceptsSecret_matchingMetadata() {
    XCTAssertNoThrow(try self.passkeyWithSecret().validate())
  }

  func test_validate_acceptsEmptyUsername() {
    var resource: Resource = self.passkeyWithSecret()
    resource.meta.username = .string("")
    resource.secret.username = .string("")

    XCTAssertNoThrow(try resource.validate())
  }

  func test_validate_acceptsEmptyName() {
    var resource: Resource = self.passkeyWithSecret()
    resource.meta.name = .string("")

    XCTAssertNoThrow(try resource.validate())
  }

  func test_validate_rejectsName_overLimitInCodePoints() {
    var resource: Resource = self.passkeyWithSecret()
    // 128 characters, each a letter with a combining accent, 256 code points
    resource.meta.name = .string(String(repeating: "e\u{0301}", count: 128))

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsDescription_overLimitInCodePoints() {
    var resource: Resource = self.passkeyWithSecret()
    // 5 001 characters, 10 002 code points
    resource.meta.description = .string(String(repeating: "e\u{0301}", count: 5_001))

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validated_rejectsSecretUsername_overLimitInCodePoints() {
    var resource: Resource = self.passkeyWithSecret()
    // checked on its own, the whole resource validation fails earlier on the metadata copy
    resource.secret.username = .string(String(repeating: "e\u{0301}", count: 127))
    XCTAssertTrue(resource.validated(\.secret.username).isValid)

    resource.secret.username = .string(String(repeating: "e\u{0301}", count: 128))

    XCTAssertFalse(resource.validated(\.secret.username).isValid)
  }

  func test_validate_rejectsUsername_overLimitInCodePoints() {
    var resource: Resource = self.passkeyWithSecret()
    let username: String = String(repeating: "e\u{0301}", count: 128)
    resource.meta.username = .string(username)
    resource.secret.username = .string(username)

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_acceptsPRFSupportFlag() {
    var resource: Resource = self.passkeyWithSecret()
    resource.meta.passkey.prf_support = .bool(true)

    XCTAssertNoThrow(try resource.validate())
  }

  func test_validate_rejectsMissingPRFSupport() {
    var resource: Resource = self.passkeyWithSecret()
    resource.meta.passkey.prf_support = .null

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsPRFSupport_notStoredAsBoolean() {
    var resource: Resource = self.passkeyWithSecret()
    resource.meta.passkey.prf_support = .string("true")

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withRelyingPartyIDDifferentFromMetadata() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.rp_id = .string("evil.example")

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withCredentialIDDifferentFromMetadata() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.credential_id = .string(otherCredentialID)

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withUsernameDifferentFromMetadata() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.username = .string("mallory")

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withoutUsername() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.username = .null

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withoutRelyingPartyID() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.rp_id = .null

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withoutResourceTypeSlug() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.resource_type_slug = .null

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withOtherResourceTypeSlug() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.resource_type_slug = .string("v5-default")

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withoutPasskeyObject() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey = .null

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_acceptsUserDisplayName_withinLimit() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.user_display_name = .string(String(repeating: "a", count: 255))

    XCTAssertNoThrow(try resource.validate())
  }

  func test_validate_rejectsUserDisplayName_overLimit() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.user_display_name = .string(String(repeating: "a", count: 256))

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withAlgorithmName() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.algorithm = .string("ES256")

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withAlgorithmNotStoredAsInteger() {
    let algorithms: Array<JSON> = [.string("-7"), .float(-7.0), .float(-7.5)]
    for algorithm: JSON in algorithms {
      var resource: Resource = self.passkeyWithSecret()
      resource.secret.passkey.algorithm = algorithm

      XCTAssertThrowsError(try resource.validate(), "Expected \(algorithm) to be rejected")
      XCTAssertNil(resource.passkeyPrivateKey, "Expected no private key for \(algorithm)")
    }
  }

  func test_validate_rejectsSecret_withOtherAlgorithm() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.algorithm = .integer(-257)

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsPrivateKey_outsideLengthLimits() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.private_key = .string(String(repeating: "A", count: 89))
    XCTAssertThrowsError(try resource.validate())

    resource.secret.passkey.private_key = .string(String(repeating: "A", count: 257))
    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsPrivateKey_withPadding() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.private_key = .string(String(repeating: "A", count: 98) + "==")

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsCredentialID_withBase64Characters() {
    var resource: Resource = self.passkeyWithSecret()
    let base64CredentialID: JSON = .string(String(repeating: "+", count: 22))
    resource.meta.passkey.credential_id = base64CredentialID
    resource.secret.passkey.credential_id = base64CredentialID

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsCredentialID_withLengthNotProducedByBase64URL() {
    var resource: Resource = self.passkeyWithSecret()
    // 25 characters: the last one would carry less than a byte
    let truncatedCredentialID: JSON = .string(String(repeating: "A", count: 25))
    resource.meta.passkey.credential_id = truncatedCredentialID
    resource.secret.passkey.credential_id = truncatedCredentialID

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsUserHandle_shorterThan2Characters() {
    var resource: Resource = self.passkeyWithSecret()
    resource.meta.passkey.user_handle = .string("A")

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_acceptsRelyingPartyID_whichIsHost() {
    let relyingPartyIDs: Array<String> = [
      "login.webauthn.io",
      "localhost",
      "xn--bcher-kva.example",
      "_service.webauthn.io",
      "123.webauthn.io",
      String(repeating: "a", count: 63) + ".io",
    ]
    for relyingPartyID: String in relyingPartyIDs {
      var resource: Resource = self.passkeyWithSecret()
      resource.meta.passkey.rp_id = .string(relyingPartyID)
      resource.secret.passkey.rp_id = .string(relyingPartyID)

      XCTAssertNoThrow(try resource.validate(), "Expected \(relyingPartyID) to be accepted")
    }
  }

  func test_validate_rejectsRelyingPartyID_whichIsNotHost() {
    let relyingPartyIDs: Array<String> = [
      "https://webauthn.io",
      "webauthn.io/path",
      "-webauthn.io",
      "webauthn..io",
      "web authn.io",
      "webauthn.io.",
      String(repeating: "a", count: 64) + ".io",
      "WebAuthn.io",
      "webauthn.io:443",
      "192.168.0.1",
      "webauthn._io",
      "webauthn.123",
      "bücher.example",
    ]
    for relyingPartyID: String in relyingPartyIDs {
      var resource: Resource = self.passkeyWithSecret()
      resource.meta.passkey.rp_id = .string(relyingPartyID)
      resource.secret.passkey.rp_id = .string(relyingPartyID)

      XCTAssertThrowsError(try resource.validate(), "Expected \(relyingPartyID) to be rejected")
    }
  }

  func test_validate_acceptsHMACCredentials() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.hmac_credentials = validHMACCredentials

    XCTAssertNoThrow(try resource.validate())
  }

  func test_validate_rejectsHMACCredentials_withOtherLength() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.hmac_credentials = validHMACCredentials
    resource.secret.passkey.hmac_credentials.cred_with_uv = .string(String(repeating: "A", count: 42))
    XCTAssertThrowsError(try resource.validate())

    resource.secret.passkey.hmac_credentials.cred_with_uv = .string(String(repeating: "A", count: 44))
    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsHMACCredentials_withOtherAlgorithm() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.hmac_credentials = validHMACCredentials
    resource.secret.passkey.hmac_credentials.algorithm = .string("hmac-sha512")

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsHMACCredentials_withoutCredentialWithoutUserVerification() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.passkey.hmac_credentials = validHMACCredentials
    resource.secret.passkey.hmac_credentials.cred_without_uv = .null

    XCTAssertThrowsError(try resource.validate())
  }

  private func passkeyWithSecret() -> Resource {
    var resource: Resource = .init(type: self.resourceType)
    resource.meta.name = .string("webauthn.io")
    resource.meta.username = .string("alice")
    resource.meta.passkey.rp_id = .string("webauthn.io")
    resource.meta.passkey.credential_id = .string(credentialID)
    resource.meta.passkey.user_handle = .string("-_8")
    resource.meta.passkey.prf_support = .bool(true)
    resource.secret.object_type = .string("PASSBOLT_SECRET_DATA")
    resource.secret.username = .string("alice")
    resource.secret.resource_type_slug = .string("v5-passkey")
    resource.secret.passkey.private_key = .string(Data(repeating: 0x0A, count: 138).base64URLEncodedString())
    resource.secret.passkey.algorithm = .integer(-7)
    resource.secret.passkey.rp_id = .string("webauthn.io")
    resource.secret.passkey.credential_id = .string(credentialID)
    return resource
  }

  private func passkeyDTO(
    metadata: JSON
  ) throws -> ResourceDTO {
    let resourceID: Resource.ID = .init(rawValue: PassboltID())
    var resource: ResourceDTO = .init(
      id: resourceID,
      typeID: self.resourceType.id,
      parentFolderID: .none,
      favoriteID: .none,
      name: metadata.name.stringValue ?? "",
      permission: .owner,
      permissions: .init(),
      uri: .none,
      username: .none,
      description: .none,
      tags: .init(),
      modified: .now,
      expired: .none
    )
    resource.metadata = try .init(
      resourceId: resourceID,
      data: JSONEncoder().encode(metadata)
    )
    return resource
  }
}

// 16 bytes, the shortest credential ID allowed
private let credentialID: String = Data(repeating: 0x01, count: 16).base64URLEncodedString()
private let otherCredentialID: String = Data(repeating: 0x02, count: 16).base64URLEncodedString()

private let validPasskeyMetadata: JSON = [
  "name": "webauthn.io",
  "username": "alice",
  "passkey": [
    "rp_id": "webauthn.io",
    "credential_id": .string(credentialID),
    "user_handle": "-_8",
    "prf_support": true,
  ],
]

private let validHMACCredentials: JSON = .object([
  "algorithm": .string("hmac-sha256"),
  "cred_with_uv": .string(Data(repeating: 0x03, count: 32).base64URLEncodedString()),
  "cred_without_uv": .string(Data(repeating: 0x04, count: 32).base64URLEncodedString()),
])
