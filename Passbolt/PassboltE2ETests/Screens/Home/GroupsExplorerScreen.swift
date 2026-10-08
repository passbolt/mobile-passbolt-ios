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

final internal class GroupsExplorerScreen: Screen {

  override internal var requiredElements: Array<XCUIElement> {
    [
      title,
      list,
    ]
  }

  internal lazy var title: XCUIElement = self.application.navigationBars[HomeFilter.groups.title]
  /// The list container, shared with every other home list. Exposes the refresh state via its
  /// accessibility value (`"refreshing"` / `"idle"`) - see `WaitForRefreshToComplete`.
  internal lazy var list: XCUIElement = self.application.scrollViews["home.list.collection.view"]
  internal lazy var searchField: XCUIElement = self.application.textFields["search.view.input"]
  internal lazy var filterButton: XCUIElement = self.application.buttons["search.view.menu"]
  internal lazy var emptyListMessage: XCUIElement = self.application.staticTexts["There are no results"]
  /// Resource lists offer a create button; the explorers do not - groups are not created on mobile.
  internal lazy var createButton: XCUIElement = self.application.buttons["Create"]
  /// Present only in the content mode of the explorer, so its absence tells that the group list is displayed.
  internal lazy var backButton: XCUIElement = self.application.buttons["ArrowLeft"]

  /// Row of a user group, matched by the identifier the list derives from the group name.
  internal func groupRow(named groupName: String) -> XCUIElement {
    self.application
      .buttons
      .matching(NSPredicate(format: "identifier == %@", "user_groups_list_group_\(groupName)"))
      .firstMatch
  }
}
