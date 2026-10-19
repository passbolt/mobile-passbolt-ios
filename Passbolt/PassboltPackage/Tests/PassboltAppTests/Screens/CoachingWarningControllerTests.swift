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

import FeatureScopes
import TestExtensions

@testable import Display
@testable import PassboltApp

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverUseImplicitlyUnwrappedOptionals
final class CoachingWarningControllerTests: FeaturesTestCase {

  private let decisions: CriticalState<Array<CoachingWarningController.Decision>> = .init(.init())

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default
      )
    )
  }

  func test_proceed_isIgnored_whileCountdownIsRunning() async throws {
    patch(
      \NavigationToCoachingWarning.mockRevert,
      with: always(self.mockExecuted())
    )

    let tested: CoachingWarningController = try self.testedInstance(context: self.context())

    await tested.proceed()

    withExtendedLifetime(tested) {
      XCTAssertFalse(self.mockWasExecuted)
      XCTAssertEqual(self.decisions.get(), [])
    }
  }

  func test_proceed_dismissesWarning_andDecidesProceed_whenCountdownFinished() async throws {
    patch(
      \NavigationToCoachingWarning.mockRevert,
      with: always(self.mockExecuted())
    )

    let tested: CoachingWarningController = try self.testedInstance(context: self.context())
    tested.viewState.update(\.continueDelayRemaining, to: 0)

    await tested.proceed()

    withExtendedLifetime(tested) {
      XCTAssertTrue(self.mockWasExecuted)
      XCTAssertEqual(self.decisions.get(), [.proceed])
    }
  }

  func test_cancel_dismissesWarning_andDecidesCancel_whileCountdownIsRunning() async throws {
    patch(
      \NavigationToCoachingWarning.mockRevert,
      with: always(self.mockExecuted())
    )

    let tested: CoachingWarningController = try self.testedInstance(context: self.context())

    await tested.cancel()

    withExtendedLifetime(tested) {
      XCTAssertTrue(self.mockWasExecuted)
      XCTAssertEqual(self.decisions.get(), [.cancel])
    }
  }

  private func context() -> CoachingWarningController.Context {
    let decisions: CriticalState<Array<CoachingWarningController.Decision>> = self.decisions
    return .init(
      operation: .accountTransfer,
      decide: { (decision: CoachingWarningController.Decision) in
        decisions.access { (decisions: inout Array<CoachingWarningController.Decision>) in
          decisions.append(decision)
        }
      }
    )
  }
}
