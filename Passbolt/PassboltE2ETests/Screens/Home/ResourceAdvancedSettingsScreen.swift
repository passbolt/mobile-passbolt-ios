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

/// Advanced settings of the resource creation form - the sections displayed after tapping
/// "View advanced settings". It is the same screen as the form itself, only extended with the sections below it.
final internal class ResourceAdvancedSettingsScreen: Screen {

  /// Only the bottom overlay button is required - the sections start below the fold on small devices,
  /// where content out of view is dropped from the accessibility hierarchy until scrolled to.
  override internal var requiredElements: Array<XCUIElement> {
    [
      saveButton
    ]
  }

  internal lazy var saveButton: XCUIElement = self.application.buttons["screen.resource.edit"]
  internal lazy var additionalSecretsHeader: XCUIElement = self.application.staticTexts["Additional secrets"]
  internal lazy var metadataHeader: XCUIElement = self.application.staticTexts["Metadata"]
  internal lazy var appearanceItem: XCUIElement = self.application.staticTexts["Appearance"]
  internal lazy var additionalURIsItem: XCUIElement = self.application.staticTexts["Additional URIs"]
  internal lazy var descriptionItem: XCUIElement = self.application.staticTexts["Description"]

  /// Item of the "Additional secrets" section, i.e. "Password", "TOTP" or "Note".
  internal func additionalSecretItem(_ title: String) -> XCUIElement {
    self.application.staticTexts[title]
  }
}
