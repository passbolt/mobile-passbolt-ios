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

internal protocol UITestStep: ApplicationAccessor {

  var name: String { get }
  @MainActor func execute() throws

}

extension UITestStep {
  var name: String {
    String(describing: Self.self)
  }

  @MainActor
  func ensureExists(_ element: XCUIElement, file: StaticString, line: UInt) throws {
    if !element.exists {
      throw ElementMissing(
        "Expected element to exist, but it does not.",
        file: file,
        line: line
      )
    }
  }

  /// Closes the keyboard if one is up. Anything anchored to the bottom of a screen sits under it, so a tap meant
  /// for a button there lands on a key instead.
  @MainActor
  func dismissKeyboardIfPresent() {
    self.dismissKeyboardIntroductionIfPresent()
    guard self.application.keyboards.count > 0,
      self.application.keyboards.buttons["Return"].exists
    else { return }
    self.application.keyboards.buttons["Return"].tap()
  }

  /// Closes the slide-to-type introduction iOS 27 shows over the keyboard the first time it appears on a fresh
  /// simulator. It covers the lower part of the screen, so taps meant for elements there land on it instead.
  /// The lookup is scoped to the introduction view - "Continue" alone could match a button of the app itself.
  @MainActor
  func dismissKeyboardIntroductionIfPresent() {
    let continueButton: XCUIElement = self.application.otherElements["UIContinuousPathIntroductionView"]
      .buttons["Continue"]
    guard continueButton.exists else { return }
    continueButton.tap()
  }
}

@resultBuilder
internal enum UITestStepsBuilder {

  static func buildExpression(_ step: UITestStep) -> Array<UITestStep> {
    [step]
  }

  static func buildExpression(_ steps: Array<UITestStep>) -> Array<UITestStep> {
    steps
  }

  static func buildBlock(_ components: Array<UITestStep>...) -> Array<UITestStep> {
    components.flatMap { $0 }
  }

  static func buildOptional(_ component: Array<UITestStep>?) -> Array<UITestStep> {
    component ?? []
  }

  static func buildEither(first component: Array<UITestStep>) -> Array<UITestStep> {
    component
  }

  static func buildEither(second component: Array<UITestStep>) -> Array<UITestStep> {
    component
  }

  static func buildArray(_ components: Array<Array<UITestStep>>) -> Array<UITestStep> {
    components.flatMap { $0 }
  }
}
