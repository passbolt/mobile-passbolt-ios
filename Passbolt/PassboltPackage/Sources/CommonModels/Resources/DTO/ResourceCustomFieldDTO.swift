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

/// Custom field of a resource, its key and value can be stored in the metadata or in the secret part.
public struct ResourceCustomFieldDTO: Sendable, Identifiable {

  public typealias ID = Tagged<UUID, Self>

  /// Key and value of a custom field as stored in a single resource part.
  public struct Part: Sendable, Equatable {

    public let key: String?
    public let value: String?

    public init(
      key: String?,
      value: String?
    ) {
      self.key = key
      self.value = value
    }
  }

  public let id: ID
  public let type: ResourceCustomFieldType
  /// Part stored in the resource metadata (`metadata_key`, `metadata_value`).
  public let metadata: Part?
  /// Part stored in the resource secret (`secret_key`, `secret_value`).
  public let secret: Part?

  public var key: String? {
    metadata?.key ?? secret?.key
  }

  public var value: String? {
    metadata?.value ?? secret?.value
  }

  /// Parses a custom field from the metadata part of a resource.
  /// Only `metadata_key` and `metadata_value` are read, other properties are ignored as the schema allows them.
  public init?(metadataJSON json: JSON) {
    guard
      let id: ID = .init(json: json.id),
      let type: ResourceCustomFieldType = .init(json: json.type)
    else {
      return nil
    }

    self.init(
      id: id,
      type: type,
      metadata: .init(
        key: json.metadata_key.stringValue,
        value: json.metadata_value.stringValue
      ),
      secret: .none
    )
  }

  /// Parses a custom field from the secret part of a resource.
  /// Only `secret_key` and `secret_value` are read, other properties are ignored as the schema allows them.
  public init?(secretJSON json: JSON) {
    guard
      let id: ID = .init(json: json.id),
      let type: ResourceCustomFieldType = .init(json: json.type)
    else {
      return nil
    }

    self.init(
      id: id,
      type: type,
      metadata: .none,
      secret: .init(
        key: json.secret_key.stringValue,
        value: json.secret_value.stringValue
      )
    )
  }

  private init(
    id: ID,
    type: ResourceCustomFieldType,
    metadata: Part?,
    secret: Part?
  ) {
    self.id = id
    self.type = type
    self.metadata = metadata
    self.secret = secret
  }

  /// Validates the field combined from metadata and secret parts.
  public func validate() throws {
    let hasMetadataKey: Bool = metadata?.key != .none
    let hasSecretKey: Bool = secret?.key != .none
    if hasMetadataKey == false && hasSecretKey == false {
      throw InvalidValue.invalid(
        validationRule: ValidationRule.missingKey,
        value: key,
        displayable: "One of metadataKey or secretKey must be provided."
      )
    }
    if hasMetadataKey && hasSecretKey {
      throw InvalidValue.invalid(
        validationRule: ValidationRule.invalidKey,
        value: key,
        displayable: "Only one of metadataKey or secretKey can be provided."
      )
    }

    try validateLimits()
  }

  /// Validates limits defined by the resource type schema for every available part.
  /// The key is optional here as it may be provided by the other part.
  public func validateLimits() throws {
    for part: Part in [metadata, secret].compactMap({ (part: Part?) -> Part? in part }) {
      if let key: String = part.key, key.count > Self.maxKeyLength {
        throw InvalidValue.invalid(
          validationRule: ValidationRule.keyTooLong,
          value: key,
          displayable: "Key must have less than 256 characters."
        )
      }

      if let value: String = part.value, value.count > Self.maxValueLength {
        throw InvalidValue.invalid(
          validationRule: ValidationRule.valueTooLong,
          value: value,
          displayable: "Value must have less than \(Self.maxValueLength) characters."
        )
      }
    }
  }

  /// Combines parts of the same field, `nil` when both fields provide the same part.
  public func combined(with other: ResourceCustomFieldDTO) -> ResourceCustomFieldDTO? {
    guard id == other.id, type == other.type else {
      return .none
    }
    if (metadata != .none && other.metadata != .none) || (secret != .none && other.secret != .none) {
      return .none
    }

    return .init(
      id: id,
      type: type,
      metadata: metadata ?? other.metadata,
      secret: secret ?? other.secret
    )
  }

  struct ValidationRule {
    static let missingKey: StaticString = "missingKey"
    static let invalidKey: StaticString = "invalidKey"
    static let keyTooLong: StaticString = "keyTooLong"
    static let valueTooLong: StaticString = "valueTooLong"
  }
}

extension JSON {

  /// Custom fields of the metadata part, see `ResourceCustomFieldDTO.init(metadataJSON:)`.
  public var metadataCustomFieldDTOs: Array<ResourceCustomFieldDTO>? {
    arrayValue?.compactMap { (json: JSON) -> ResourceCustomFieldDTO? in ResourceCustomFieldDTO(metadataJSON: json) }
  }

  /// Custom fields of the secret part, see `ResourceCustomFieldDTO.init(secretJSON:)`.
  public var secretCustomFieldDTOs: Array<ResourceCustomFieldDTO>? {
    arrayValue?.compactMap { (json: JSON) -> ResourceCustomFieldDTO? in ResourceCustomFieldDTO(secretJSON: json) }
  }
}

extension Array where Element == ResourceCustomFieldDTO {

  public func combined(with other: Self) -> Self {
    // combine two arrays of ResourceCustomFieldDTOs
    var combined: Array<ResourceCustomFieldDTO> = self

    for field in other {
      if let existingIndex: Index = combined.firstIndex(where: { $0.id == field.id }) {
        if let combinedField: ResourceCustomFieldDTO = combined[existingIndex].combined(with: field) {
          combined[existingIndex] = combinedField
        }
      }
      else {
        combined.append(field)
      }
    }
    return combined
  }
}

extension ResourceCustomFieldDTO {

  fileprivate static let maxKeyLength: Int = 255
  fileprivate static let maxValueLength: Int = 20_000
}
