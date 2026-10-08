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

final internal class HomeListScreen: Screen {

  override var requiredElements: Array<XCUIElement> {
    [
      list
    ]
  }

  /// The home list container. Exposes the refresh state via its accessibility value
  /// (`"refreshing"` / `"idle"`) — see `WaitForRefreshToComplete`.
  internal lazy var list: XCUIElement = self.application.scrollViews["home.list.collection.view"]

  /// Avatar of the currently signed in account, in the search bar - opens the "Switch account" drawer.
  /// `SearchView` labels its trailing accessory slot `search.view.cancel` and that identifier replaces
  /// whatever the accessory itself declares, so the avatar is reachable only under that name.
  internal lazy var accountAvatar: XCUIElement = self.application.buttons["search.view.cancel"]

  /// Leading navigation item, present only when the list is the content of a folder, a tag or a group -
  /// the root of every presentation mode hides it.
  internal lazy var backButton: XCUIElement = self.application.buttons["ArrowLeft"]

  /// Opens the "Filter view by" drawer. Present only while the search field is empty and unfocused -
  /// see `ClearSearchField`.
  internal lazy var filterButton: XCUIElement = self.application.buttons["search.view.menu"]
  internal lazy var searchField: XCUIElement = self.application.textFields["search.view.input"]
  /// Placeholder shown instead of list content when nothing matches the applied filter or search.
  internal lazy var emptyListMessage: XCUIElement = self.application.staticTexts["There are no results"]

  /// Navigation bar of the list opened by a filter. Every resource list mode titles its screen with
  /// the label of its filter.
  internal func navigationBar(of filter: HomeFilter) -> XCUIElement {
    self.application.navigationBars[filter.title]
  }

  /// Cell of a resource in the list, matched by the identifier the list derives from the resource name.
  internal func resourceCell(named resourceName: String) -> XCUIElement {
    self.application
      .buttons
      .matching(NSPredicate(format: "identifier == %@", "resources_list_resource_\(resourceName)"))
      .firstMatch
  }

  /// Navigation bar of a list titled by its content rather than by a filter - a tag slug or a group name.
  internal func navigationBar(titled title: String) -> XCUIElement {
    self.application.navigationBars[title]
  }

  /// First resource cell currently in the hierarchy. The list is virtualized, so this is the first row of
  /// the rendered window rather than of the whole data set - which is what makes it usable to tell that
  /// the window moved after scrolling. The menu button of a row carries the row identifier as well, so it
  /// is excluded by its label.
  internal lazy var firstResourceCell: XCUIElement = self.application
    .buttons
    .matching(
      NSPredicate(
        format: "identifier BEGINSWITH %@ AND label != %@",
        "resources_list_resource_",
        "More"
      )
    )
    .firstMatch

  /// Menu ("More") button of the first rendered resource row - opens the resource contextual menu.
  internal lazy var firstResourceCellMenuButton: XCUIElement = self.application
    .buttons
    .matching(
      NSPredicate(
        format: "identifier BEGINSWITH %@ AND label == %@",
        "resources_list_resource_",
        "More"
      )
    )
    .firstMatch
}
