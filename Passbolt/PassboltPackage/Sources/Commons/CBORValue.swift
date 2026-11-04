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

import struct Foundation.Data

/// Minimal CBOR (RFC 8949) encoder covering what WebAuthn registration needs:
/// integers, byte strings, text strings and maps. Map entries are encoded in the given order,
/// callers provide them in CTAP2 canonical order.
public enum CBORValue: Sendable {

  case integer(Int)
  case bytes(Data)
  case text(String)
  case map(Array<(key: CBORValue, value: CBORValue)>)
}

extension CBORValue {

  /// CBOR encoding of the value, always in the shortest form.
  public var encoded: Data {
    var data: Data = .init()
    self.encode(into: &data)
    return data
  }

  private func encode(
    into data: inout Data
  ) {
    switch self {
    case .integer(let value) where value >= 0:
      Self.appendHeader(majorType: 0, argument: UInt64(value), to: &data)

    case .integer(let value):
      // negative integers encode -1 - value
      Self.appendHeader(majorType: 1, argument: UInt64(-1 - value), to: &data)

    case .bytes(let value):
      Self.appendHeader(majorType: 2, argument: UInt64(value.count), to: &data)
      data.append(value)

    case .text(let value):
      let utf8: Data = .init(value.utf8)
      Self.appendHeader(majorType: 3, argument: UInt64(utf8.count), to: &data)
      data.append(utf8)

    case .map(let entries):
      Self.appendHeader(majorType: 5, argument: UInt64(entries.count), to: &data)
      for entry: (key: CBORValue, value: CBORValue) in entries {
        entry.key.encode(into: &data)
        entry.value.encode(into: &data)
      }
    }
  }

  private static func appendHeader(
    majorType: UInt8,
    argument: UInt64,
    to data: inout Data
  ) {
    // initial byte: major type in the top 3 bits, additional information in the low 5 bits (RFC 8949 §3)
    let major: UInt8 = majorType << 5
    // the shortest form is always used, CTAP2 canonical encoding requires it
    switch argument {
    case 0 ..< 24:
      // values 0-23 fit directly into the additional information
      data.append(major | UInt8(argument))

    case 24 ... 0xFF:
      // up to 255 (UInt8.max): additional information 24, argument in the following 1 byte
      data.append(major | 24)
      data.append(UInt8(argument))

    case 0x100 ... 0xFFFF:
      // 256 to 65 535 (UInt16.max): additional information 25, argument in the following 2 bytes
      data.append(major | 25)
      data.append(contentsOf: bigEndianBytes(argument, count: 2))

    case 0x1_0000 ... 0xFFFF_FFFF:
      // 65 536 to 4 294 967 295 (UInt32.max): additional information 26, argument in the following 4 bytes
      data.append(major | 26)
      data.append(contentsOf: bigEndianBytes(argument, count: 4))

    case _:
      // above UInt32.max: additional information 27, argument in the following 8 bytes
      data.append(major | 27)
      data.append(contentsOf: bigEndianBytes(argument, count: 8))
    }
  }

  private static func bigEndianBytes(
    _ value: UInt64,
    count: Int
  ) -> Array<UInt8> {
    (0 ..< count)
      .reversed()
      .map { (index: Int) -> UInt8 in
        UInt8(truncatingIfNeeded: value >> (UInt64(index) * 8))
      }
  }
}
