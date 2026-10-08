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

/// Removes a group from the recipients by opening its details from the confirmation screen and using the Remove
/// action there. The list itself offers no removal - a level change or a removal is only committed from details.
internal struct RemovePermissionForGroup: UITestStep {

  internal var name: String { "Remove permission for \(groupName)" }

  private let groupName: String

  internal init(groupName: String) {
    self.groupName = groupName
  }

  @MainActor
  internal func execute() throws {
    let groupRow: XCUIElement = application.descendants(matching: .any)
      .matching(identifier: "permissions.confirm.row.\(groupName)")
      .firstMatch
    guard groupRow.waitForExistence(timeout: .networkCall)
    else { throw AssertionFailure("Recipient row '\(groupName)' not found") }
    groupRow.tap()

    let removeButton: XCUIElement = application.buttons["permissions.confirm.group.remove"]
    guard removeButton.waitForExistence(timeout: .networkCall)
    else { throw AssertionFailure("Remove was not offered in the details of '\(groupName)'") }
    removeButton.tap()

    // Removing returns to the recipient list, so the row going is what proves it landed.
    try WaitFor(
      groupRow,
      predicate: "exists == false",
      timeout: .standardUI,
      "Recipient '\(groupName)' removed from the list"
    )
    .execute()
  }
}
