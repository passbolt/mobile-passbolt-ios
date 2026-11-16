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

import CommonModels
import Commons

import struct Foundation.Data

public struct MetadataKeysService: Sendable {
  public var initialize: @Sendable () async throws -> Void
  public var decrypt: @Sendable (String, ForeignReference, EncryptionType) async throws -> Data?
  public var encrypt: @Sendable (String, EncryptionType) async throws -> ArmoredPGPMessage?
  public var encryptForSharing: @Sendable (String) async throws -> (ArmoredPGPMessage, MetadataKeyDTO.ID)?
  public var determineKeyType: @Sendable (Bool) -> EncryptionType?
  public var sendSessionKeys: @Sendable () async throws -> Void
  public var validatePinnedKey: @Sendable () async throws -> KeyValidationResult
  /// Pins and signs the active key, if it is the one with the `expected` fingerprint.
  public var trustKey: @Sendable (_ expected: Fingerprint) async throws -> Void
  public var acknowledgeDeletedKey: @Sendable () async throws -> Void
  public var cleanupDecryptionCache: @Sendable () async throws -> Void
  public var hasAccessToSharedKey: @Sendable (MetadataKeyDTO.ID) async throws -> Bool
  public var ensureCanEncrypt: @Sendable (Resource, Bool) async throws -> Void

  public init(
    initialize: @escaping @Sendable () async throws -> Void,
    decrypt: @escaping @Sendable (String, ForeignReference, EncryptionType) async throws -> Data?,
    encrypt: @escaping @Sendable (String, EncryptionType) async throws -> ArmoredPGPMessage?,
    encryptForSharing: @escaping @Sendable (String) async throws -> (ArmoredPGPMessage, MetadataKeyDTO.ID)?,
    determineKeyType: @escaping @Sendable (Bool) -> EncryptionType?,
    sendSessionKeys: @escaping @Sendable () async throws -> Void,
    validatePinnedKey: @escaping @Sendable () async throws -> KeyValidationResult,
    trustKey: @escaping @Sendable (Fingerprint) async throws -> Void,
    acknowledgeDeletedKey: @escaping @Sendable () async throws -> Void,
    cleanupDecryptionCache: @escaping @Sendable () async throws -> Void,
    hasAccessToSharedKey: @escaping @Sendable (MetadataKeyDTO.ID) async throws -> Bool,
    ensureCanEncrypt: @escaping @Sendable (Resource, Bool) async throws -> Void
  ) {
    self.initialize = initialize
    self.decrypt = decrypt
    self.encrypt = encrypt
    self.encryptForSharing = encryptForSharing
    self.determineKeyType = determineKeyType
    self.sendSessionKeys = sendSessionKeys
    self.validatePinnedKey = validatePinnedKey
    self.trustKey = trustKey
    self.acknowledgeDeletedKey = acknowledgeDeletedKey
    self.cleanupDecryptionCache = cleanupDecryptionCache
    self.hasAccessToSharedKey = hasAccessToSharedKey
    self.ensureCanEncrypt = ensureCanEncrypt
  }

  public func decrypt(
    message: String,
    resourceId: Resource.ID,
    withSharedKeyId sharedKeyId: MetadataKeyDTO.ID
  ) async throws -> Data? {
    try await decrypt(message, .resource(resourceId), .sharedKey(sharedKeyId))
  }

  public enum EncryptionType: Hashable, Sendable {
    case sharedKey(MetadataKeyDTO.ID)
    case userKey
  }
}

extension MetadataKeysService: LoadableFeature {

  #if DEBUG
  public nonisolated static var placeholder: Self {
    .init(
      initialize: unimplemented0(),
      decrypt: unimplemented3(),
      encrypt: unimplemented2(),
      encryptForSharing: unimplemented1(),
      determineKeyType: unimplemented1(),
      sendSessionKeys: unimplemented0(),
      validatePinnedKey: unimplemented0(),
      trustKey: unimplemented1(),
      acknowledgeDeletedKey: unimplemented0(),
      cleanupDecryptionCache: unimplemented0(),
      hasAccessToSharedKey: unimplemented1(),
      ensureCanEncrypt: unimplemented2()
    )
  }
  #endif
}

extension MetadataKeysService {

  public struct ForeignReference: Hashable, Sendable {

    public var model: ForeignModel
    public var id: PassboltID

    public init(model: ForeignModel, id: PassboltID) {
      self.model = model
      self.id = id
    }

    public static func resource(_ resourceId: Resource.ID) -> Self {
      .init(model: .resource, id: resourceId.rawValue)
    }
  }

  public enum ForeignModel: String, Codable, Sendable {

    case resource = "Resource"
    case unknown

    public init(from decoder: Decoder) throws {
      let container = try decoder.singleValueContainer()
      let rawValue = try container.decode(String.self)
      self = Self(rawValue: rawValue) ?? .unknown
    }
  }

  public enum KeyValidationResult: Sendable, Equatable {

    case valid
    case invalid(FailureReason)

    public enum FailureReason: Sendable, Equatable {

      public typealias ModifiedBy = Tagged<String, Self>

      case changed(ModifiedBy, Fingerprint)
      case deleted
      case unknown
    }
  }

  /// Ensures that the appropriate encryption key is available for the given resource.
  /// - Parameters:
  /// - resource: The resource to check encryption availability for
  /// - forceSharing: A flag indicating whether to force sharing considerations
  /// - Throws: `MetadataEncryptionKeyUnavailableError` if the required encryption key is not available
  ///
  /// The function determines if encryption is possible based on:
  /// - Whether any folder in the resource's path is shared
  /// - Whether the resource itself is shared (non-owner or multiple permissions)
  @Sendable public nonisolated func ensureCanEncrypt(
    resource: Resource,
    forSharing forceSharing: Bool = false
  ) async throws {
    try await ensureCanEncrypt(resource, forceSharing)
  }
}
