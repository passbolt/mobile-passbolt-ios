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

/// Scenarios covering the folder menu and the folder details - its location and its permissions. They rely on
/// the folders described in `FolderTreeTestData`.
@MainActor
final internal class FolderDetailsTests: UITestCase {

  /// https://passbolt.testrail.io/index.php?/cases/view/20415
  ///
  /// The drawer title is not asserted - it repeats the folder name, which the page header displays as well.
  func test_onTheFolderWorkspaceICanOpenTheFolderMenu() async throws {
    await executeSteps {
      OpenFolder(FolderTreeTestData.tree)
      On(FolderContentScreen.self) { content in
        Tap(content.menuButton, "Open the folder menu")
      }
      On(FolderMenuScreen.self) { menu in
        VerifyEqual(menu.seeDetailsButton.label, "See details", "'See details' item")
        Verify(menu.seeDetailsIcon.exists, "Magnifier icon")
        Verify(menu.closeButton.exists, "Close button")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20416
  func test_onTheFolderMenuICanCloseTheDrawerAndGoBackToTheFolder() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      On(FolderContentScreen.self) { content in
        Tap(content.menuButton, "Open the folder menu")
      }
      On(FolderMenuScreen.self) { menu in
        Tap(menu.closeButton, "Close the folder menu")
        WaitForDisappearance(menu.seeDetailsButton, "Drawer is closed")
      }
      On(FolderContentScreen.self) { content in
        Verify(content.title(of: tree.tree.folderName).exists, "Folder page is displayed")
        WaitFor(content.folderRow(named: tree.alphaSubfolder.folderName), "Folder content is displayed")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20417
  func test_fromTheFolderMenuICanOpenTheDetailsOfTheFolder() async throws {
    await executeSteps {
      OpenFolder(FolderTreeTestData.tree)
      On(FolderContentScreen.self) { content in
        Tap(content.menuButton, "Open the folder menu")
      }
      On(FolderMenuScreen.self) { menu in
        Tap(menu.seeDetailsButton, "See details")
        WaitForDisappearance(menu.seeDetailsButton, "Drawer is closed")
      }
      On(FolderDetailsScreen.self, timeout: .networkCall) { details in
        Verify(details.folderName(FolderTreeTestData.tree.folderName).exists, "Details of the folder")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20418
  func test_onTheFolderDetailsPageISeeTheInformationOfTheFolder() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      OpenSubfolder(tree.alphaSubfolder)
      OpenFolderDetails()
      On(FolderDetailsScreen.self) { details in
        Verify(details.folderIcon.exists, "Folder icon")
        Verify(details.folderName(tree.alphaSubfolder.folderName).exists, "Name of the folder")
        Verify(details.nameLabel.exists, "'Name' field")
        Verify(details.locationButton.label.contains("Location"), "'Location' field")
        Verify(details.locationButton.label.contains(tree.tree.folderName), "Location holds the path of the folder")
        Verify(details.permissionsButton.exists, "Avatars of the users and groups the folder is shared with")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20419
  func test_onTheFolderDetailsPageISeeASharedFolderIconWhenTheFolderIsShared() async throws {
    await executeSteps {
      Group("A shared folder has the shared folder icon") {
        OpenFolder(FolderTreeTestData.readOnlyFolder)
        OpenFolderDetails()
        On(FolderDetailsScreen.self) { details in
          Verify(details.sharedFolderIcon.exists, "Shared folder icon")
          Verify(details.folderIcon.exists == false, "No folder icon")
        }
      }
      Group("A folder which is not shared has the folder icon") {
        On(FolderDetailsScreen.self) { details in
          Tap(details.backButton, "Back to the folder page")
        }
        OpenFolder(FolderTestData.emptyFolder)
        OpenFolderDetails()
        On(FolderDetailsScreen.self) { details in
          Verify(details.folderIcon.exists, "Folder icon")
          Verify(details.sharedFolderIcon.exists == false, "No shared folder icon")
        }
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20420
  func test_onTheFolderDetailsPageICanOpenTheLocationOfTheFolder() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      OpenSubfolder(tree.alphaSubfolder)
      OpenFolderDetails()
      On(FolderDetailsScreen.self) { details in
        Tap(details.locationButton, "Open the location")
      }
      On(FolderLocationDetailsScreen.self, timeout: .networkCall) { location in
        Verify(location.pathElement(named: "Root").exists, "Path starts from the root folder")
        Verify(location.pathElement(named: tree.tree.folderName).exists, "Parent folder")
        Verify(location.pathElement(named: tree.alphaSubfolder.folderName).exists, "The folder itself")
        Verify(
          location.pathElement(named: "Root").isAbove(location.pathElement(named: tree.tree.folderName)),
          "Root is the first level of the path"
        )
        Verify(
          location.pathElement(named: tree.tree.folderName)
            .isAbove(location.pathElement(named: tree.alphaSubfolder.folderName)),
          "The folder is the last level of the path"
        )
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20421
  func test_onTheFolderDetailsPageICanOpenTheListOfPermissionsOfTheFolder() async throws {
    await executeSteps {
      OpenFolder(FolderTreeTestData.readOnlyFolder)
      OpenFolderDetails()
      On(FolderDetailsScreen.self) { details in
        Tap(details.permissionsButton, "Open the permissions")
      }
      On(FolderPermissionsListScreen.self, timeout: .networkCall) { permissions in
        WaitFor(permissions.row(displaying: "is owner"), timeout: .networkCall, "Owner of the folder is listed")
        Verify(permissions.row(displaying: "can read").exists, "Read permission of the current user is listed")
      }
    }
  }
}
