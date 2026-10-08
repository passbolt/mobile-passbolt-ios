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

/// Verifies which filter the home screen currently presents.
internal struct VerifyActiveFilter: CombinedUITestStep {

  internal let name: String
  private let filter: HomeFilter
  private let timeout: TimeInterval
  private let file: StaticString
  private let line: UInt

  /// - Parameters:
  ///   - filter: The filter expected to be applied to the home screen.
  ///   - timeout: Maximum time in seconds to wait for its screen to be displayed.
  internal init(
    _ filter: HomeFilter,
    timeout: TimeInterval = .networkCall,
    file: StaticString = #fileID,
    line: UInt = #line
  ) {
    self.name = "VerifyActiveFilter: \(filter.title)"
    self.filter = filter
    self.timeout = timeout
    self.file = file
    self.line = line
  }

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    WaitFor(
      self.application.navigationBars[self.filter.title],
      timeout: self.timeout,
      "\(self.filter.title) is the active filter",
      file: self.file,
      line: self.line
    )
  }
}
