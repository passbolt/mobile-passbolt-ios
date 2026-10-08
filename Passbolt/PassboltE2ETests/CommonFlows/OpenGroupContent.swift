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

internal struct OpenGroupContent: CombinedUITestStep {

  internal let name: String
  private let groupName: String

  internal init(groupName: String) {
    self.name = "OpenGroupContent: \(groupName)"
    self.groupName = groupName
  }

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    SelectFilter(.groups)
    On(GroupsExplorerScreen.self, timeout: .networkCall) { groups in
      WaitForRefreshToComplete(groups.list)
      WaitFor(
        groups.groupRow(named: self.groupName),
        timeout: .networkCall,
        "\(self.groupName) is listed"
      )
      When(groups.groupRow(named: self.groupName).isHittable == false, "Group is below the fold") {
        ScrollUntilVisible(groups.groupRow(named: self.groupName), "Scroll to \(self.groupName)")
      }
      Tap(groups.groupRow(named: self.groupName), "Open \(self.groupName)")
    }
    On(HomeListScreen.self, timeout: .networkCall) { home in
      WaitFor(
        home.navigationBar(titled: self.groupName),
        timeout: .networkCall,
        "Group content is displayed"
      )
      WaitForRefreshToComplete(home.list)
    }
  }
}
