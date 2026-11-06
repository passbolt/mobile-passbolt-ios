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

@testable import PassboltAccounts

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverUseImplicitlyUnwrappedOptionals
final class PassphraseWipeOnBackgroundSettingTests: FeaturesTestCase {

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    // account scope only - the setting has to be readable without the session configuration
    set(
      AccountScope.self,
      context: .mock_ada
    )
    register(
      { $0.usePassboltAccountPreferences() },
      for: PassphraseWipeOnBackgroundSetting.self
    )
  }

  /// Patches the keychain to hold the given value, `.none` means nothing is stored.
  private func patchKeychain(
    value: Bool?,
    recordingQueriesInto queries: CriticalState<Array<OSKeychainQuery>> = .init(Array<OSKeychainQuery>())
  ) {
    patch(
      \OSKeychain.load,
      with: { (query: OSKeychainQuery) -> Result<Array<Data>, Error> in
        queries.access { (recorded: inout Array<OSKeychainQuery>) -> Void in
          recorded.append(query)
        }
        switch value {
        case .some(let value):
          // the keychain keeps values wrapped in a single "v" field
          return .success([Data("{\"v\":\(value)}".utf8)])

        case .none:
          return .success(Array<Data>())
        }
      }
    )
  }

  /// Patches the legacy user defaults storage to hold the given value, `.none` means nothing is stored.
  private func patchLegacyValue(
    _ value: Bool?,
    recordingKeysInto keys: CriticalState<Array<OSStoredPropertyKey>> = .init(Array<OSStoredPropertyKey>())
  ) {
    patch(
      \OSStoredProperties.fetch,
      with: { (key: OSStoredPropertyKey) -> Any? in
        keys.access { (recorded: inout Array<OSStoredPropertyKey>) -> Void in
          recorded.append(key)
        }
        return value
      }
    )
  }

  func test_read_returnsKeychainValue_usingAccountTaggedQuery() async throws {
    let queries: CriticalState<Array<OSKeychainQuery>> = .init(Array<OSKeychainQuery>())
    patchKeychain(
      value: true,
      recordingQueriesInto: queries
    )
    patchLegacyValue(false)

    await withInstance { (feature: PassphraseWipeOnBackgroundSetting) in
      XCTAssertEqual(try? feature.read(), true)
      let query: OSKeychainQuery? = queries.get(\.self).first
      XCTAssertEqual(query?.key, PassphraseWipeOnBackgroundKeychainPropertyDescription.key)
      XCTAssertEqual(query?.tag?.rawValue, Account.mock_ada.localID.rawValue)
      XCTAssertEqual(query?.requiresBiometrics, false)
    }
  }

  func test_read_prefersKeychainValue_overLegacyValue() async throws {
    patchKeychain(value: false)
    patchLegacyValue(true)

    await withInstance { (feature: PassphraseWipeOnBackgroundSetting) in
      XCTAssertEqual(
        try? feature.read(),
        false,
        "Already migrated keychain value has to win over a leftover legacy one"
      )
    }
  }

  func test_read_returnsLegacyValue_whenNotMigratedYet() async throws {
    let keys: CriticalState<Array<OSStoredPropertyKey>> = .init(Array<OSStoredPropertyKey>())
    patchKeychain(value: .none)
    patchLegacyValue(
      true,
      recordingKeysInto: keys
    )

    await withInstance { (feature: PassphraseWipeOnBackgroundSetting) in
      XCTAssertEqual(
        try? feature.read(),
        true,
        "A setting enabled before the keychain migration must not be read as disabled"
      )
      let expectedKeys: Array<OSStoredPropertyKey> = [
        "PassphraseWipeOnBackground-\(Account.mock_ada.localID.rawValue)"
      ]
      XCTAssertEqual(keys.get(\.self), expectedKeys)
    }
  }

  func test_read_returnsDisabled_whenNothingIsStored() async throws {
    patchKeychain(value: .none)
    patchLegacyValue(.none)

    await withInstance { (feature: PassphraseWipeOnBackgroundSetting) in
      XCTAssertEqual(try? feature.read(), false)
    }
  }

  func test_read_throws_whenKeychainIsUnreachable() async throws {
    patch(
      \OSKeychain.load,
      with: always(.failure(MockIssue.error()))
    )
    patchLegacyValue(false)

    await withInstance { (feature: PassphraseWipeOnBackgroundSetting) in
      XCTAssertThrowsError(
        try feature.read(),
        "An unreachable keychain must not be reported as a disabled setting"
      )
    }
  }
}
