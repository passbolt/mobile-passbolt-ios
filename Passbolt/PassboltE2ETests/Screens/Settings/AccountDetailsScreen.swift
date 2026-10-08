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

final internal class AccountDetailsScreen: Screen {

  override internal var requiredElements: Array<XCUIElement> {
    [
      title,
      labelField,
    ]
  }

  internal lazy var title: XCUIElement = self.application.navigationBars["Account details"]
  internal lazy var backButton: XCUIElement = self.application.buttons["ArrowLeft"]
  /// Avatars are containers rather than plain images, so it is matched regardless of element type.
  internal lazy var avatar: XCUIElement =
    self.application
      .descendants(matching: .any)
      .matching(identifier: "account.details.avatar")
      .firstMatch
  internal lazy var labelTitle: XCUIElement = self.application.staticTexts["Label"]
  internal lazy var labelField: XCUIElement = self.application.textFields["form.textfield.text.Label"]
  internal lazy var labelInfo: XCUIElement =
    self.application.staticTexts["Label will be displayed in the account list and for authentication"]
  internal lazy var labelError: XCUIElement = self.application.staticTexts["form.field.error"]
  internal lazy var nameTitle: XCUIElement = self.application.staticTexts["Name"]
  internal lazy var emailTitle: XCUIElement = self.application.staticTexts["E-mail"]
  /// Displayed only once the role of the account is fetched from the server.
  internal lazy var roleTitle: XCUIElement = self.application.staticTexts["Role"]
  internal lazy var organizationURLTitle: XCUIElement = self.application.staticTexts["Organization URL"]
  /// Saves the account label. Scenarios must never tap it - the saved label persists on the device
  /// and would affect subsequent and concurrently executed tests.
  internal lazy var saveButton: XCUIElement = self.application.buttons["Save"]
  internal lazy var transferAccountButton: XCUIElement = self.application.buttons["Transfer account to another device"]

  internal func credentialValue(_ value: String) -> XCUIElement {
    self.application.staticTexts[value].firstMatch
  }
}
