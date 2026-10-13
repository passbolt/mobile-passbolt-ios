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

/// Opens a folder located at the root level of the folders explorer. The folder is looked up with the search
/// field - the root list may hold more folders than fit on the screen - so going back from the opened folder
/// leads to the search results, not to the plain root list.
internal struct OpenFolder: CombinedUITestStep {

  internal let name: String
  private let folderName: String

  internal init(_ folder: FolderTestData) {
    self.name = "OpenFolder: \(folder.folderName)"
    self.folderName = folder.folderName
  }

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    SelectFilter(.folders)
    On(FoldersScreen.self, timeout: .networkCall) { folders in
      WaitForRefreshToComplete(folders.list)
      TypeText(self.folderName, into: folders.searchField, "Search for the folder")
      WaitFor(folders.folderRow(named: self.folderName), timeout: .networkCall, "Folder is listed")
      Tap(folders.folderRow(named: self.folderName), "Open the folder")
    }
    On(FolderContentScreen.self, timeout: .networkCall) { content in
      WaitFor(content.title(of: self.folderName), "Folder page is displayed")
    }
  }
}
