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
final class CBORValueTests: XCTestCase {

  // MARK: - CBOR

  func test_cbor_encodesIntegers_withShortestForm() {
    XCTAssertEqual(CBORValue.integer(0).encoded, Data([0x00]))
    XCTAssertEqual(CBORValue.integer(23).encoded, Data([0x17]))
    XCTAssertEqual(CBORValue.integer(24).encoded, Data([0x18, 0x18]))
    XCTAssertEqual(CBORValue.integer(500).encoded, Data([0x19, 0x01, 0xF4]))
    XCTAssertEqual(CBORValue.integer(70_000).encoded, Data([0x1A, 0x00, 0x01, 0x11, 0x70]))
    XCTAssertEqual(CBORValue.integer(-1).encoded, Data([0x20]))
    XCTAssertEqual(CBORValue.integer(-7).encoded, Data([0x26]))
    XCTAssertEqual(CBORValue.integer(-25).encoded, Data([0x38, 0x18]))
  }

  func test_cbor_encodesIntegers_atHeaderSizeBoundaries() {
    XCTAssertEqual(CBORValue.integer(255).encoded, Data([0x18, 0xFF]))
    XCTAssertEqual(CBORValue.integer(256).encoded, Data([0x19, 0x01, 0x00]))
    XCTAssertEqual(CBORValue.integer(65_535).encoded, Data([0x19, 0xFF, 0xFF]))
    XCTAssertEqual(CBORValue.integer(65_536).encoded, Data([0x1A, 0x00, 0x01, 0x00, 0x00]))
    XCTAssertEqual(
      CBORValue.integer(Int.max).encoded,
      Data([0x1B, 0x7F, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF])
    )
    // -1 - Int.min == Int.max, no overflow
    XCTAssertEqual(
      CBORValue.integer(Int.min).encoded,
      Data([0x3B, 0x7F, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF])
    )
  }

  func test_cbor_encodesTextLength_inUTF8Bytes() {
    XCTAssertEqual(CBORValue.text("ą").encoded, Data([0x62, 0xC4, 0x85]))
  }

  func test_cbor_encodesStringsAndMaps_inGivenOrder() {
    XCTAssertEqual(CBORValue.text("fmt").encoded, Data([0x63, 0x66, 0x6D, 0x74]))
    XCTAssertEqual(CBORValue.bytes(Data([0x01, 0x02])).encoded, Data([0x42, 0x01, 0x02]))
    XCTAssertEqual(CBORValue.map([]).encoded, Data([0xA0]))
    XCTAssertEqual(
      CBORValue.map([
        (key: .integer(1), value: .integer(2)),
        (key: .integer(-1), value: .integer(1)),
      ])
      .encoded,
      Data([0xA2, 0x01, 0x02, 0x20, 0x01])
    )
  }
}
