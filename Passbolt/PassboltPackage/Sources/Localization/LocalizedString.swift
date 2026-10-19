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

import class Foundation.Bundle
import func Foundation.NSLocalizedString

/// Note: Two instances of ``LocalizedString`` are treated as equal
/// when their key, table and bundle are equal. Arguments are not taken
/// into account when checking instance eqality.
public struct LocalizedString {

  public static func localized(
    key: Key,
    tableName: String? = .none,
    arguments: Array<CVarArg> = .init()
  ) -> Self {
    Self(
      key: key,
      tableName: tableName,
      bundle: .localization,  // we are forcing all strings to be located in this bundle
      arguments: arguments
    )
  }

  public let key: Key
  public let tableName: String?
  public let bundle: Bundle
  public var arguments: Array<CVarArg>

  internal init(
    key: Key,
    tableName: String?,
    bundle: Bundle,
    arguments: Array<CVarArg>
  ) {
    self.key = key
    self.tableName = tableName
    self.bundle = bundle
    self.arguments = arguments
  }

  public func resolve(
    with arguments: Array<CVarArg> = .init(),
    localization: (_ key: Key, _ tableName: String?, _ bundle: Bundle) -> String =
      LocalizedString.localize(key:tableName:bundle:)
  ) -> String {
    let string: String = localization(self.key, self.tableName, self.bundle)

    let joinedArguments: Array<CVarArg> = self.arguments + arguments

    if joinedArguments.isEmpty {
      return string
    }
    else {
      return String(
        format: string,
        arguments: joinedArguments
      )
    }
  }

  /// Looks up the key in the current language and falls back to English when the key is missing there.
  /// The system does not fall back per key - it returns the key itself when a translation is missing.
  /// A value equal to the key is treated as missing too - an untranslated string with format specifiers
  /// resolves to its key in other languages instead of being reported as missing.
  public static func localize(
    key: Key,
    tableName: String?,
    bundle: Bundle
  ) -> String {
    localize(
      key: key,
      tableName: tableName,
      bundle: bundle,
      fallbackBundle: bundle == .localization ? .localizationFallback : .none
    )
  }

  internal static func localize(
    key: Key,
    tableName: String?,
    bundle: Bundle,
    fallbackBundle: @autoclosure () -> Bundle?
  ) -> String {
    let missingMarker: String = "\u{0}missing.localization"
    let localized: String = NSLocalizedString(
      key.rawValue,
      tableName: tableName,
      bundle: bundle,
      value: missingMarker,
      comment: ""
    )

    guard localized == missingMarker || localized == key.rawValue
    else { return localized }

    guard let fallbackBundle: Bundle = fallbackBundle()
    else { return key.rawValue }

    return NSLocalizedString(
      key.rawValue,
      tableName: tableName,
      bundle: fallbackBundle,
      value: key.rawValue,
      comment: ""
    )
  }
}

extension LocalizedString: @unchecked Sendable {}

extension LocalizedString: Hashable {

  public static func == (
    _ lhs: LocalizedString,
    _ rhs: LocalizedString
  ) -> Bool {
    lhs.key.rawValue == rhs.key.rawValue
      && lhs.bundle == rhs.bundle
      && lhs.tableName == rhs.tableName
      // can't really check arguments,
      // localized strings pointing to the same string are treated
      // as equal ignoting arguments
      && lhs.arguments.count == rhs.arguments.count
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(key.rawValue)
    hasher.combine(bundle)
    hasher.combine(tableName)
    // can't really combine arguments, skipping
    hasher.combine(arguments.count)
  }
}

extension LocalizedString: ExpressibleByStringLiteral {

  public init(
    stringLiteral: StaticString
  ) {
    self.init(
      key: .init(
        stringLiteral: stringLiteral
      ),
      tableName: .none,
      bundle: .localization,
      arguments: .init()
    )
  }
}

extension LocalizedString {

  public struct Key: Sendable {

    public var rawValue: String
  }
}

extension LocalizedString.Key: ExpressibleByStringLiteral {

  public init(stringLiteral value: StaticString) {
    self.rawValue = "\(value)"
  }
}
