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

/// Page of a single folder in the folders explorer. Told apart from the root by the back arrow and the
/// folder menu ('3 dots'), which the root does not have. The create button is absent from folders the user
/// can only read, so it is not a required element.
final internal class FolderContentScreen: Screen, FolderContentListing {

  override internal var requiredElements: Array<XCUIElement> {
    [
      backButton,
      menuButton,
    ]
  }

  internal lazy var backButton: XCUIElement = self.application.buttons["ArrowLeft"]
  internal lazy var menuButton: XCUIElement = self.application.buttons["folder.explorer.menu.button"]
  /// Header icon of a folder which is not shared with anyone else.
  internal lazy var folderIcon: XCUIElement = self.application.images["Folder"]
  /// Header icon of a folder shared with another user or a group.
  internal lazy var sharedFolderIcon: XCUIElement = self.application.images["SharedFolder"]
  internal lazy var createButton: XCUIElement = self.application.buttons["folder_contents_create_button"]
  internal lazy var filterButton: XCUIElement = self.application.buttons["Filter"]
  internal lazy var searchField: XCUIElement = self.application.textFields["search.view.input"]
  /// Avatar of the current account in the search bar - `SearchView` labels its trailing accessory slot
  /// `search.view.cancel`, see `HomeListScreen.accountAvatar`.
  internal lazy var searchCancel: XCUIElement = self.application.buttons["search.view.cancel"]
  internal lazy var noResultsText: XCUIElement = self.application.staticTexts["There are no results"]

  /// Header of the page - the navigation title is the name of the folder.
  internal func title(of folderName: String) -> XCUIElement {
    self.application.navigationBars[folderName]
  }
}
