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

/// Adds a group to the recipients on the confirmation screen, which is where a share is composed.
internal struct AddPermissionForGroup: UITestStep {

  internal var name: String { "Add permission for \(groupName)" }

  private let groupName: String

  internal init(groupName: String) {
    self.groupName = groupName
  }

  @MainActor
  internal func execute() throws {
    application.descendants(matching: .any)
      .matching(identifier: "permissions.confirm.add")
      .firstMatch
      .tap()

    // The picker refreshes users and groups from the server before opening. Its field answers to
    // `permissions.confirm.add.search`, not `search.view.input` - the identifier set on the whole `SearchView`
    // replaces the one its text field carries, and lands on the search icon too, hence the `textFields` query.
    let textField: XCUIElement = application.textFields["permissions.confirm.add.search"]
    guard textField.waitForExistence(timeout: .slowNetworkCall)
    else { throw AssertionFailure("Recipient picker was not shown") }
    textField.tap()
    textField.typeText(groupName)
    // Apply is anchored to the bottom of the picker, where the search keyboard would swallow the tap.
    dismissKeyboardIfPresent()

    let groupCandidate: XCUIElement = application.descendants(matching: .any)
      .matching(identifier: "permissions.confirm.add.group.\(groupName)")
      .firstMatch
    guard groupCandidate.waitForExistence(timeout: .networkCall)
    else { throw AssertionFailure("Group candidate '\(groupName)' not offered") }
    groupCandidate.tap()

    let applyButton: XCUIElement = application.buttons["permissions.confirm.add.apply"]
    guard applyButton.waitForExistence(timeout: .standardUI)
    else { throw AssertionFailure("Apply was not offered in the recipient picker") }
    guard applyButton.isHittable
    else { throw AssertionFailure("Apply is covered by another view - the picker cannot be applied") }
    applyButton.tap()

    // Applying fetches the recipient's key and membership before the row appears. Waiting for *hittable* also
    // proves the picker closed - `Tap` only checks existence, so a button beneath it would be tapped through.
    let addedRow: XCUIElement = application.descendants(matching: .any)
      .matching(identifier: "permissions.confirm.row.\(groupName)")
      .firstMatch
    try WaitFor(
      addedRow,
      predicate: "isHittable == true",
      timeout: .slowNetworkCall,
      "Group '\(groupName)' added to the recipients"
    )
    .execute()
  }
}
