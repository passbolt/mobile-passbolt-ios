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

/// Creates a password with the given name from the create button of the currently displayed folder page.
/// The folder has to be one the user can update and which is not shared - creating in a shared folder goes
/// through the permission confirmation, see `PermissionConfirmationTests`.
internal struct CreateResourceInFolder: CombinedUITestStep {

  internal let name: String
  private let resourceName: ResourceName
  private let resource: ResourceTestData

  internal init(
    resourceName: ResourceName,
    resource: ResourceTestData = .testResource
  ) {
    self.name = "CreateResourceInFolder: \(resourceName)"
    self.resourceName = resourceName
    self.resource = resource
  }

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    On(FolderContentScreen.self) { content in
      Tap(content.createButton, "Create button")
    }
    On(FolderCreateMenuScreen.self) { menu in
      Tap(menu.addPasswordButton, "Add password")
    }
    On(ResourceEditScreen.self, timeout: .networkCall) { edit in
      TypeText(self.resourceName, into: edit.nameField, "Resource name")
        .dismissKeyboardIfNeeded()
      TypeText(self.resource.mainURI, into: edit.mainURIField, "Resource URI")
        .dismissKeyboardIfNeeded()
      TypeText(self.resource.username, into: edit.usernameField, "Resource username")
        .dismissKeyboardIfNeeded()
      TypeText(self.resource.password, into: edit.passwordField, "Resource password")
        .dismissKeyboardIfNeeded()
      Tap(edit.saveButton, "Save resource")
      // long timeout as currently it refreshes entire session data
      WaitForDisappearance(edit.saveButton, timeout: .longNetworkCall, "Save button")
    }
  }
}
