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

final class PasskeyPRFTests: XCTestCase {

  func test_prfAssertionInput_prefersPerCredentialSalts() {
    let defaultSalts: PasskeyPRFSalts = .init(first: Data([0x01]), second: .none)
    let credentialSalts: PasskeyPRFSalts = .init(first: Data([0x02]), second: .none)
    let input: PasskeyPRFAssertionInput = .init(
      salts: defaultSalts,
      perCredentialSalts: [Data([0xAA]): credentialSalts]
    )

    XCTAssertEqual(input.salts(for: Data([0xAA])), credentialSalts)
    XCTAssertEqual(input.salts(for: Data([0xBB])), defaultSalts)
  }

  func test_prfAssertionInput_hasNoSalts_withoutDefaultAndCredentialEntry() {
    let input: PasskeyPRFAssertionInput = .init(
      salts: .none,
      perCredentialSalts: [Data([0xAA]): .init(first: Data([0x02]), second: .none)]
    )

    XCTAssertNil(input.salts(for: Data([0xBB])))
  }
}
