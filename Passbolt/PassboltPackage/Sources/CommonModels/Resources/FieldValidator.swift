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

import struct Foundation.CharacterSet

public struct FieldValidator<Value>: Sendable, Hashable {

  private let id: UUID = .init()
  private let rule: @Sendable (Value) throws -> Void

  public init(
    rule: @escaping @Sendable (Value) throws -> Void
  ) {
    self.rule = rule
  }

  func callAsFunction(_ value: Value) throws {
    try self.rule(value)
  }

  public static func == (lhs: FieldValidator<Value>, rhs: FieldValidator<Value>) -> Bool {
    lhs.id == rhs.id
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(self.id)
  }

  struct ValidationError: Error {

    let message: StaticString

    static func error(_ message: StaticString) -> ValidationError {
      .init(message: message)
    }
  }
}

extension FieldValidator where Value == String {

  public static var base32: FieldValidator<String> {
    .init(
      rule: { value in
        if value.uppercased().rangeOfCharacter(from: CharacterSet.base32.inverted) != nil {
          throw ValidationError.error(
            "Value is not valid base32 encoded string"
          )
        }
      }
    )
  }

  /// Base64url (RFC 4648 §5) without padding.
  /// Stored, not computed: validators compare by identity, a new instance would break specification equality.
  public static let base64URL: FieldValidator<String> = .init(
    rule: { (value: String) throws -> Void in
      // a single trailing character carries less than one byte, no valid encoding ends like that
      if value.rangeOfCharacter(from: CharacterSet.base64URL.inverted) != nil || value.count % 4 == 1 {
        throw ValidationError.error(
          "Value is not valid base64url encoded string without padding"
        )
      }
    }
  )

  /// Host name of a relying party, see `PasskeyCredential.isValidRelyingPartyID`.
  /// Stored, not computed: validators compare by identity, a new instance would break specification equality.
  public static let host: FieldValidator<String> = .init(
    rule: { (value: String) throws -> Void in
      if !PasskeyCredential.isValidRelyingPartyID(value) {
        throw ValidationError.error(
          "Value is not valid host name"
        )
      }
    }
  )

  static let maxNameCodePoints: FieldValidator<String> = .maxCodePoints(
    ResourceFieldSpecification.maxNameLength
  )

  static let maxUsernameCodePoints: FieldValidator<String> = .maxCodePoints(
    ResourceFieldSpecification.maxUsernameLength
  )

  static let maxDescriptionCodePoints: FieldValidator<String> = .maxCodePoints(
    ResourceFieldSpecification.maxDescriptionLength
  )

  private static func maxCodePoints(
    _ limit: Int
  ) -> FieldValidator<String> {
    .init(
      rule: { (value: String) throws -> Void in
        if value.unicodeScalars.count > limit {
          throw ValidationError.error(
            "Value is too long"
          )
        }
      }
    )
  }
}

extension CharacterSet {

  /// Base32 alphabet (RFC 4648 §6), uppercase, with padding.
  fileprivate static let base32: CharacterSet = .init(
    charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567="
  )

  /// Base64url alphabet (RFC 4648 §5), without padding.
  fileprivate static let base64URL: CharacterSet = .init(
    charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
  )
}
