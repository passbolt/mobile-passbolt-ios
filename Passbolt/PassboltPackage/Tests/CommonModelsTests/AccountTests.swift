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

final class AccountTests: XCTestCase {

  func test_isServer_matchesHost_ignoringCaseAndPath() {
    let account: Account = .mock(domain: "https://Passbolt.example.com/org/path")

    XCTAssertTrue(account.isServer(relyingPartyID: "passbolt.example.com"))
    XCTAssertTrue(account.isServer(relyingPartyID: "PASSBOLT.EXAMPLE.COM"))
  }

  func test_isServer_doesNotMatch_otherHosts() {
    let account: Account = .mock(domain: "https://passbolt.example.com")

    XCTAssertFalse(account.isServer(relyingPartyID: "example.com"))
    XCTAssertFalse(account.isServer(relyingPartyID: "other.passbolt.example.com"))
  }

  func test_isServer_doesNotMatch_whenDomainHasNoHost() {
    let account: Account = .mock(domain: "passbolt.example.com")

    XCTAssertFalse(account.isServer(relyingPartyID: "passbolt.example.com"))
  }
}

extension Account {

  fileprivate static func mock(
    domain: String
  ) -> Self {
    .init(
      localID: "account",
      domain: .init(rawValue: domain),
      userID: .mock_1,
      fingerprint: "FINGERPRINT"
    )
  }
}
