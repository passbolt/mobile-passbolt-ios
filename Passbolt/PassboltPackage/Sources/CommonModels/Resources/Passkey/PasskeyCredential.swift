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

/// Public part of a passkey stored in `v5-passkey` resource metadata.
/// Binary values are stored as base64url without padding.
public struct PasskeyCredential: Sendable, Equatable {

  /// Relying party ID (domain) the credential is scoped to.
  public let relyingPartyID: String
  /// Credential ID assigned at registration.
  public let credentialID: Data
  /// Relying party user handle.
  public let userHandle: Data
  /// Username shown to the user, empty when unknown.
  public let userName: String

  /// Creates passkey credential attributes.
  public init(
    relyingPartyID: String,
    credentialID: Data,
    userHandle: Data,
    userName: String
  ) {
    self.relyingPartyID = relyingPartyID
    self.credentialID = credentialID
    self.userHandle = userHandle
    self.userName = userName
  }
}

extension PasskeyCredential {

  // Limits of the `v5-passkey` resource type definition, binary values in bytes before encoding.
  /// Credential IDs of any authenticator, WebAuthn allows up to 1023 bytes.
  public static let credentialIDLengthRange: ClosedRange<Int> = 1 ... 1023
  public static let userHandleLengthRange: ClosedRange<Int> = 1 ... 64
  public static let relyingPartyIDLengthRange: ClosedRange<Int> = 1 ... 253
  public static let maxUserNameLength: Int = 255

  /// Supported key algorithms, raw values are COSE identifiers.
  public enum Algorithm: Int, Sendable, CaseIterable {

    /// ECDSA P-256 with SHA-256.
    case es256 = -7
  }

  /// Supported PRF credentials algorithms.
  public enum HMACAlgorithm: String, Sendable, CaseIterable {

    /// HMAC with SHA-256.
    case hmacSHA256 = "hmac-sha256"
  }
}
