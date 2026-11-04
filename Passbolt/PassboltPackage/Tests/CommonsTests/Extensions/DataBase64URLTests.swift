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

import XCTest

@testable import Commons

// swift-format-ignore: AlwaysUseLowerCamelCase
final class DataBase64URLTests: XCTestCase {

  func test_base64URLEncodedString_usesURLAlphabet_withoutPadding() {
    XCTAssertEqual(Data([0xFB, 0xFF]).base64URLEncodedString(), "-_8")
    XCTAssertEqual(Data("a".utf8).base64URLEncodedString(), "YQ")
  }

  func test_initBase64URLEncoded_decodesPaddedAndUnpadded() {
    XCTAssertEqual(Data(base64URLEncoded: "-_8"), Data([0xFB, 0xFF]))
    XCTAssertEqual(Data(base64URLEncoded: "-_8="), Data([0xFB, 0xFF]))
    XCTAssertEqual(Data(base64URLEncoded: "YQ"), Data("a".utf8))
  }

  func test_initBase64URLEncoded_fails_withInvalidInput() {
    XCTAssertNil(Data(base64URLEncoded: "!!!"))
  }

  func test_base64URL_roundTrips() {
    let data: Data = .init((0 ... 255).map { (value: Int) -> UInt8 in UInt8(value) })
    XCTAssertEqual(Data(base64URLEncoded: data.base64URLEncodedString()), data)
  }

  func test_stringBase64DecodeFromURLEncoded_decodesUnpaddedWithSingleMissingPadding() {
    XCTAssertEqual("-_8".base64DecodeFromURLEncoded(), Data([0xFB, 0xFF]))
  }
}
