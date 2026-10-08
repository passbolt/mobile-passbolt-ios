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

@MainActor
final internal class CreateResourceFormTests: UITestCase {

  /// https://passbolt.testrail.io/index.php?/cases/view/13855
  func test_iCanSeeAResourceCreationFormWithResourceName_password() async throws {
    await executeSteps {
      OpenCreatePasswordForm()
      On(ResourceEditScreen.self) { form in
        Verify(form.nameField.exists, "Resource name field")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/13855
  func test_iCanSeeAResourceCreationFormWithResourceName_totp() async throws {
    await executeSteps {
      OpenCreateTOTPForm()
      On(TOTPCreateScreen.self) { form in
        Verify(form.nameField.exists, "Resource name field")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/13856
  func test_iCanSeeAResourceCreationFormWithLeadingTOTPContentType() async throws {
    await executeSteps {
      OpenCreateTOTPForm()
      On(TOTPCreateScreen.self) { form in
        Verify(form.header.exists, "Resource creation screen title")
        Verify(form.mainURIField.exists, "Main URI field")
        Verify(form.secretField.exists, "Secret field")
        RevealAdvancedSettingsButton(form.advancedSettingsButton)
        Verify(form.advancedSettingsButton.exists, "View advanced settings button")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/13857
  func test_iCanSeeAResourceCreationFormWithLeadingPasswordContentType() async throws {
    let application: XCUIApplication = await self.application

    await executeSteps {
      OpenCreatePasswordForm()
      On(ResourceEditScreen.self) { form in
        Verify(application.staticTexts["Create a resource"].exists, "Resource creation screen title")
        Verify(form.mainURIField.exists, "Main URI field")
        Verify(form.usernameField.exists, "Username field")
        Verify(form.passwordField.exists, "Password field")
        RevealAdvancedSettingsButton(form.advancedSettingsButton)
        Verify(form.advancedSettingsButton.exists, "View advanced settings button")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/13858
  /// Covers the `v5-default` example - the test instance has v5 resource types enabled, so v4
  /// `password-and-description` resources can't be created on it.
  func test_iCanExpandAdvancedSettingsOnTheResourceCreationForm_password() async throws {
    await executeSteps {
      OpenCreatePasswordForm()
      On(ResourceEditScreen.self) { form in
        ExpandAdvancedSettings(form.advancedSettingsButton)
      }
      VerifyAdvancedSettings(additionalSecrets: ["TOTP", "Note"])
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/13858
  /// Covers the `v5-totp-standalone` example - the test instance has v5 resource types enabled, so v4
  /// `totp` resources can't be created on it.
  func test_iCanExpandAdvancedSettingsOnTheResourceCreationForm_totp() async throws {
    await executeSteps {
      OpenCreateTOTPForm()
      On(TOTPCreateScreen.self) { form in
        ExpandAdvancedSettings(form.advancedSettingsButton)
      }
      VerifyAdvancedSettings(additionalSecrets: ["Password"])
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/16940
  func test_iCanSeeTheCreateAStandaloneNoteScreen() async throws {
    await executeSteps {
      OpenCreateNoteForm()
      On(NoteEditScreen.self) { form in
        Verify(form.title.exists, "Create a resource title")
        Verify(form.backButton.exists, "Back arrow")
        Verify(form.nameLabel.exists, "Resource name label")
        Verify(form.nameField.exists, "Resource name field")
        Verify(form.nameField.placeholderValue == "Enter a name", "Resource name placeholder")
        Verify(form.noteSectionTitle.exists, "Note subsection")
        Verify(form.contentLabel.exists, "Content label")
        Verify(form.noteField.exists, "Content field")
        Verify(form.secretDisclaimer.exists, "Explanation about secret capability of a note")
        RevealAdvancedSettingsButton(form.additionalSettingsButton)
        Verify(form.additionalSettingsButton.exists, "View advanced settings button")
        Verify(form.saveButton.exists, "Create button")
        Verify(form.saveButton.label == "Create", "Create button title")
      }
    }
  }
}

private struct RevealAdvancedSettingsButton: UITestStep {

  internal let name: String = "Reveal View advanced settings"
  private let button: XCUIElement
  private let maxSwipeCount: Int = 10

  internal init(_ button: XCUIElement) {
    self.button = button
  }

  @MainActor internal func execute() throws {
    let overlay: XCUIElement = self.application.buttons["screen.resource.edit"]
    let start: XCUICoordinate = self.application.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
    let end: XCUICoordinate = self.application.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
    var swipeCount: Int = 0
    while self.isCovered(by: overlay) && swipeCount < self.maxSwipeCount {
      start.press(forDuration: 0.05, thenDragTo: end)
      swipeCount += 1
    }
    if self.isCovered(by: overlay) {
      throw AssertionFailure("View advanced settings button is not reachable above the Create button")
    }
  }

  @MainActor private func isCovered(by overlay: XCUIElement) -> Bool {
    guard self.button.exists, self.button.isHittable else { return true }
    guard overlay.exists else { return false }
    return self.button.frame.maxY > overlay.frame.minY
  }
}

/// Expands the advanced settings of the resource creation form and waits until they are displayed.
private struct ExpandAdvancedSettings: CombinedUITestStep {

  private let button: XCUIElement

  internal init(_ button: XCUIElement) {
    self.button = button
  }

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    RevealAdvancedSettingsButton(self.button)
    Tap(self.button, "View advanced settings")
    // The button is replaced with the advanced settings sections once tapped.
    WaitForDisappearance(self.button, "Advanced settings expanded")
  }
}

/// Verifies the sections displayed after expanding the advanced settings of the resource creation form.
private struct VerifyAdvancedSettings: CombinedUITestStep {

  private let additionalSecrets: Array<String>

  internal init(additionalSecrets: Array<String>) {
    self.additionalSecrets = additionalSecrets
  }

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    On(ResourceAdvancedSettingsScreen.self) { screen in
      self.revealAndVerify(screen.additionalSecretsHeader, "Additional secrets section")
      self.additionalSecrets.flatMap { (title: String) -> Array<UITestStep> in
        self.revealAndVerify(screen.additionalSecretItem(title), title)
      }
      self.revealAndVerify(screen.metadataHeader, "Metadata section")
      self.revealAndVerify(screen.appearanceItem, "Appearance")
      self.revealAndVerify(screen.additionalURIsItem, "Additional URIs")
      self.revealAndVerify(screen.descriptionItem, "Description")
    }
  }

  @UITestStepsBuilder
  @MainActor
  private func revealAndVerify(_ element: XCUIElement, _ description: String) -> Array<UITestStep> {
    When(element.isHittable == false, "\(description) is below the fold") {
      ScrollUntilVisible(element, "Scroll to \(description)")
    }
    Verify(element.exists, "\(description) item")
  }
}
