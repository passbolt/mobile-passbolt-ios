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

public struct ResourceSpecification {

  public typealias Slug = Tagged<String, Self>

  public let slug: Slug
  public let metaFields: OrderedSet<ResourceFieldSpecification>
  public let secretFields: OrderedSet<ResourceFieldSpecification>

  public init(
    slug: Slug,
    metaFields: OrderedSet<ResourceFieldSpecification>,
    secretFields: OrderedSet<ResourceFieldSpecification>
  ) {
    self.slug = slug
    self.metaFields = metaFields
    self.secretFields = secretFields
  }

  public static func specification(for slug: Slug) -> Self {
    switch slug {
    case .password, .v5Password:
      return .password(isV5: slug == .v5Password)
    case .passwordWithDescription, .v5Default:
      return .passwordWithDescription(isV5: slug == .v5Default)
    case .totp, .v5StandaloneTOTP:
      return .totp(isV5: slug == .v5StandaloneTOTP)
    case .passwordWithTOTP, .v5DefaultWithTOTP:
      return .passwordWithTOTP(isV5: slug == .v5DefaultWithTOTP)
    case .v5CustomFields:
      return .v5CustomFields()
    case .v5StandaloneNote:
      return .v5StandaloneNote
    case .v5PinCode:
      return .v5PinCode
    case .v5Passkey:
      return .v5Passkey
    case _:
      return .placeholder
    }
  }
}

extension ResourceSpecification: Sendable {}
extension ResourceSpecification: Equatable {}

// MARK: - Hardcode of well known resource type specifications

extension ResourceSpecification.Slug {

  /// fallback used for undefined/unknown resource types
  public static let placeholder: Self = "placeholder"
  public static let password: Self = "password-string"
  public static let passwordWithDescription: Self = "password-and-description"
  public static let totp: Self = "totp"
  public static let passwordWithTOTP: Self = "password-description-totp"
  public static let v5Default: Self = "v5-default"
  public static let v5DefaultWithTOTP: Self = "v5-default-with-totp"
  public static let v5StandaloneTOTP: Self = "v5-totp-standalone"
  public static let v5Password: Self = "v5-password-string"
  public static let v5CustomFields: Self = "v5-custom-fields"
  public static let v5StandaloneNote: Self = "v5-note"
  public static let v5PinCode: Self = "v5-pin-code"
  public static let v5Passkey: Self = "v5-passkey"

  /// Checks if the resource type is v4 or v5
  public var isSupported: Bool {
    Self.v4Types.contains(self)
      || Self.v5Types.contains(self)
  }

  /// V4 resource types
  public static var v4Types: [Self] {
    [.password, .passwordWithDescription, .totp, .passwordWithTOTP]
  }

  /// V5 resource types
  public static var v5Types: Set<Self> {
    [
      .v5StandaloneTOTP, .v5DefaultWithTOTP, .v5Password, .v5Default, .v5CustomFields, .v5StandaloneNote, .v5PinCode,
      .v5Passkey,
    ]
  }

  public var isV5Type: Bool {
    Self.v5Types.contains(self)
  }

  /// All resource types that include TOTP functionality
  public static var allTOTPTypes: Set<Self> {
    [.totp, .v5StandaloneTOTP, .passwordWithTOTP, .v5DefaultWithTOTP]
  }

  /// Resource types that are TOTP-only without password
  public static var standaloneTOTPTypes: Set<Self> {
    [.totp, .v5StandaloneTOTP]
  }

  /// Checks if this is a standalone TOTP type without password
  public var isStandaloneTOTPType: Bool {
    Self.standaloneTOTPTypes.contains(self)
  }

  /// Checks if this is a simple password - without ability to add other secrets
  public var isSimplePasswordType: Bool {
    [.password, .v5Password].contains(self)
  }

  /// Checks if the resource type includes a username field in meta.
  public var hasUsername: Bool {
    [
      .v5CustomFields,
      .v5StandaloneNote,
      .v5PinCode,
    ]
    .contains(self) == false
  }
}

extension ResourceSpecification {

  public static let `default`: Self = passwordWithDescription(isV5: false)

  public static func password(isV5: Bool) -> Self {
    .init(
      slug: isV5 ? .v5Password : .password,
      metaFields: .defaultMetaFields,
      secretFields: [
        .init(
          path: \.secret,
          name: .secret,
          content: .string(
            minLength: .none,
            maxLength: ResourceFieldSpecification.maxPasswordLength
          ),
          required: true,
          encrypted: true
        )
      ]
    )
  }

  public static func passwordWithDescription(isV5: Bool) -> Self {
    .init(
      slug: isV5 ? .v5Default : .passwordWithDescription,
      metaFields: .defaultMetaFields,
      secretFields: [
        .init(
          path: \.secret.password,
          name: .password,
          content: .string(
            minLength: .none,
            maxLength: ResourceFieldSpecification.maxPasswordLength
          ),
          required: false,
          encrypted: true
        ),
        .secretNoteField(isV5: isV5),
      ]
    )
  }

  public static func totp(isV5: Bool) -> Self {
    .init(
      slug: isV5 ? .v5StandaloneTOTP : .totp,
      metaFields: .defaultMetaFields,
      secretFields: [
        .init(
          path: \.secret.totp,
          name: .totp,
          content: .totp,
          required: true,
          encrypted: true
        ),
        .secretCustomFields,
      ]
    )
  }

  public static func v5CustomFields() -> Self {
    .init(
      slug: .v5CustomFields,
      metaFields: [
        .metaName,
        .metaDescription,
        .metaURIs,
        .metaCustomFields,
        .metaAppearance,
      ],
      secretFields: [
        .secretCustomFields
      ]
    )
  }

  public static func passwordWithTOTP(isV5: Bool) -> Self {
    .init(
      slug: isV5 ? .v5DefaultWithTOTP : .passwordWithTOTP,
      metaFields: .defaultMetaFields,
      secretFields: [
        .init(
          path: \.secret.password,
          name: .password,
          content: .string(
            minLength: .none,
            maxLength: ResourceFieldSpecification.maxPasswordLength
          ),
          required: false,
          encrypted: true
        ),
        .init(
          path: \.secret.totp,
          name: .totp,
          content: .totp,
          required: true,
          encrypted: true
        ),
        .secretNoteField(isV5: isV5),
      ]
    )
  }

  public static var v5StandaloneNote: Self {
    .init(
      slug: .v5StandaloneNote,
      metaFields: [
        .metaName,
        .metaDescription,
        .metaURIs,
        .metaAppearance,
      ],
      secretFields: [
        .secretNoteField(isV5: true)
      ]
    )
  }

  public static var v5PinCode: Self {
    .init(
      slug: .v5PinCode,
      metaFields: [
        .metaName,
        .metaDescription,
        .metaAppearance,
      ],
      secretFields: [
        .init(
          path: \.secret.pin_code,
          name: "pin_code",
          content: .pincode(minLength: 4, maxLength: 12),
          required: true,
          encrypted: true
        ),
        .secretNoteField(isV5: true),
      ]
    )
  }

  /// Passkey (WebAuthn credential). Created only by a registration ceremony in the AutoFill extension.
  /// Passkey attributes are read-only, the private key is never displayed.
  public static var v5Passkey: Self {
    .init(
      slug: .v5Passkey,
      metaFields: [
        .metaPasskeyName,
        // the resource type requires the field, but an empty value is valid,
        // required fields are rejected when empty, the registration always writes it instead
        .metaPasskeyUsername,
        .metaMainURI,
        .metaURIs,
        .metaPasskeyDescription,
        .metaAppearance,
        .metaPasskey,
      ],
      secretFields: [
        .secretPasskeyResourceTypeSlug,
        .secretPasskeyUsername,
        .secretPasskey,
      ]
    )
  }

  /// fallback used for undefined/unknown resource types
  public static let placeholder: Self = .init(
    slug: .placeholder,
    metaFields: [
      .init(
        // name is required for all resources
        path: \.meta.name,
        name: .name,
        // it won't be edited, using no validation to avoid issues
        content: .string(),
        required: true,
        encrypted: false
      )
    ],
    secretFields: [
      .init(
        // using handling similar to legacy resource type
        // treat the whole secret as a string instead of decoding internals
        path: \.secret,
        name: .name,
        // it won't be edited, using no validation to avoid issues
        content: .string(),
        required: true,
        encrypted: true
      )
    ]
  )
}

extension ResourceFieldSpecification {
  fileprivate static var metaName: Self {
    .init(
      path: \.meta.name,
      name: .name,
      content: .string(
        minLength: .none,
        maxLength: Self.maxNameLength
      ),
      required: false,
      encrypted: false
    )
  }

  fileprivate static var metaUsername: Self {
    .init(
      path: \.meta.username,
      name: .username,
      content: .string(
        minLength: .none,
        maxLength: Self.maxUsernameLength
      ),
      required: false,
      encrypted: false
    )
  }

  fileprivate static var metaMainURI: Self {
    .init(
      path: \.meta.uris.0,
      name: .uri,
      content: .string(
        minLength: .none,
        maxLength: 1024,
        validators: .init()
      ),
      required: false,
      encrypted: false
    )
  }

  fileprivate static var metaURIs: Self {
    .init(
      path: \.meta.uris,
      name: .allURIs,
      content: .list(maxCount: Self.maxURIsCount),
      required: false,
      encrypted: false
    )
  }

  fileprivate static var metaDescription: Self {
    .init(
      path: \.meta.description,
      name: .description,
      content: .string(
        minLength: .none,
        maxLength: Self.maxDescriptionLength
      ),
      required: false,
      encrypted: false
    )
  }

  /// `metaName` of a passkey, its schema counts the length in code points.
  fileprivate static var metaPasskeyName: Self {
    .init(
      path: \.meta.name,
      name: .name,
      content: .string(
        minLength: .none,
        maxLength: Self.maxNameLength,
        validators: [.maxNameCodePoints]
      ),
      required: false,
      encrypted: false
    )
  }

  /// `metaUsername` of a passkey, its schema counts the length in code points.
  fileprivate static var metaPasskeyUsername: Self {
    .init(
      path: \.meta.username,
      name: .username,
      content: .string(
        minLength: .none,
        maxLength: Self.maxUsernameLength,
        validators: [.maxUsernameCodePoints]
      ),
      required: false,
      encrypted: false
    )
  }

  /// `metaDescription` of a passkey, its schema counts the length in code points.
  fileprivate static var metaPasskeyDescription: Self {
    .init(
      path: \.meta.description,
      name: .description,
      content: .string(
        minLength: .none,
        maxLength: Self.maxDescriptionLength,
        validators: [.maxDescriptionCodePoints]
      ),
      required: false,
      encrypted: false
    )
  }

  fileprivate static var metaAppearance: Self {
    .init(
      path: \.meta.icon,
      name: .appearance,
      content: .structure([]),
      required: false,
      encrypted: false
    )
  }

  fileprivate static var metaCustomFields: Self {
    .init(
      path: \.meta.custom_fields,
      name: .customFields,
      content: .list(maxCount: Self.maxCustomFieldsCount),
      required: false,
      encrypted: false
    )
  }

  fileprivate static var secretCustomFields: Self {
    .init(
      path: \.secret.custom_fields,
      name: .customFields,
      content: .list(maxCount: Self.maxCustomFieldsCount),
      required: false,
      encrypted: true
    )
  }

  /// Passkey attributes, readable without decrypting the secret.
  fileprivate static var metaPasskey: Self {
    .init(
      path: \.meta.passkey,
      name: .passkey,
      content: .structure([
        .metaPasskeyRelyingPartyID,
        .metaPasskeyCredentialID,
        .metaPasskeyUserHandle,
        .metaPasskeyPRFSupport,
      ]),
      required: true,
      encrypted: false
    )
  }

  /// Copy of `meta.username` binding the secret to the metadata, validated to be equal.
  fileprivate static var secretPasskeyUsername: Self {
    .init(
      path: \.secret.username,
      name: .username,
      content: .string(
        minLength: .none,
        maxLength: Self.maxUsernameLength,
        validators: [.maxUsernameCodePoints]
      ),
      // the resource type requires the field, but an empty value is valid,
      // required fields are rejected when empty, the binding with the metadata requires it instead
      required: false,
      encrypted: true
    )
  }

  /// Passkey key material, its identifiers are copies of the metadata ones.
  fileprivate static var secretPasskey: Self {
    .init(
      path: \.secret.passkey,
      name: .passkey,
      content: .structure([
        .secretPasskeyRelyingPartyID,
        .secretPasskeyCredentialID,
        .secretPasskeyAlgorithm,
        .secretPasskeyPrivateKey,
        .secretPasskeyUserDisplayName,
        .secretPasskeyHMACCredentials,
      ]),
      required: true,
      encrypted: true
    )
  }

  fileprivate static var metaPasskeyRelyingPartyID: Self {
    .init(
      path: \.meta.passkey.rp_id,
      name: .passkeyRelyingPartyID,
      content: .string(
        minLength: 1,
        maxLength: Self.maxPasskeyRelyingPartyIDLength,
        validators: [.host]
      ),
      required: true,
      encrypted: false
    )
  }

  /// Top level of the secret, so a client finds it without knowing the type of the secret.
  fileprivate static var secretPasskeyResourceTypeSlug: Self {
    .init(
      path: \.secret.resource_type_slug,
      name: .resourceTypeSlug,
      content: .stringEnum(values: [ResourceSpecification.Slug.v5Passkey.rawValue]),
      required: true,
      encrypted: true
    )
  }

  /// Copy of `meta.passkey.rp_id` binding the secret to the metadata, validated to be equal.
  fileprivate static var secretPasskeyRelyingPartyID: Self {
    .init(
      path: \.secret.passkey.rp_id,
      name: .passkeyRelyingPartyID,
      content: .string(
        minLength: 1,
        maxLength: Self.maxPasskeyRelyingPartyIDLength,
        validators: [.host]
      ),
      required: true,
      encrypted: true
    )
  }

  /// Copy of `meta.passkey.credential_id` binding the secret to the metadata, validated to be equal.
  fileprivate static var secretPasskeyCredentialID: Self {
    .init(
      path: \.secret.passkey.credential_id,
      name: .passkeyCredentialID,
      content: .string(
        minLength: Self.minPasskeyCredentialIDLength,
        maxLength: Self.maxPasskeyCredentialIDLength,
        validators: [.base64URL]
      ),
      required: true,
      encrypted: true
    )
  }

  fileprivate static var secretPasskeyAlgorithm: Self {
    .init(
      path: \.secret.passkey.algorithm,
      name: .passkeyAlgorithm,
      content: .int(
        min: PasskeyCredential.Algorithm.es256.rawValue,
        max: PasskeyCredential.Algorithm.es256.rawValue
      ),
      required: true,
      encrypted: true
    )
  }

  fileprivate static var secretPasskeyPrivateKey: Self {
    .init(
      path: \.secret.passkey.private_key,
      name: .passkeyPrivateKey,
      content: .string(
        minLength: Self.minPasskeyPrivateKeyLength,
        maxLength: Self.maxPasskeyPrivateKeyLength,
        validators: [.base64URL]
      ),
      required: true,
      encrypted: true
    )
  }

  /// Written by other clients, kept as received.
  fileprivate static var secretPasskeyUserDisplayName: Self {
    .init(
      path: \.secret.passkey.user_display_name,
      name: .passkeyUserDisplayName,
      content: .string(
        minLength: .none,
        maxLength: Self.maxUsernameLength
      ),
      required: false,
      encrypted: true
    )
  }

  /// PRF extension secrets, 32 bytes each as base64url without padding.
  /// One is used for requests with user verification, the other for requests without it.
  fileprivate static var secretPasskeyHMACCredentials: Self {
    .init(
      path: \.secret.passkey.hmac_credentials,
      name: .passkeyHMACCredentials,
      content: .structure([
        .init(
          path: \.secret.passkey.hmac_credentials.algorithm,
          name: .passkeyHMACAlgorithm,
          content: .stringEnum(values: PasskeyCredential.HMACAlgorithm.allCases.map(\.rawValue)),
          required: true,
          encrypted: true
        ),
        .init(
          path: \.secret.passkey.hmac_credentials.cred_with_uv,
          name: .passkeyHMACCredentialWithUserVerification,
          content: .string(
            minLength: Self.passkeyHMACCredentialLength,
            maxLength: Self.passkeyHMACCredentialLength,
            validators: [.base64URL]
          ),
          required: true,
          encrypted: true
        ),
        .init(
          path: \.secret.passkey.hmac_credentials.cred_without_uv,
          name: .passkeyHMACCredentialWithoutUserVerification,
          content: .string(
            minLength: Self.passkeyHMACCredentialLength,
            maxLength: Self.passkeyHMACCredentialLength,
            validators: [.base64URL]
          ),
          required: true,
          encrypted: true
        ),
      ]),
      required: false,
      encrypted: true
    )
  }

  fileprivate static var metaPasskeyCredentialID: Self {
    .init(
      path: \.meta.passkey.credential_id,
      name: .passkeyCredentialID,
      content: .string(
        minLength: Self.minPasskeyCredentialIDLength,
        maxLength: Self.maxPasskeyCredentialIDLength,
        validators: [.base64URL]
      ),
      required: true,
      encrypted: false
    )
  }

  fileprivate static var metaPasskeyUserHandle: Self {
    .init(
      path: \.meta.passkey.user_handle,
      name: .passkeyUserHandle,
      content: .string(
        minLength: Self.minPasskeyUserHandleLength,
        maxLength: Self.maxPasskeyUserHandleLength,
        validators: [.base64URL]
      ),
      required: true,
      encrypted: false
    )
  }

  /// Whether the secret holds PRF secrets, readable without decrypting the secret.
  fileprivate static var metaPasskeyPRFSupport: Self {
    .init(
      path: \.meta.passkey.prf_support,
      name: .passkeyPRFSupport,
      content: .bool,
      required: true,
      encrypted: false
    )
  }

  fileprivate static func secretNoteField(isV5: Bool) -> Self {
    .init(
      path: \.secret.description,
      name: .note,
      specificationName: .description,
      content: .string(
        minLength: .none,
        maxLength: isV5 ? Self.maxNoteLength : Self.maxV4NoteLength
      ),
      required: false,
      encrypted: true
    )
  }
}

extension OrderedSet where Element == ResourceFieldSpecification {

  fileprivate static var defaultMetaFields: Self {
    [
      .metaName,
      .metaMainURI,
      .metaURIs,
      .metaDescription,
      .metaAppearance,
      .metaCustomFields,
      .metaUsername,
    ]
  }
}

extension ResourceFieldSpecification {

  internal static let maxNameLength: Int = 255
  internal static let maxDescriptionLength: Int = 10_000
  internal static let maxNoteLength: Int = 50_000
  internal static let maxV4NoteLength: Int = 10_000
  internal static let maxUsernameLength: Int = 255
  internal static let maxPasswordLength: Int = 4096
  internal static let maxCustomFieldKeyLength: Int = 255
  internal static let maxCustomFieldValueLength: Int = 10_000
  internal static let maxCustomFieldsCount: Int = 128
  internal static let maxURIsCount: Int = 32
  // Limits of the `v5-passkey` resource type definition. Binary values are base64url without padding:
  // credential ID 16 to 1023 bytes (22 to 1364 characters), user handle 1 to 64 bytes (2 to 86 characters).
  internal static let maxPasskeyRelyingPartyIDLength: Int = 253
  internal static let minPasskeyCredentialIDLength: Int = 22
  internal static let maxPasskeyCredentialIDLength: Int = 1364
  internal static let minPasskeyUserHandleLength: Int = 2
  internal static let maxPasskeyUserHandleLength: Int = 86
  internal static let minPasskeyPrivateKeyLength: Int = 90
  internal static let maxPasskeyPrivateKeyLength: Int = 256
  // PRF credentials are exactly 32 bytes (43 characters)
  internal static let passkeyHMACCredentialLength: Int = 43
}
