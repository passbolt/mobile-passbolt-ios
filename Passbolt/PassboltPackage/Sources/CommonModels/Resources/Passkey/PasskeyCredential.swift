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

  /// Host name as stored: lower case ASCII labels of 1 to 63 characters, `_` allowed except in the last label,
  /// which starts with a letter, so IP addresses, ports and trailing dots are refused.
  public static func isValidRelyingPartyID(
    _ value: String
  ) -> Bool {
    guard Self.relyingPartyIDLengthRange.contains(value.utf8.count)
    else { return false }
    let labels: Array<Substring.UTF8View> =
      value
      .split(separator: ".", omittingEmptySubsequences: false)
      .map { (label: Substring) -> Substring.UTF8View in label.utf8 }
    guard
      let lastLabel: Substring.UTF8View = labels.last,
      lastLabel.first?.isLowercaseASCIILetter == true,
      lastLabel.isHostLabel(allowsUnderscore: false)
    else { return false }
    return labels.dropLast()
      .allSatisfy { (label: Substring.UTF8View) -> Bool in
        label.isHostLabel(allowsUnderscore: true)
      }
  }

  /// User name cut to the stored limit without splitting a character.
  /// Counted in Unicode scalars, so it fits both character and code point limits.
  public static func storedUserName(
    _ userName: String
  ) -> String {
    guard userName.unicodeScalars.count > Self.maxUserNameLength
    else { return userName }
    var scalarCount: Int = 0
    var stored: String = ""
    for character: Character in userName {
      scalarCount += character.unicodeScalars.count
      guard scalarCount <= Self.maxUserNameLength
      else { break }
      stored.append(character)
    }
    return stored
  }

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

extension Substring.UTF8View {

  /// Host name label of 1 to 63 characters, not starting or ending with a hyphen.
  fileprivate func isHostLabel(
    allowsUnderscore: Bool
  ) -> Bool {
    guard
      (1 ... 63).contains(self.count),
      let first: UInt8 = self.first,
      let last: UInt8 = self.last
    else { return false }
    return first.isHostLabelEdge(allowsUnderscore: allowsUnderscore)
      && last.isHostLabelEdge(allowsUnderscore: allowsUnderscore)
      && self.allSatisfy { (byte: UInt8) -> Bool in
        byte.isHostLabelEdge(allowsUnderscore: allowsUnderscore) || byte == UInt8(ascii: "-")
      }
  }
}

extension UInt8 {

  fileprivate var isLowercaseASCIILetter: Bool {
    (UInt8(ascii: "a") ... UInt8(ascii: "z")).contains(self)
  }

  fileprivate var isASCIIDigit: Bool {
    (UInt8(ascii: "0") ... UInt8(ascii: "9")).contains(self)
  }

  fileprivate func isHostLabelEdge(
    allowsUnderscore: Bool
  ) -> Bool {
    self.isLowercaseASCIILetter || self.isASCIIDigit || (allowsUnderscore && self == UInt8(ascii: "_"))
  }
}
