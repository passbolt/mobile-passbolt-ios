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

import Commons
import XCTest

@testable import UICommons

final class OTPValueViewCoveredCountdownTests: XCTestCase {

  func test_init_atPeriodStart_returnsFullPeriod() {
    let countdown: OTPValueView.CoveredCountdown = .init(
      at: Date(timeIntervalSince1970: 0),
      period: 30
    )

    XCTAssertEqual(countdown.timeLeft.rawValue, 30)
    XCTAssertEqual(countdown.period.rawValue, 30)
  }

  func test_init_withinPeriod_returnsRemainingTime() {
    // 1_000_000_010 % 30 == 20
    let countdown: OTPValueView.CoveredCountdown = .init(
      at: Date(timeIntervalSince1970: 1_000_000_010),
      period: 30
    )

    XCTAssertEqual(countdown.timeLeft.rawValue, 10)
  }

  func test_init_atLastSecondOfPeriod_returnsOneSecond() {
    let countdown: OTPValueView.CoveredCountdown = .init(
      at: Date(timeIntervalSince1970: 59),
      period: 30
    )

    XCTAssertEqual(countdown.timeLeft.rawValue, 1)
  }

  func test_init_withNonPositivePeriod_clampsPeriodToOneSecond() {
    let countdown: OTPValueView.CoveredCountdown = .init(
      at: Date(timeIntervalSince1970: 1_000_000_010),
      period: 0
    )

    XCTAssertEqual(countdown.timeLeft.rawValue, 1)
    XCTAssertEqual(countdown.period.rawValue, 1)
  }
}
