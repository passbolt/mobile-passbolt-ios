//
// Passbolt - Open source password manager for teams
// Copyright (c) 2026 Passbolt SA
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

import XCTest

@testable import Localization

final class LocalizedStringTests: XCTestCase {

  func test_localize_returnsCurrentLanguageValue_whenKeyIsTranslated() throws {
    let fallbackBundle: Bundle = try fixtureBundle("en")
    let result: String = LocalizedString.localize(
      key: "test.translated",
      tableName: .none,
      bundle: try fixtureBundle("pl"),
      fallbackBundle: fallbackBundle
    )

    XCTAssertEqual(result, "Przetłumaczone")
  }

  func test_localize_returnsFallbackValue_whenKeyIsMissingInCurrentLanguage() throws {
    let fallbackBundle: Bundle = try fixtureBundle("en")
    let result: String = LocalizedString.localize(
      key: "test.english.only",
      tableName: .none,
      bundle: try fixtureBundle("pl"),
      fallbackBundle: fallbackBundle
    )

    XCTAssertEqual(result, "English only")
  }

  func test_localize_returnsFallbackValue_whenCurrentLanguageValueIsTheKey() throws {
    let fallbackBundle: Bundle = try fixtureBundle("en")
    let result: String = LocalizedString.localize(
      key: "test.key.as.value",
      tableName: .none,
      bundle: try fixtureBundle("pl"),
      fallbackBundle: fallbackBundle
    )

    XCTAssertEqual(result, "Key as value")
  }

  func test_localize_returnsKey_whenKeyIsMissingEverywhere() throws {
    let fallbackBundle: Bundle = try fixtureBundle("en")
    let result: String = LocalizedString.localize(
      key: "test.missing",
      tableName: .none,
      bundle: try fixtureBundle("pl"),
      fallbackBundle: fallbackBundle
    )

    XCTAssertEqual(result, "test.missing")
  }

  func test_localize_returnsKey_whenKeyIsMissingAndThereIsNoFallbackBundle() throws {
    let result: String = LocalizedString.localize(
      key: "test.english.only",
      tableName: .none,
      bundle: try fixtureBundle("pl"),
      fallbackBundle: .none
    )

    XCTAssertEqual(result, "test.english.only")
  }

  func test_localize_doesNotFallBack_forBundleOtherThanLocalization() throws {
    let result: String = LocalizedString.localize(
      key: "test.english.only",
      tableName: .none,
      bundle: try fixtureBundle("pl")
    )

    XCTAssertEqual(result, "test.english.only")
  }

  func test_localizationFallback_isAvailable_inLocalizationBundle() {
    XCTAssertNotNil(Bundle.localizationFallback)
  }
}

private func fixtureBundle(
  _ language: String
) throws -> Bundle {
  let path: String = try XCTUnwrap(
    Bundle.module.path(forResource: language, ofType: "lproj", inDirectory: "Fixtures")
  )
  return try XCTUnwrap(Bundle(path: path))
}
