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

import Display
import FeatureScopes
import OSFeatures

internal enum CoachingWarningNavigationDestination: NavigationDestination {

  internal typealias TransitionContext = CoachingWarningController.Context
}

internal typealias NavigationToCoachingWarning = NavigationTo<CoachingWarningNavigationDestination>

extension NavigationToCoachingWarning {

  fileprivate static var live: FeatureLoader {
    partialSheetPresentationTransition(
      to: CoachingWarningView.self
    )
  }
}

/// Time the coached moment waits for an evaluation that is not ready yet.
private let coachingEvaluationTimeout: Duration = .seconds(5)

extension NavigationToCoachingWarning {

  /// Uses the evaluation at the coached moment of an operation.
  /// Shows the warning when the risk calls for it and reports how the result was used.
  /// Returns `false` only when the user decided to stop the operation.
  /// `afterEvaluation` runs once the risk is known and before the warning is presented,
  /// so the screen that started the check can stay visible (with its loading state) while waiting.
  internal func proceedAfterCoachingCheck(
    _ evaluation: OSTrustInsights.Evaluation,
    for operation: OSTrustInsights.Operation,
    afterEvaluation: @MainActor () async -> Void = {}
  ) async -> Bool {
    let risk: OSTrustInsights.CoachingRisk = await evaluation.risk(coachingEvaluationTimeout)
    await afterEvaluation()
    guard risk != .noSignal
    else {
      evaluation.reportConsumption(.unchangedFriction)
      return true
    }

    let (decisions, continuation):
      (
        AsyncStream<CoachingWarningController.Decision>,
        AsyncStream<CoachingWarningController.Decision>.Continuation
      ) = AsyncStream<CoachingWarningController.Decision>.makeStream()

    do {
      try await self.perform(
        context: .init(
          operation: operation,
          decide: { (decision: CoachingWarningController.Decision) in
            continuation.yield(decision)
            continuation.finish()
          }
        )
      )
    }
    catch {
      // Failing to warn must not block the operation, it continues as before.
      error.logged()
      evaluation.reportConsumption(.error)
      return true
    }
    // Showing the warning is the friction, whatever the user decides,
    // so it is reported right away and not lost if the app is closed meanwhile.
    evaluation.reportConsumption(.increasedFriction)

    let decision: CoachingWarningController.Decision = await decisions.first(where: { _ in true }) ?? .cancel
    return decision == .proceed
  }
}

extension FeaturesRegistry {

  internal mutating func useLiveNavigationToCoachingWarning() {
    self.use(
      NavigationToCoachingWarning.live,
      in: SessionScope.self
    )
  }
}
