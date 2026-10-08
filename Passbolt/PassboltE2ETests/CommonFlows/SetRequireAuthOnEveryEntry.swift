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

internal struct SetRequireAuthOnEveryEntry: CombinedUITestStep {

  internal let name: String
  private let enabled: Bool
  private let file: StaticString
  private let line: UInt

  /// - Parameters:
  ///   - enabled: The state the toggle is left in.
  internal init(
    enabled: Bool,
    file: StaticString = #fileID,
    line: UInt = #line
  ) {
    self.name = "SetRequireAuthOnEveryEntry: \(enabled)"
    self.enabled = enabled
    self.file = file
    self.line = line
  }

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    OpenSettingsTab()
    On(SettingsScreen.self) { settings in
      Tap(settings.expertSettings, "Open expert settings")
        .scrollIfNeeded()
    }
    On(ExpertSettingsScreen.self) { expert in
      When(expert.requireAuthEnabled != self.enabled, "Toggle holds the opposite state") {
        Tap(expert.requireAuthToggle, "Toggle require auth on every entry")
      }
      WaitFor(
        expert.requireAuthToggle,
        predicate: "value == \"\(self.enabled ? "1" : "0")\"",
        "Require auth on every entry is \(self.enabled ? "enabled" : "disabled")",
        file: self.file,
        line: self.line
      )
      Tap(expert.backButton, "Leave expert settings")
    }
    OpenHomeTab()
  }
}
