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

import struct Foundation.Data
import class Foundation.JSONDecoder

public struct ResourceType {

  public typealias ID = Tagged<PassboltID, Self>
  // All actual fields from the specification are read/write
  public typealias FieldPath = WritableKeyPath<Resource, JSON> & Sendable
  // Computed fields are read only but it also contains all actual fields
  public typealias ComputedFieldPath = KeyPath<Resource, JSON>

  public let id: ID
  public let specification: ResourceSpecification
  public let orderedFields: OrderedSet<ResourceFieldSpecification>
  public let containsUndefinedFields: Bool
  public let isDeleted: Bool
  // internal cache to quickly access common things
  // and provide support for special, computed fields
  internal var flattenedFields: Dictionary<ComputedFieldPath, ResourceFieldSpecification>
  internal var metaPaths: Set<ComputedFieldPath>
  internal var secretPaths: Set<ComputedFieldPath>

  public init(
    id: ID,
    isDeleted: Bool = false,
    specification: ResourceSpecification
  ) {
    self.id = id
    self.specification = specification
    self.orderedFields = specification.metaFields
      .union(specification.secretFields)
      .asOrderedSet()
    self.isDeleted = isDeleted
    self.containsUndefinedFields =
      specification.slug == .placeholder
      || specification.secretFields.contains(where: { (field: ResourceFieldSpecification) in
        if case .undefined = field.semantics {
          return true
        }
        else {
          return false
        }
      })
      || specification.metaFields.contains(where: { (field: ResourceFieldSpecification) in
        if case .undefined = field.semantics {
          return true
        }
        else {
          return false
        }
      })

    // prepare cache for quick access to fields
    func paths(
      for field: ResourceFieldSpecification
    ) -> Set<FieldPath> {
      var result: Set<FieldPath> = [field.path]
      if case .structure(let nestedFields) = field.content {
        for field in nestedFields {
          result.formUnion(paths(for: field))
        }
        return result
      }
      else {
        return result
      }
    }

    func fields(
      for field: ResourceFieldSpecification
    ) -> Dictionary<FieldPath, ResourceFieldSpecification> {
      var result: Dictionary<FieldPath, ResourceFieldSpecification> = [field.path: field]
      if case .structure(let nestedFields) = field.content {
        for field in nestedFields {
          result.merge(fields(for: field), uniquingKeysWith: { $1 })
        }
        return result
      }
      else {
        return result
      }
    }

    self.flattenedFields = .init()
    self.metaPaths = .init()
    self.secretPaths = .init()

    for field in specification.metaFields {
      self.metaPaths.formUnion(paths(for: field))
      self.flattenedFields.merge(fields(for: field), uniquingKeysWith: { $1 })
    }

    for field in specification.secretFields {
      self.secretPaths.formUnion(paths(for: field))
      self.flattenedFields.merge(fields(for: field), uniquingKeysWith: { $1 })
    }

    // add computed fields in order to properly find and resolve them

    // find name field, it has to be always available
    self.flattenedFields[\.nameField] = self.orderedFields
      .first(where: { (specification: ResourceFieldSpecification) in
        if specification.path == \.meta.name {
          return true
        }
        else {
          return false
        }
      })

    // find first field with password semantics
    self.flattenedFields[\.firstPassword] = self.orderedFields
      .first(where: { (specification: ResourceFieldSpecification) in
        if case .password = specification.semantics {
          return true
        }
        else {
          return false
        }
      })

    // find first field with totp semantics
    self.flattenedFields[\.firstTOTP] = self.orderedFields
      .first(where: { (specification: ResourceFieldSpecification) in
        if case .totp = specification.semantics {
          return true
        }
        else {
          return false
        }
      })

    // can't guess which description it will be,
    // proritizing encrypted one, description has a special handling
    self.flattenedFields[\.description] =
      specification.secretFields
      .first(where: { (specification: ResourceFieldSpecification) in
        if specification.path == \.secret.description {
          return true
        }
        else {
          return false
        }
      })
      ?? specification.metaFields
      .first(where: { (specification: ResourceFieldSpecification) in
        if specification.path == \.meta.description {
          return true
        }
        else {
          return false
        }
      })
  }

  public init(
    id: ID,
    isDeleted: Bool = false,
    slug: ResourceSpecification.Slug
  ) {
    let specification: ResourceSpecification = .specification(for: slug)

    self.init(
      id: id,
      isDeleted: isDeleted,
      specification: specification
    )
  }

  public init(
    id: ID,
    slug: ResourceSpecification.Slug,
    metaFields: OrderedSet<ResourceFieldSpecification>,
    secretFields: OrderedSet<ResourceFieldSpecification>
  ) {
    self.init(
      id: id,
      specification: .init(
        slug: slug,
        metaFields: metaFields,
        secretFields: secretFields
      )
    )
  }
}

extension ResourceType: Sendable {}
extension ResourceType: Equatable {}

extension ResourceType {
  // swift-format-ignore: NeverForceUnwrap
  public static var placeholder: Self {
    .init(
      id: .init(
        uuidString: "00000000-0000-0000-0000-000000000000"
      )!,
      specification: .placeholder
    )
  }
}

extension ResourceType {

  public var isV4ResourceType: Bool {
    ResourceSpecification.Slug.v4Types.contains(self.specification.slug)
  }

  public var hasUnstructuredSecret: Bool {
    // if there is a field straight to the secret without any nested field
    // this is treated as special case without internal secret structure available
    // it can be either legacy or placeholder resource where there is none structure
    // or it was not available to parse and check,
    // it has to be the only element in secret specification
    self.secretPaths.count == 1 && self.secretPaths.contains(\.secret)
  }

  public var attachedOTPSlug: ResourceSpecification.Slug? {
    // only types where we know how to add OTP are supported
    switch self.specification.slug {
    case .passwordWithDescription:
      return .passwordWithTOTP
    case .v5Default:
      return .v5DefaultWithTOTP
    case .v5Password:
      return .v5DefaultWithTOTP
    case .passwordWithTOTP:
      return .passwordWithTOTP
    case .totp:
      return .totp
    case .v5StandaloneTOTP:
      return .v5StandaloneTOTP
    case .v5DefaultWithTOTP:
      return .v5DefaultWithTOTP
    case .v5CustomFields, .v5StandaloneNote:
      return .v5DefaultWithTOTP
    case _:
      return .none
    }
  }

  public func slugByAttachingPassword() -> ResourceSpecification.Slug? {
    switch self.specification.slug {
    case .v5StandaloneTOTP:
      return .v5DefaultWithTOTP
    case .totp:
      return .passwordWithTOTP
    case .v5CustomFields, .v5StandaloneNote:
      return .v5Default
    case _:
      return .none  // should not be possible, as other types already have password
    }
  }

  public var v5UpgradedSlug: ResourceSpecification.Slug? {
    switch self.specification.slug {
    case .password:
      return .v5Password
    case .passwordWithDescription:
      return .v5Default
    case .passwordWithTOTP:
      return .v5DefaultWithTOTP
    case .totp:
      return .v5StandaloneTOTP
    case _:
      return .none
    }
  }

  public var detachedOTPSlug: ResourceSpecification.Slug? {
    // only types where we know how to remove OTP are supported
    switch self.specification.slug {
    case .passwordWithTOTP:
      return .passwordWithDescription
    case .v5DefaultWithTOTP:
      return .v5Default
    case .totp:
      return .none

    case let slug:
      return slug
    }
  }

  public func slugByAttachingNote() -> ResourceSpecification.Slug? {
    switch self.specification.slug {
    case .password, .passwordWithDescription:
      return .passwordWithDescription
    case .v5Default, .v5Password, .v5CustomFields:
      return .v5Default
    case .passwordWithTOTP, .totp:
      return .passwordWithTOTP
    case .v5DefaultWithTOTP, .v5StandaloneTOTP:
      return .v5DefaultWithTOTP
    case .v5PinCode:
      return .v5PinCode  // pin code supports note directly
    case _:
      return .none
    }
  }

  public func slugByRemovingNote() -> ResourceSpecification.Slug? {
    switch self.specification.slug {
    case .password, .passwordWithDescription:
      // once moved to password description, there is no way of going back to simple password
      return .passwordWithDescription
    case .v5Default, .v5Password:
      return .v5Default
    case .v5StandaloneTOTP, .totp:
      return .none  // shouldn't be possible to remove note from standalone OTP as it should not exist
    case .passwordWithTOTP:
      return .passwordWithTOTP
    case .v5DefaultWithTOTP:
      return .v5DefaultWithTOTP
    case .v5PinCode:
      return .v5PinCode  // pin code supports note directly
    case _:
      return .none
    }
  }

  public func validator(
    for path: ComputedFieldPath
  ) -> Validator<JSON> {
    self.flattenedFields[path]?.validator
      ?? .alwaysInvalid(displayable: "error.resource.field.unknown")
  }

  public func displayableName(
    forField path: ComputedFieldPath
  ) -> DisplayableString? {
    self.flattenedFields[path]?.name.displayable
  }

  public func contains(
    _ path: ComputedFieldPath
  ) -> Bool {
    self.flattenedFields.keys.contains(path)
  }

  public func fieldSpecification(
    for path: ComputedFieldPath
  ) -> ResourceFieldSpecification? {
    self.flattenedFields[path]
  }

  internal func validate(
    _ resource: Resource
  ) throws {
    for fieldSpecification in self.specification.metaFields {
      try fieldSpecification.validate(resource.meta[dynamicMember: fieldSpecification.specificationName.rawValue])
    }
    if self.specification.slug == .v5Passkey {
      try self.validatePasskeyUsernameIsPresent(resource)
    }  // else no type specific metadata rules
    if !resource.secretAvailable {
      // skip secret validation if there is no secret
    }
    else if self.isSecretOfOtherType(resource.secret) {
      throw
        InvalidInputData
        .error(message: "Secret of other resource type")
    }
    else if self.specification.secretFields.count == 1, let fieldSpecification = self.specification.secretFields.first,
      fieldSpecification.path == \.secret,
      case .string = fieldSpecification.content
    {
      // fallback for legacy resource where secret was just plain field
      try fieldSpecification.validate(resource.secret)
    }
    else {
      if let objectType = resource.secret[keyPath: \.object_type].stringValue,
        objectType != MetadataObjectType.secretData.rawValue
      {
        throw
          InvalidInputData
          .error(message: "Invalid secret object type")
      }
      for fieldSpecification in self.specification.secretFields {
        try fieldSpecification.validate(resource.secret[dynamicMember: fieldSpecification.specificationName.rawValue])
      }
      if self.specification.slug == .v5Passkey {
        // a new secret gets its object type when it is sent
        guard
          resource.isLocal
            || resource.secret[keyPath: \.object_type] == .string(MetadataObjectType.secretData.rawValue)
        else {
          throw
            InvalidInputData
            .error(message: "Missing passkey secret object type")
        }
        try self.validatePasskeyAlgorithmIsInteger(resource)
        try self.validatePasskeySecretMatchesMetadata(resource)
      }  // else no cross field rules
    }
  }

  /// Secret marked with a type other than this one.
  /// An unstructured secret is any text, only the passkey marker in its JSON is refused.
  private func isSecretOfOtherType(
    _ secret: JSON
  ) -> Bool {
    // `stringValue` also encodes objects, only a JSON string is an unstructured secret
    if case .string(let unstructuredSecret) = secret {
      guard
        self.specification.slug != .v5Passkey,
        let decoded: JSON = try? JSONDecoder.default.decode(JSON.self, from: Data(unstructuredSecret.utf8))
      else { return false }
      return decoded[keyPath: \.resource_type_slug]
        == .string(ResourceSpecification.Slug.v5Passkey.rawValue)
    }
    else {
      let markedSlug: JSON = secret[keyPath: \.resource_type_slug]
      return markedSlug != .null && markedSlug != .string(self.specification.slug.rawValue)
    }
  }

  /// Passkey user name is required but may be empty, required fields are refused when empty.
  private func validatePasskeyUsernameIsPresent(
    _ resource: Resource
  ) throws {
    guard case .string = resource.meta.username
    else {
      guard let fieldSpecification: ResourceFieldSpecification = self.fieldSpecification(for: \.meta.username)
      else {
        throw
          InvalidInputData
          .error(message: "Passkey username is missing")
      }
      throw
        InvalidResourceField
        .type(
          specification: fieldSpecification,
          path: \.meta.username,
          value: resource.meta.username
        )
    }
  }

  /// Passkey algorithm has to be a JSON integer, the shared int rule also accepts numeric strings and floats.
  private func validatePasskeyAlgorithmIsInteger(
    _ resource: Resource
  ) throws {
    guard case .integer = resource.secret.passkey.algorithm
    else {
      guard
        let fieldSpecification: ResourceFieldSpecification = self.fieldSpecification(for: \.secret.passkey.algorithm)
      else {
        throw
          InvalidInputData
          .error(message: "Passkey algorithm is not an integer")
      }
      throw
        InvalidResourceField
        .type(
          specification: fieldSpecification,
          path: \.secret.passkey.algorithm,
          value: resource.secret.passkey.algorithm
        )
    }
  }

  /// Passkey identifiers are duplicated in the secret to bind it to the metadata, both copies have to be equal.
  private func validatePasskeySecretMatchesMetadata(
    _ resource: Resource
  ) throws {
    let pairedPaths: Array<(secret: Resource.FieldPath, meta: Resource.FieldPath)> = [
      (secret: \.secret.passkey.rp_id, meta: \.meta.passkey.rp_id),
      (secret: \.secret.passkey.credential_id, meta: \.meta.passkey.credential_id),
      // the metadata user name is always a string, so a missing copy never matches it
      (secret: \.secret.username, meta: \.meta.username),
    ]
    for paths: (secret: Resource.FieldPath, meta: Resource.FieldPath) in pairedPaths {
      let secretValue: JSON = resource[keyPath: paths.secret]
      guard secretValue != resource[keyPath: paths.meta]
      else { continue }  // values match

      guard let fieldSpecification: ResourceFieldSpecification = self.fieldSpecification(for: paths.secret)
      else {
        throw
          InvalidInputData
          .error(message: "Passkey secret is missing or does not match its metadata")
      }
      throw
        InvalidResourceField
        .custom(
          "Passkey secret is missing or does not match its metadata",
          specification: fieldSpecification,
          path: paths.secret,
          value: secretValue
        )
    }
  }
}

extension KeyPath: @unchecked @retroactive Sendable {}
