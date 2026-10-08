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

/// Scenarios stop right before saving the changes - the saved label persists on the device and would affect
/// subsequent and concurrently executed tests.
@MainActor
final internal class AccountDetailsTests: UITestCase {

  /// Maximum length of the account label accepted by the application.
  private static let maxLabelLength: Int = 80

  /// https://passbolt.testrail.io/index.php?/cases/view/2478
  func test_asALoggedInUserOnTheSwitchAccountDrawerICanTriggerTheAccountDetailsPage() async throws {
    let account: MockAccount = .automation
    await executeSteps {
      OpenAccountDetails()
      On(AccountDetailsScreen.self) { details in
        Verify(details.title.exists, "Account details title")
        Verify(details.backButton.isHittable, "Back arrow")
        Verify(details.avatar.exists, "Current avatar")
        Verify(details.labelTitle.exists, "Label field title")
        VerifyValue(element: details.labelField, expectedValue: "\(account.firstName) \(account.lastName)")
        Verify(details.labelInfo.exists, "Label explanation")
        Verify(details.nameTitle.exists, "Name label")
        Verify(details.credentialValue("\(account.firstName) \(account.lastName)").exists, "User's name")
        Verify(details.emailTitle.exists, "E-mail label")
        Verify(details.credentialValue(account.username).exists, "User's e-mail")
        WaitFor(details.roleTitle, timeout: .networkCall, "Role label")
        Verify(details.organizationURLTitle.exists, "Organization URL label")
        Verify(details.credentialValue(account.domain).exists, "User's organization URL")
        Verify(details.saveButton.exists, "Save button")
        Verify(details.transferAccountButton.exists, "Transfer account to another device button")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/2479
  /// Stops before tapping Save - see `AccountDetailsTests`.
  func test_asALoggedInUserOnTheAccountDetailsPageICanChangeTheLabelOfMyAccount() async throws {
    let label: String = "iOS label ".withRandomSuffix()
    await executeSteps {
      OpenAccountDetails()
      On(AccountDetailsScreen.self) { details in
        ReplaceText(label, in: details.labelField, "Type new label")
        VerifyValue(element: details.labelField, expectedValue: label)
        Verify(details.labelError.exists == false, "No validation error")
        Verify(details.saveButton.exists, "Save button")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/2480
  func test_asALoggedInUserOnTheAccountDetailsPageICannotChangeTheLabelWhenInputExceedsMaxSize() async throws {
    let maxLengthLabel: String = String(repeating: "a", count: AccountDetailsTests.maxLabelLength)
    // TypeText clears the field before typing, so the exceeding input is typed as a whole instead of appended.
    let exceedingLabel: String = maxLengthLabel + "a"
    await executeSteps {
      OpenAccountDetails()
      On(AccountDetailsScreen.self) { details in
        ReplaceText(maxLengthLabel, in: details.labelField, "Type label of the maximum length")
        Verify(details.labelError.exists == false, "No validation error at the maximum length")
        ReplaceText(exceedingLabel, in: details.labelField, "Type label one character over the maximum length")
          .dismissKeyboardIfNeeded()
        VerifyValue(element: details.labelField, expectedValue: exceedingLabel)
        WaitFor(details.labelError, "Validation error")
        VerifyEqual(details.labelError.label, "The maximum length has been exceeded.", "Max length error message")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/2481
  func test_asALoggedInUserOnTheAccountDetailsPageICanChangeTheLabelBackToMyCurrentName() async throws {
    await executeSteps {
      OpenAccountDetails()
      On(AccountDetailsScreen.self) { details in
        Verify(((details.labelField.value as? String) ?? "").isEmpty == false, "Label field is filled out")
        ClearText(in: details.labelField, "Empty label field")
        Verify(((details.labelField.value as? String) ?? "").isEmpty, "Label field is empty")
        Verify(details.labelError.exists == false, "No validation error")
        Verify(details.saveButton.exists, "Save button")
      }
    }
  }
}

/// Opens the "Account details" page from the "Switch account" drawer.
internal struct OpenAccountDetails: CombinedUITestStep {

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    OpenAccountMenu()
    On(AccountMenuScreen.self) { menu in
      Tap(menu.seeDetailsButton, "See details")
    }
  }
}

/// Removes the whole content of a text field.
private struct ClearText: UITestStep {

  internal let name: String
  private let element: XCUIElement
  private let file: StaticString
  private let line: UInt

  internal init(
    in element: XCUIElement,
    _ description: String? = nil,
    file: StaticString = #fileID,
    line: UInt = #line
  ) {
    self.name = description ?? "ClearText"
    self.element = element
    self.file = file
    self.line = line
  }

  @MainActor internal func execute() throws {
    try ensureExists(self.element, file: self.file, line: self.line)
    // Triple tap selects the whole single line content, the same way ReplaceText does.
    self.element.tap(withNumberOfTaps: 3, numberOfTouches: 1)
    self.dismissKeyboardIntroductionIfPresent()
    self.element.typeText(XCUIKeyboardKey.delete.rawValue)
  }
}
