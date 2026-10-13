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

/// Users and groups having access to a folder. Unlike the permissions of a resource (`PermissionsListScreen`),
/// the folder permissions are read-only on mobile - there is no "Edit permissions" button.
final internal class FolderPermissionsListScreen: Screen {

  override internal var requiredElements: Array<XCUIElement> {
    [
      title
    ]
  }

  internal lazy var title: XCUIElement = self.application.staticTexts["Shared with"]
  internal lazy var backButton: XCUIElement = self.application.buttons["ArrowLeft"]

  /// Row of the list displaying the given text - a user name or a permission label ("is owner", "can update",
  /// "can read").
  internal func row(displaying text: String) -> XCUIElement {
    self.application
      .descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS %@", text))
      .firstMatch
  }
}
