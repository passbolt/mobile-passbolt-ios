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

/// Scenarios covering the folders explorer: the root list and the page of a single folder - its header,
/// content, navigation and paging. They rely on the folders described in `FolderTreeTestData`.
@MainActor
final internal class FolderViewTests: UITestCase {

  /// https://passbolt.testrail.io/index.php?/cases/view/3166
  func test_asAMobileUserIShouldBeAbleToSeeTheHomepageFilteredWithFolders() async throws {
    await executeSteps {
      SelectFilter(.folders)
      On(FoldersScreen.self, timeout: .networkCall) { folders in
        WaitForRefreshToComplete(folders.list)
        WaitFor(folders.firstFolderRow, timeout: .networkCall, "Folders are listed")
        // Resources at the root level may sit below the fold when the account holds many folders.
        When(folders.firstResourceRow.exists, "A resource is listed on the screen") {
          Verify(folders.firstFolderRow.isAbove(folders.firstResourceRow), "Folders are listed before resources")
        }
        TypeText(FolderTreeTestData.tree.folderName, into: folders.searchField, "Search for the folder tree")
        WaitFor(folders.folderRow(named: FolderTreeTestData.tree.folderName), timeout: .networkCall)
        Verify(
          folders.folderRow(named: FolderTreeTestData.tree.folderName, displays: "Root"),
          "Folder row displays its location"
        )
        // Resources left over by failed creation scenarios raise the count, so only its lower bound is checked.
        Verify(
          (folders.folderItemCount(named: FolderTreeTestData.tree.folderName) ?? 0)
            >= FolderTreeTestData.treeSeededItemCount,
          "Folder row displays the number of its items"
        )
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/3167
  func test_asAMobileUserIShouldBeAbleToSeeASharedFolderIconWhenTheFolderIsShared() async throws {
    await executeSteps {
      SelectFilter(.folders)
      On(FoldersScreen.self, timeout: .networkCall) { folders in
        WaitForRefreshToComplete(folders.list)
        TypeText(
          FolderTreeTestData.readOnlyFolder.folderName,
          into: folders.searchField,
          "Search for the shared folder"
        )
        WaitFor(folders.folderRow(named: FolderTreeTestData.readOnlyFolder.folderName), timeout: .networkCall)
        Verify(folders.application.images["SharedFolderIcon"].exists, "Shared folder icon is displayed")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20396
  func test_onTheFolderWorkspaceISeeTheFolderNameAndTheFolderIconInTheHeader() async throws {
    await executeSteps {
      OpenFolder(FolderTreeTestData.tree)
      On(FolderContentScreen.self) { content in
        Verify(content.title(of: FolderTreeTestData.tree.folderName).exists, "Folder name is the page title")
        Verify(content.folderIcon.exists, "Folder icon is displayed in the header")
        Verify(content.searchField.exists, "Search bar is displayed")
        Verify(content.searchCancel.exists, "Current account avatar is displayed in the search bar")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20397
  func test_onTheFolderWorkspaceISeeASharedFolderIconInTheHeaderWhenTheFolderIsShared() async throws {
    await executeSteps {
      Group("A shared folder has the shared folder icon") {
        OpenFolder(FolderTreeTestData.readOnlyFolder)
        On(FolderContentScreen.self) { content in
          Verify(content.sharedFolderIcon.exists, "Shared folder icon is displayed")
          Verify(content.folderIcon.exists == false, "Folder icon is not displayed")
        }
      }
      Group("A folder which is not shared has the folder icon") {
        OpenFolder(FolderTestData.emptyFolder)
        On(FolderContentScreen.self) { content in
          Verify(content.folderIcon.exists, "Folder icon is displayed")
          Verify(content.sharedFolderIcon.exists == false, "Shared folder icon is not displayed")
        }
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20398
  func test_onTheRootFoldersWorkspaceIDoNotSeeTheBackArrowAndTheFolderMenu() async throws {
    await executeSteps {
      SelectFilter(.folders)
      On(FoldersScreen.self, timeout: .networkCall) { folders in
        WaitFor(folders.title, timeout: .networkCall, "Title is 'Folders'")
        Verify(folders.backButton.exists == false, "Back arrow is not displayed")
        Verify(folders.menuButton.exists == false, "Folder menu is not displayed")
      }
      OpenFolder(FolderTreeTestData.tree)
      On(FolderContentScreen.self) { content in
        Verify(content.backButton.exists, "Back arrow is displayed")
        Verify(content.menuButton.exists, "Folder menu is displayed")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20399
  func test_onTheFolderWorkspaceISeeTheSubfoldersListedBeforeTheResources() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      On(FolderContentScreen.self) { content in
        WaitFor(content.folderRow(named: tree.alphaSubfolder.folderName), timeout: .networkCall)
        WaitFor(content.resourceRow(named: tree.betaResourceName), timeout: .networkCall)
        Verify(
          content.folderRow(named: tree.betaSubfolder.folderName)
            .isAbove(content.resourceRow(named: tree.alphaResourceName)),
          "Subfolders are listed before resources"
        )
        Verify(
          content.folderRow(named: tree.alphaSubfolder.folderName)
            .isAbove(content.folderRow(named: tree.betaSubfolder.folderName)),
          "Subfolders are sorted alphabetically"
        )
        Verify(
          content.resourceRow(named: tree.alphaResourceName)
            .isAbove(content.resourceRow(named: tree.betaResourceName)),
          "Resources are sorted alphabetically"
        )
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20400
  ///
  /// The truncation of a location too long to fit is visual only and is left to snapshot tests.
  func test_onTheFolderWorkspaceISeeTheDetailsOfASubfolderListItem() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      On(FolderContentScreen.self) { content in
        WaitFor(content.folderRow(named: tree.alphaSubfolder.folderName), timeout: .networkCall)
        Verify(
          content.folderRow(named: tree.alphaSubfolder.folderName, displays: "Root > \(tree.tree.folderName)"),
          "Subfolder location starts with the root folder"
        )
        Verify(
          content.folderRow(named: tree.alphaSubfolder.folderName, displays: "1"),
          "Subfolder displays the number of its items"
        )
        Verify(content.application.images["FolderIcon"].exists, "Subfolder has a folder icon")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20401
  /// https://passbolt.testrail.io/index.php?/cases/view/11939
  ///
  /// Covers the "is owner" and "can read" rows of the case - the "can update" row needs a folder shared with
  /// that permission, which the automation account does not have.
  func test_onTheFolderWorkspaceISeeTheCreateButtonAccordingToMyPermissionOnTheFolder() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      Group("I can create in a folder I own") {
        OpenFolder(tree.tree)
        On(FolderContentScreen.self) { content in
          WaitFor(content.folderRow(named: tree.alphaSubfolder.folderName), timeout: .networkCall)
          Verify(content.createButton.exists, "Create button is displayed")
          Verify(
            content.createButton.isAbove(content.firstFolderRow),
            "Create button is the first item of the list"
          )
        }
      }
      Group("I can not create in a folder I can only read") {
        OpenFolder(tree.readOnlyFolder)
        On(FolderContentScreen.self) { content in
          WaitFor(content.folderRow(named: tree.readOnlySubfolder.folderName), timeout: .networkCall)
          WaitFor(content.resourceRow(named: tree.readOnlyResourceName), timeout: .networkCall)
          Verify(content.createButton.exists == false, "Create button is not displayed")
          Verify(
            content.folderRow(named: tree.readOnlySubfolder.folderName)
              .isAbove(content.resourceRow(named: tree.readOnlyResourceName)),
            "Resources are listed below the folders"
          )
        }
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20402
  func test_onAnEmptyFolderWorkspaceISeeTheEmptyState() async throws {
    await executeSteps {
      OpenFolder(FolderTestData.emptyFolder)
      On(FolderContentScreen.self) { content in
        WaitFor(content.noResultsText, timeout: .networkCall, "'There are no results' message is displayed")
        Verify(content.emptyStateImage.exists, "Empty state picture is displayed")
        Verify(content.createButton.exists, "Create button is displayed in a folder I own")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20403
  /// https://passbolt.testrail.io/index.php?/cases/view/3169
  func test_onTheFolderWorkspaceICanOpenASubfolderAndNavigateBackLevelByLevel() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      OpenSubfolder(tree.alphaSubfolder)
      On(FolderContentScreen.self) { content in
        WaitFor(content.folderRow(named: tree.nestedSubfolder.folderName), timeout: .networkCall, "Subfolder content")
      }
      OpenSubfolder(tree.nestedSubfolder)
      On(FolderContentScreen.self) { content in
        WaitFor(content.resourceRow(named: tree.nestedResourceName), timeout: .networkCall, "Nested subfolder content")
        Tap(content.backButton, "Back to the subfolder")
        WaitFor(content.title(of: tree.alphaSubfolder.folderName), "Subfolder page is displayed")
        Tap(content.backButton, "Back to the first folder")
        WaitFor(content.title(of: tree.tree.folderName), "First folder page is displayed")
        WaitFor(content.folderRow(named: tree.alphaSubfolder.folderName), "First folder content is displayed")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20404
  func test_onTheFolderWorkspaceICanOpenAResourceContainedInTheFolder() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      On(FolderContentScreen.self) { content in
        WaitFor(content.resourceRow(named: tree.alphaResourceName), timeout: .networkCall)
        Tap(content.resourceRow(named: tree.alphaResourceName), "Open the resource")
      }
      On(ResourceDetailsScreen.self, timeout: .networkCall) { details in
        Verify(details.application.staticTexts[tree.alphaResourceName].exists, "Details of the resource")
        Tap(details.backButton, "Go back")
      }
      On(FolderContentScreen.self) { content in
        WaitFor(content.title(of: tree.tree.folderName), "Folder page is displayed")
        WaitFor(content.resourceRow(named: tree.alphaResourceName), "Folder content is displayed")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20405
  func test_onTheFolderWorkspaceICanOpenTheContextualMenuOfAResource() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      On(FolderContentScreen.self) { content in
        WaitFor(content.resourceMenuButton(named: tree.alphaResourceName), timeout: .networkCall)
        Tap(content.resourceMenuButton(named: tree.alphaResourceName), "Open the resource menu")
      }
      On(ResourceContextMenuScreen.self) { menu in
        Verify(menu.application.staticTexts[tree.alphaResourceName].exists, "Menu of the selected resource")
        Verify(menu.copyUsernameButton.exists, "Resource actions are listed")
        Tap(menu.closeButton, "Close the menu")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20407
  /// https://passbolt.testrail.io/index.php?/cases/view/20408
  ///
  /// The page boundary itself is not observable - the list renders lazily, so an item missing from the
  /// hierarchy may just be off the screen. The scenario checks that the folder opens with its first items
  /// and that scrolling down reaches the last item, which is beyond the first page.
  func test_onTheFolderWorkspaceICanLoadMoreContentByScrollingToTheBottom() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    let firstItemName: String = tree.largeFolderResourceName(1)
    let lastItemName: String = tree.largeFolderResourceName(tree.largeFolderItemCount)
    await executeSteps {
      OpenFolder(tree.largeFolder)
      On(FolderContentScreen.self) { content in
        WaitFor(content.resourceRow(named: firstItemName), timeout: .networkCall, "First page is displayed")
        ScrollUntilVisible(content.resourceRow(named: lastItemName), maxSwipeCount: 30, "Scroll to the last item")
        WaitFor(content.resourceRow(named: lastItemName), timeout: .networkCall, "Next page is appended")
        WaitForDisappearance(content.loadingIndicator, timeout: .networkCall, "Loading indicator is gone")
      }
    }
  }
}
