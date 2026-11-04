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

  func test_v5Passkey_secretFields_areHidden() {
    let paths: Array<Resource.FieldPath> = [
      \.secret.private_key, \.secret.algorithm, \.secret.rp_id, \.secret.credential_id, \.secret.hmac_secret,
    ]
    for path: Resource.FieldPath in paths {
      guard case .hidden = self.resourceType.fieldSpecification(for: path)?.semantics
      else { return XCTFail("Expected hidden semantics for \(path)") }
    }
  }

  func test_v5Passkey_passkeyAttributes_areReadOnly() {
    let paths: Array<Resource.FieldPath> = [
      \.meta.rp_id, \.meta.rp_name, \.meta.credential_id, \.meta.user_handle, \.meta.user_display_name,
    ]
    for path: Resource.FieldPath in paths {
      guard case .readOnlyText = self.resourceType.fieldSpecification(for: path)?.semantics
      else { return XCTFail("Expected read-only semantics for \(path)") }
    }
  }

  func test_passkey_decodesMetadataAndSecret() throws {
    var resource: Resource = .init(type: self.resourceType)
    resource.meta.username = .string("alice")
    resource.meta.rp_id = .string("webauthn.io")
    resource.meta.credential_id = .string(Data([0x01, 0x02]).base64URLEncodedString())
    resource.meta.user_handle = .string(Data([0xFB, 0xFF]).base64URLEncodedString())
    resource.secret.private_key = .string(Data([0x0A]).base64URLEncodedString())
    resource.secret.algorithm = .string("ES256")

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
    resource.secret.private_key = .string(Data([0x0A]).base64URLEncodedString())
    resource.secret.algorithm = .string("RS256")

    XCTAssertNil(resource.passkeyPrivateKey)
  }

  func test_passkey_isNil_whenRequiredMetadataIsMissing() {
    let paths: Array<ResourceType.FieldPath> = [
      \.meta.rp_id,
      \.meta.credential_id,
      \.meta.user_handle,
    ]
    for path: ResourceType.FieldPath in paths {
      var resource: Resource = .init(type: self.resourceType)
      resource.meta.rp_id = .string("webauthn.io")
      resource.meta.credential_id = .string(Data([0x01, 0x02]).base64URLEncodedString())
      resource.meta.user_handle = .string(Data([0xFB, 0xFF]).base64URLEncodedString())
      // missing required fields are initialized as empty strings
      resource[keyPath: path] = .string("")

      XCTAssertNil(resource.passkey, "Expected no passkey without \(path)")
    }
  }

  func test_passkey_isNil_forOtherResourceTypes() {
    var resource: Resource = .init(type: .init(id: .init(), slug: .v5Default))
    resource.meta.rp_id = .string("webauthn.io")

    XCTAssertNil(resource.passkey)
  }

  func test_validate_acceptsPasskeyDTO_withPasskeyMetadata() throws {
    let resource: ResourceDTO = try self.passkeyDTO(
      metadata: [
        "name": "webauthn.io",
        "rp_id": "webauthn.io",
        "credential_id": "AQI",
        "user_handle": "-_8",
      ]
    )

    XCTAssertNoThrow(try resource.validate(resourceTypes: [self.resourceType]))
  }

  func test_validate_rejectsPasskeyDTO_withoutRelyingPartyID() throws {
    let resource: ResourceDTO = try self.passkeyDTO(
      metadata: [
        "name": "webauthn.io",
        "credential_id": "AQI",
        "user_handle": "-_8",
      ]
    )

    XCTAssertThrowsError(try resource.validate(resourceTypes: [self.resourceType]))
  }

  func test_validate_acceptsSecret_matchingMetadata() {
    XCTAssertNoThrow(try self.passkeyWithSecret().validate())
  }

  func test_validate_rejectsSecret_withRelyingPartyIDDifferentFromMetadata() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.rp_id = .string("evil.example")

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withCredentialIDDifferentFromMetadata() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.credential_id = .string("AQM")

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_rejectsSecret_withoutRelyingPartyID() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.rp_id = .null

    XCTAssertThrowsError(try resource.validate())
  }

  func test_validate_acceptsHMACSecret_withExactly43Characters() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.hmac_secret = .string(Data(repeating: 0x01, count: 32).base64URLEncodedString())

    XCTAssertNoThrow(try resource.validate())
  }

  func test_validate_rejectsHMACSecret_withOtherLength() {
    var resource: Resource = self.passkeyWithSecret()
    resource.secret.hmac_secret = .string(String(repeating: "A", count: 42))
    XCTAssertThrowsError(try resource.validate())

    resource.secret.hmac_secret = .string(String(repeating: "A", count: 44))
    XCTAssertThrowsError(try resource.validate())
  }

  private func passkeyWithSecret() -> Resource {
    var resource: Resource = .init(type: self.resourceType)
    resource.meta.name = .string("webauthn.io")
    resource.meta.rp_id = .string("webauthn.io")
    resource.meta.credential_id = .string("AQI")
    resource.meta.user_handle = .string("-_8")
    resource.secret.private_key = .string(Data([0x0A]).base64URLEncodedString())
    resource.secret.algorithm = .string("ES256")
    resource.secret.rp_id = .string("webauthn.io")
    resource.secret.credential_id = .string("AQI")
    return resource
  }

  private func passkeyDTO(
    metadata: Dictionary<String, String>
  ) throws -> ResourceDTO {
    let resourceID: Resource.ID = .init(rawValue: PassboltID())
    var resource: ResourceDTO = .init(
      id: resourceID,
      typeID: self.resourceType.id,
      parentFolderID: .none,
      favoriteID: .none,
      name: metadata["name"] ?? "",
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
