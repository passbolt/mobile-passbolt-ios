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

@testable import CommonModels

final class CredentialRecordIdentifierTests: XCTestCase {

  func test_rawValue_joinsAccountAndLowercasedResourceID() throws {
    let resourceID: PassboltID = try XCTUnwrap(PassboltID(uuidString: "6B1C5E2A-3D4F-4A5B-8C6D-7E8F9A0B1C2D"))
    let identifier: CredentialRecordIdentifier = .init(
      accountID: .init(rawValue: "account"),
      resourceID: .init(rawValue: resourceID)
    )

    XCTAssertEqual(identifier.rawValue, "account:6b1c5e2a-3d4f-4a5b-8c6d-7e8f9a0b1c2d")
  }

  func test_init_parsesOwnRawValue() {
    let identifier: CredentialRecordIdentifier = .init(
      accountID: .init(rawValue: "account"),
      resourceID: .mock_1
    )

    XCTAssertEqual(CredentialRecordIdentifier(rawValue: identifier.rawValue), identifier)
  }

  func test_init_fails_forBareResourceID() {
    // format written before the account part was added
    XCTAssertNil(CredentialRecordIdentifier(rawValue: "6b1c5e2a-3d4f-4a5b-8c6d-7e8f9a0b1c2d"))
  }

  func test_init_fails_forEmptyAccount() {
    XCTAssertNil(CredentialRecordIdentifier(rawValue: ":6b1c5e2a-3d4f-4a5b-8c6d-7e8f9a0b1c2d"))
  }

  func test_init_fails_forInvalidResourceID() {
    XCTAssertNil(CredentialRecordIdentifier(rawValue: "account:resource"))
  }
}
