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
final class AccountExportInfoViewControllerTests: FeaturesTestCase {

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

  func test_start_showsAuthorization_andReportsUnchangedFriction_whenNoCoachingSignal() async throws {
    let consumption: CriticalState<Array<OSTrustInsights.Consumption>> = .init(.init())
    patch(
      \OSTrustInsights.beginEvaluation,
      with: always(.recording(.noSignal, into: consumption))
    )
    patch(
      \NavigationToAccountExportAuthorization.performAnimated,
      with: always(self.mockExecuted())
    )

    let tested: AccountExportInfoViewController = try self.testedInstance()

    await tested.start()

    XCTAssertTrue(self.mockWasExecuted)
    XCTAssertEqual([.unchangedFriction], consumption.get())
  }

  func test_start_showsAuthorization_andReportsIncreasedFriction_whenUserProceedsAfterWarning() async throws {
    let consumption: CriticalState<Array<OSTrustInsights.Consumption>> = .init(.init())
    patch(
      \OSTrustInsights.beginEvaluation,
      with: always(.recording(.medium, into: consumption))
    )
    patch(
      \NavigationToCoachingWarning.performAnimated,
      with: { (_, context: CoachingWarningController.Context, _, _) in
        context.decide(.proceed)
      }
    )
    patch(
      \NavigationToAccountExportAuthorization.performAnimated,
      with: always(self.mockExecuted())
    )

    let tested: AccountExportInfoViewController = try self.testedInstance()

    await tested.start()

    XCTAssertTrue(self.mockWasExecuted)
    XCTAssertEqual([.increasedFriction], consumption.get())
  }

  func test_start_doesNotShowAuthorization_andReportsIncreasedFriction_whenUserCancelsAfterWarning() async throws {
    let consumption: CriticalState<Array<OSTrustInsights.Consumption>> = .init(.init())
    let authorizationShown: CriticalState<Bool> = .init(false)
    patch(
      \OSTrustInsights.beginEvaluation,
      with: always(.recording(.high, into: consumption))
    )
    patch(
      \NavigationToCoachingWarning.performAnimated,
      with: { (_, context: CoachingWarningController.Context, _, _) in
        context.decide(.cancel)
      }
    )
    patch(
      \NavigationToAccountExportAuthorization.performAnimated,
      with: always(authorizationShown.set(true))
    )

    let tested: AccountExportInfoViewController = try self.testedInstance()

    await tested.start()

    XCTAssertFalse(authorizationShown.get())
    XCTAssertEqual([.increasedFriction], consumption.get())
  }

  func test_start_evaluatesAgain_whenRetried_afterNoCoachingSignal() async throws {
    let consumption: CriticalState<Array<OSTrustInsights.Consumption>> = .init(.init())
    let risks: CriticalState<Array<OSTrustInsights.CoachingRisk>> = .init([.noSignal, .high])
    let warningsShown: CriticalState<Int> = .init(0)
    patch(
      \OSTrustInsights.beginEvaluation,
      with: { (_: OSTrustInsights.Operation) -> OSTrustInsights.Evaluation in
        let risk: OSTrustInsights.CoachingRisk = risks.access { (risks: inout Array<OSTrustInsights.CoachingRisk>) in
          risks.isEmpty ? .noSignal : risks.removeFirst()
        }
        return .recording(risk, into: consumption)
      }
    )
    patch(
      \NavigationToCoachingWarning.performAnimated,
      with: { (_, context: CoachingWarningController.Context, _, _) in
        warningsShown.access { (count: inout Int) in
          count += 1
        }
        context.decide(.cancel)
      }
    )
    patch(
      \NavigationToAccountExportAuthorization.performAnimated,
      with: always(Void())
    )

    let tested: AccountExportInfoViewController = try self.testedInstance()

    await tested.start()
    await tested.start()

    XCTAssertEqual(1, warningsShown.get(), "Coaching that starts after the first attempt is detected on retry")
    XCTAssertEqual([.unchangedFriction, .increasedFriction], consumption.get())
  }
}

extension OSTrustInsights.Evaluation {

  fileprivate static func recording(
    _ risk: OSTrustInsights.CoachingRisk,
    into consumption: CriticalState<Array<OSTrustInsights.Consumption>>
  ) -> Self {
    Self(
      risk: { _ in risk },
      reportConsumption: { (reported: OSTrustInsights.Consumption) in
        consumption.access { (consumption: inout Array<OSTrustInsights.Consumption>) in
          consumption.append(reported)
        }
      }
    )
  }
}
