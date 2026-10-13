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

/// Details of a folder, opened from the folder menu. The screen has an empty navigation title, so it is
/// recognized by its location field.
final internal class FolderDetailsScreen: Screen {

  override internal var requiredElements: Array<XCUIElement> {
    [
      locationButton
    ]
  }

  internal lazy var backButton: XCUIElement = self.application.buttons["ArrowLeft"]
  internal lazy var folderIcon: XCUIElement = self.application.images["FolderIcon"]
  internal lazy var sharedFolderIcon: XCUIElement = self.application.images["SharedFolderIcon"]
  internal lazy var nameLabel: XCUIElement = self.application.staticTexts["Name"]
  /// The 'Location' field - its label holds the field name and the path of the folder.
  internal lazy var locationButton: XCUIElement = self.application.buttons["folder.details.location.button"]
  /// Avatars of the users and groups the folder is shared with.
  internal lazy var permissionsButton: XCUIElement = self.application.buttons["folder.details.permissions.button"]

  internal func folderName(_ folderName: String) -> XCUIElement {
    self.application.staticTexts[folderName]
  }
}
