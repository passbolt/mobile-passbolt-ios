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
import OSFeatures

internal final class CoachingWarningController: ViewController {

  internal enum Decision: Sendable, Equatable {

    case proceed
    case cancel
  }

  internal struct Context: Sendable {

    internal var operation: OSTrustInsights.Operation
    internal var decide: @Sendable (Decision) -> Void
  }

  internal struct ViewState: Equatable {

    internal var operation: OSTrustInsights.Operation
    internal var continueDelayRemaining: Int
  }

  /// Seconds before the continue action becomes enabled.
  private static let continueDelay: Int = 10

  internal nonisolated let viewState: ViewStateSource<ViewState>

  private let decide: @Sendable (Decision) -> Void
  private let navigationToSelf: NavigationToCoachingWarning

  internal init(
    context: Context,
    features: Features
  ) throws {
    self.decide = context.decide
    self.navigationToSelf = try features.instance()
    self.viewState = .init(
      initial: .init(
        operation: context.operation,
        continueDelayRemaining: Self.continueDelay
      )
    )
  }

  deinit {
    self.decide(.cancel)
  }
}

extension CoachingWarningController {

  internal func countDown() async {
    while await self.viewState.current.continueDelayRemaining > 0 {
      do {
        try await Task.sleep(for: .seconds(1))
      }
      catch {
        return  // cancelled when the view disappears
      }
      self.viewState.update { (state: inout ViewState) in
        state.continueDelayRemaining -= 1
      }
    }
  }

  internal func proceed() async {
    guard await self.viewState.current.continueDelayRemaining == 0
    else { return }
    await self.navigationToSelf.revertCatching()
    self.decide(.proceed)
  }

  internal func cancel() async {
    await self.navigationToSelf.revertCatching()
    self.decide(.cancel)
  }
}
