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

internal struct SelectFilter: CombinedUITestStep {

  internal let name: String
  private let filter: HomeFilter

  internal init(_ filter: HomeFilter) {
    self.name = "SelectFilter: \(filter.title)"
    self.filter = filter
  }

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    When(self.application.navigationBars[self.filter.title].exists == false, "Filter is not applied yet") {
      ClearSearchField()
      WaitFor(self.application.buttons["search.view.menu"], "Filter button")
      Tap(self.application.buttons["search.view.menu"], "Open filter")
      On(HomeFilterScreen.self) { drawer in
        // The drawer content scrolls and its trailing items start below the fold. Scrolling is
        // conditional so an already visible item is not scrolled out of view by the gesture.
        When(drawer.filterItem(self.filter).isHittable == false, "Filter is below the fold") {
          ScrollUntilVisible(drawer.filterItem(self.filter), "Scroll to \(self.filter.title)")
        }
        Tap(drawer.filterItem(self.filter), "Select \(self.filter.title)")
      }
    }
  }
}
