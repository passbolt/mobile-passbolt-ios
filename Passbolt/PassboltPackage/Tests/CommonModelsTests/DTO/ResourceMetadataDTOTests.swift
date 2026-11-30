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

import TestExtensions

@testable import CommonModels

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverForceUnwrap
final class ResourceMetadataDTOTests: TestCase {
  func test_creatingResourceMetadataDTO_fromJSON() throws {
    let json = """
      {
        "name": "test name",
        "description": "test description",
        "username": "test username"
      }
      """

    let data = json.data(using: .utf8)!
    let metadata = try ResourceMetadataDTO(resourceId: .init(), data: data)
    XCTAssertEqual(metadata.name, "test name")
    XCTAssertEqual(metadata.description, "test description")
    XCTAssertEqual(metadata.username, "test username")
  }

  func test_creatingResourceMetadataDTO_fromResourceDTO() throws {
    let name = "test name"
    let description = "test description"
    let username = "test username"

    let resource = createResourceDTO(name: name, description: description, username: username)

    let metadata = try ResourceMetadataDTO(resource: resource)
    XCTAssertEqual(metadata.name, name)
    XCTAssertEqual(metadata.description, description)
    XCTAssertEqual(metadata.username, username)
    XCTAssertEqual(metadata.resourceId, resource.id)
  }

  func test_resourceValidation_nameMustHaveLessThan256Characters() throws {
    let name = String(repeating: "a", count: 256)
    let resource = createResourceDTO(name: name)

    let metadata = try ResourceMetadataDTO(resource: resource)
    verifyIfTriggersValidationError(
      try metadata.validate(with: resource, slug: .none),
      validationRule: ResourceMetadataDTO.ValidationRule.nameTooLong
    )
  }

  func test_resourceValidation_nameMustNotBeEmpty() throws {
    let resource = createResourceDTO(name: "")

    let metadata = try ResourceMetadataDTO(resource: resource)
    verifyIfTriggersValidationError(
      try metadata.validate(with: resource, slug: .none),
      validationRule: ResourceMetadataDTO.ValidationRule.nameEmpty
    )
  }

  func test_resourceValidation_usernameMustHaveLessThan256Characters() throws {
    let username = String(repeating: "a", count: 256)
    let resource = createResourceDTO(name: "test name", username: username)

    let metadata = try ResourceMetadataDTO(resource: resource)
    verifyIfTriggersValidationError(
      try metadata.validate(with: resource, slug: .none),
      validationRule: ResourceMetadataDTO.ValidationRule.usernameTooLong
    )
  }

  func test_resourceValidation_descriptionMustHaveLessThan10kCharacters() throws {
    let description = String(repeating: "a", count: 10_001)
    let resource = createResourceDTO(name: "test name", description: description)

    let metadata = try ResourceMetadataDTO(resource: resource)
    verifyIfTriggersValidationError(
      try metadata.validate(with: resource, slug: .none),
      validationRule: ResourceMetadataDTO.ValidationRule.descriptionTooLong
    )
  }

  func test_resourceValidation_passkeyNameMayBeEmpty() throws {
    let resource: ResourceDTO = createResourceDTO(name: "")

    let metadata: ResourceMetadataDTO = try ResourceMetadataDTO(resource: resource)
    XCTAssertNoThrow(try metadata.validate(with: resource, slug: .v5Passkey))
  }

  func test_resourceValidation_passkeyNameLengthCountsCodePoints() throws {
    // 128 characters, each a letter with a combining accent, 256 code points
    let name: String = String(repeating: "e\u{0301}", count: 128)
    let resource: ResourceDTO = createResourceDTO(name: name)

    let metadata: ResourceMetadataDTO = try ResourceMetadataDTO(resource: resource)
    XCTAssertNoThrow(try metadata.validate(with: resource, slug: .none))
    verifyIfTriggersValidationError(
      try metadata.validate(with: resource, slug: .v5Passkey),
      validationRule: ResourceMetadataDTO.ValidationRule.nameTooLong
    )
  }

  func test_resourceValidation_passkeyUsernameLengthCountsCodePoints() throws {
    let username: String = String(repeating: "e\u{0301}", count: 128)
    let resource: ResourceDTO = createResourceDTO(name: "webauthn.io", username: username)

    let metadata: ResourceMetadataDTO = try ResourceMetadataDTO(resource: resource)
    verifyIfTriggersValidationError(
      try metadata.validate(with: resource, slug: .v5Passkey),
      validationRule: ResourceMetadataDTO.ValidationRule.usernameTooLong
    )
  }

  func test_resourceValidation_passkeyDescriptionLengthCountsCodePoints() throws {
    // 5 001 characters, 10 002 code points
    let description: String = String(repeating: "e\u{0301}", count: 5_001)
    let resource: ResourceDTO = createResourceDTO(name: "webauthn.io", description: description)

    let metadata: ResourceMetadataDTO = try ResourceMetadataDTO(resource: resource)
    XCTAssertNoThrow(try metadata.validate(with: resource, slug: .none))
    verifyIfTriggersValidationError(
      try metadata.validate(with: resource, slug: .v5Passkey),
      validationRule: ResourceMetadataDTO.ValidationRule.descriptionTooLong
    )
  }

  func test_resourceValidation_resourceTypeMustMatchMetadata() throws {
    var resource = createResourceDTO(name: "test name")
    let metadata = try ResourceMetadataDTO(resource: resource)
    resource = createResourceDTO(name: "test name")  // regenerate resource to generate new typeID
    verifyIfTriggersValidationError(
      try metadata.validate(with: resource, slug: .none),
      validationRule: ResourceMetadataDTO.ValidationRule.resourceTypeMismatch
    )
  }

  func test_resourceValidation_customFieldsValidation_succeeds() throws {
    let resource = createResourceDTO(name: "test name", description: "test description", username: "test username")

    // Create metadata from resource (this generates proper JSON with object_type and resource_type_id)
    var metadata = try ResourceMetadataDTO(resource: resource)

    // Modify the internal data to include custom fields
    let json = try JSONDecoder.default.decode(JSON.self, from: metadata.data)
    var modifiedJson = json
    modifiedJson[keyPath: \.custom_fields] = .array([
      .object([
        "id": .string("550e8400-e29b-41d4-a716-446655440000"),
        "type": .string("text"),
        "metadata_key": .string("valid_key"),
        "metadata_value": .string("valid_value"),
      ])
    ])

    let modifiedData = try JSONEncoder.default.encode(modifiedJson)
    metadata = try ResourceMetadataDTO(resourceId: resource.id, data: modifiedData)

    XCTAssertNoThrow(try metadata.validate(with: resource, slug: .none))
  }

  func test_resourceValidation_customFieldsValidation_succeedsForFieldWithoutKey() throws {
    let resource: ResourceDTO = createResourceDTO(name: "test name")
    // metadata_key is optional in the schema, the key may be in the secret part
    let metadata: ResourceMetadataDTO = try metadataWithCustomField(
      [
        "id": .string("550e8400-e29b-41d4-a716-446655440000"),
        "type": .string("text"),
      ],
      for: resource
    )

    XCTAssertNoThrow(try metadata.validate(with: resource, slug: .none))
  }

  func test_resourceValidation_customFieldsValidation_failsForKeyTooLong() throws {
    let resource: ResourceDTO = createResourceDTO(name: "test name")
    let metadata: ResourceMetadataDTO = try metadataWithCustomField(
      [
        "id": .string("550e8400-e29b-41d4-a716-446655440000"),
        "type": .string("text"),
        "metadata_key": .string(String(repeating: "a", count: 256)),
      ],
      for: resource
    )

    verifyIfTriggersValidationError(
      try metadata.validate(with: resource, slug: .none),
      validationRule: ResourceCustomFieldDTO.ValidationRule.keyTooLong
    )
  }

  func test_resourceValidation_customFieldsValidation_succeedsWithEmptyArray() throws {
    let resource = createResourceDTO(name: "test name", description: "test description", username: "test username")

    // Create metadata from resource
    var metadata = try ResourceMetadataDTO(resource: resource)

    // Modify the internal data to include empty custom fields array
    let json = try JSONDecoder.default.decode(JSON.self, from: metadata.data)
    var modifiedJson = json
    modifiedJson[keyPath: \.custom_fields] = .array([])

    let modifiedData = try JSONEncoder.default.encode(modifiedJson)
    metadata = try ResourceMetadataDTO(resourceId: resource.id, data: modifiedData)

    XCTAssertNoThrow(try metadata.validate(with: resource, slug: .none))
  }

  func test_resourceValidation_customFieldsValidation_failsForValueTooLong() throws {
    let resource: ResourceDTO = createResourceDTO(name: "test name")
    let metadata: ResourceMetadataDTO = try metadataWithCustomField(
      [
        "id": .string("550e8400-e29b-41d4-a716-446655440000"),
        "type": .string("text"),
        "metadata_key": .string("valid_key"),
        "metadata_value": .string(String(repeating: "a", count: 20_001)),
      ],
      for: resource
    )

    verifyIfTriggersValidationError(
      try metadata.validate(with: resource, slug: .none),
      validationRule: ResourceCustomFieldDTO.ValidationRule.valueTooLong
    )
  }

  func test_resourceValidation_customFieldsValidation_ignoresSecretKeyInMetadata() throws {
    let resource: ResourceDTO = createResourceDTO(name: "test name")
    let metadata: ResourceMetadataDTO = try metadataWithCustomField(
      [
        "id": .string("550e8400-e29b-41d4-a716-446655440000"),
        "type": .string("text"),
        "secret_key": .string("secret_part_key"),
      ],
      for: resource
    )

    XCTAssertNoThrow(try metadata.validate(with: resource, slug: .none))
    XCTAssertEqual(metadata.customFields.count, 1)
    XCTAssertNil(metadata.customFields.first?.secret)
    XCTAssertNil(metadata.customFields.first?.metadata?.key)
  }

  func test_resourceValidation_customFieldsValidation_ignoresSecretValueInMetadata() throws {
    let resource: ResourceDTO = createResourceDTO(name: "test name")
    let metadata: ResourceMetadataDTO = try metadataWithCustomField(
      [
        "id": .string("550e8400-e29b-41d4-a716-446655440000"),
        "type": .string("text"),
        "metadata_key": .string("valid_key"),
        "secret_value": .string("secret_part_value"),
      ],
      for: resource
    )

    XCTAssertNoThrow(try metadata.validate(with: resource, slug: .none))
    XCTAssertEqual(metadata.customFields.first?.metadata?.key, "valid_key")
    XCTAssertNil(metadata.customFields.first?.secret)
    XCTAssertNil(metadata.customFields.first?.value)
  }

  private func metadataWithCustomField(
    _ customField: Dictionary<String, JSON>,
    for resource: ResourceDTO
  ) throws -> ResourceMetadataDTO {
    var json: JSON = try JSONDecoder.default.decode(
      JSON.self,
      from: ResourceMetadataDTO(resource: resource).data
    )
    json[keyPath: \.custom_fields] = .array([.object(customField)])
    return try ResourceMetadataDTO(
      resourceId: resource.id,
      data: JSONEncoder.default.encode(json)
    )
  }

  private func createResourceDTO(name: String, description: String? = nil, username: String? = nil) -> ResourceDTO {
    ResourceDTO(
      id: .init(),
      typeID: .init(),
      parentFolderID: nil,
      favoriteID: nil,
      name: name,
      permission: .read,
      permissions: [],
      uri: nil,
      username: username,
      description: description,
      tags: [],
      modified: .init(),
      expired: nil
    )
  }
}
