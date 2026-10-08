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

/// Sends the application to the background and brings it back to the foreground.
internal struct SendToBackgroundAndReturn: CombinedUITestStep {

  internal let name: String
  private let timeout: TimeInterval
  private let file: StaticString
  private let line: UInt

  /// - Parameters:
  ///   - timeout: Maximum time in seconds allowed for each of the awaited transitions.
  ///   - description: Optional human-readable description of the step, surfaced in test reports.
  internal init(
    timeout: TimeInterval = .standardUI,
    _ description: String? = nil,
    file: StaticString = #fileID,
    line: UInt = #line
  ) {
    self.name = description ?? "SendToBackgroundAndReturn"
    self.timeout = timeout
    self.file = file
    self.line = line
  }

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    PressHomeButton()
    // An application leaving the foreground passes through `runningBackground` on its way to
    // `runningBackgroundSuspended`, so the wait is for anything but the foreground rather than for
    // one exact state which could be missed.
    WaitFor(
      self.application,
      predicate: "state != \(XCUIApplication.State.runningForeground.rawValue)",
      timeout: self.timeout,
      "Application left the foreground",
      file: self.file,
      line: self.line
    )
    WaitForBackgroundSuspension(timeout: self.timeout)
    ActivateApplication()
    WaitFor(
      self.application,
      predicate: "state == \(XCUIApplication.State.runningForeground.rawValue)",
      timeout: self.timeout,
      "Application is back in the foreground",
      file: self.file,
      line: self.line
    )
  }
}

/// Waits for the application to be suspended, which the system does once the application has finished
/// handling its transition to the background.
private struct WaitForBackgroundSuspension: UITestStep {

  internal let name: String = "WaitForBackgroundSuspension"
  private let timeout: TimeInterval

  internal init(
    timeout: TimeInterval
  ) {
    self.timeout = timeout
  }

  @MainActor internal func execute() throws {
    let expectation: XCTNSPredicateExpectation = .init(
      "state == \(XCUIApplication.State.runningBackgroundSuspended.rawValue)",
      object: self.application
    )
    _ = XCTWaiter().wait(for: [expectation], timeout: self.timeout)
  }
}

/// Presses the device home button, which sends the foreground application to the background.
private struct PressHomeButton: UITestStep {

  internal let name: String

  internal init(
    _ description: String? = nil
  ) {
    self.name = description ?? "PressHomeButton"
  }

  @MainActor internal func execute() throws {
    XCUIDevice.shared.press(.home)
  }
}

/// Brings the application back to the foreground without relaunching it.
private struct ActivateApplication: UITestStep {

  internal let name: String

  internal init(
    _ description: String? = nil
  ) {
    self.name = description ?? "ActivateApplication"
  }

  @MainActor internal func execute() throws {
    self.application.activate()
  }
}
