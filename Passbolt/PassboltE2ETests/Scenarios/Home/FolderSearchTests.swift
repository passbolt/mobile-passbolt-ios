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

/// Scenarios covering the search on a folder page: the results are split into the items directly contained in
/// the folder and the items found in its subfolders. They rely on the folders described in `FolderTreeTestData`.
@MainActor
final internal class FolderSearchTests: UITestCase {

  /// https://passbolt.testrail.io/index.php?/cases/view/20409
  /// https://passbolt.testrail.io/index.php?/cases/view/3173
  /// https://passbolt.testrail.io/index.php?/cases/view/3174
  func test_onTheFolderWorkspaceTheSearchResultsAreGroupedByTheirLocation() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      On(FolderContentScreen.self) { content in
        TypeText(tree.queryMatchingEverywhere, into: content.searchField, "Search in the folder and its subfolders")
        WaitFor(
          content.directResultsHeader(folderName: tree.tree.folderName),
          timeout: .networkCall,
          "Section of the items directly contained in the folder"
        )
        WaitFor(content.folderRow(named: tree.alphaSubfolder.folderName), "Direct subfolder is listed")
        WaitFor(content.resourceRow(named: tree.alphaResourceName), "Direct resource is listed")
        Verify(
          content.directResultsHeader(folderName: tree.tree.folderName)
            .isAbove(content.folderRow(named: tree.alphaSubfolder.folderName)),
          "Direct items are listed below their section title"
        )
        Verify(
          content.folderRow(named: tree.betaSubfolder.folderName)
            .isAbove(content.resourceRow(named: tree.alphaResourceName)),
          "Folders of the section are listed before its resources"
        )
        // The nested section may start below the fold on small devices.
        ScrollUntilVisible(content.resourceRow(named: tree.nestedResourceName), "Scroll to the nested results")
        Verify(content.resultsDivider.exists, "Separator between the sections")
        Verify(content.nestedResultsHeader.exists, "Section of the items found in the subfolders")
        Verify(
          content.nestedResultsHeader.isAbove(content.folderRow(named: tree.nestedSubfolder.folderName)),
          "Nested items are listed below their section title"
        )
        Verify(
          content.folderRow(named: tree.nestedSubfolder.folderName)
            .isAbove(content.resourceRow(named: tree.nestedResourceName)),
          "Folders of the nested section are listed before its resources"
        )
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20410
  /// https://passbolt.testrail.io/index.php?/cases/view/3171
  /// https://passbolt.testrail.io/index.php?/cases/view/3172
  /// https://passbolt.testrail.io/index.php?/cases/view/3175
  func test_onTheFolderWorkspaceIOnlySeeTheSearchSectionsThatHaveResults() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      Group("A query matching only the direct content") {
        On(FolderContentScreen.self) { content in
          TypeText(tree.queryMatchingDirectContent, into: content.searchField, "Search for the direct content")
          WaitFor(content.directResultsHeader(folderName: tree.tree.folderName), timeout: .networkCall)
          WaitFor(content.folderRow(named: tree.betaSubfolder.folderName), "Matching folder is listed")
          WaitFor(content.resourceRow(named: tree.betaResourceName), "Matching resource is listed")
          Verify(content.nestedResultsHeader.exists == false, "No 'in subfolders:' section")
        }
      }
      Group("A query matching only the content of the subfolders") {
        On(FolderContentScreen.self) { content in
          TypeText(tree.queryMatchingNestedContent, into: content.searchField, "Search for the nested content")
          WaitFor(content.nestedResultsHeader, timeout: .networkCall)
          WaitFor(content.folderRow(named: tree.nestedSubfolder.folderName), "Matching folder is listed")
          WaitFor(content.resourceRow(named: tree.nestedResourceName), "Matching resource is listed")
          Verify(
            content.directResultsHeader(folderName: tree.tree.folderName).exists == false,
            "No section of the direct content"
          )
          Verify(content.resultsDivider.exists == false, "No separator without a second section")
        }
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20411
  func test_onTheFolderWorkspaceASearchWithoutResultShowsTheEmptyState() async throws {
    let unmatchableQuery: String = "NoSuchItem".withRandomSuffix()
    await executeSteps {
      OpenFolder(FolderTreeTestData.tree)
      On(FolderContentScreen.self) { content in
        TypeText(unmatchableQuery, into: content.searchField, "Search for a name no item has")
        WaitFor(content.noResultsText, timeout: .networkCall, "'There are no results' message is displayed")
        Verify(content.emptyStateImage.exists, "Empty state picture is displayed")
        Verify(content.anySectionHeader.exists == false, "No search section title")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20412
  /// https://passbolt.testrail.io/index.php?/cases/view/3170
  /// https://passbolt.testrail.io/index.php?/cases/view/3177
  func test_onTheFolderWorkspaceICanOpenASubfolderFoundInTheSubfoldersSection() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      On(FolderContentScreen.self) { content in
        TypeText(tree.queryMatchingNestedContent, into: content.searchField, "Search for the nested content")
        WaitFor(content.nestedResultsHeader, timeout: .networkCall)
        Tap(content.folderRow(named: tree.nestedSubfolder.folderName), "Open the folder found in a subfolder")
        WaitFor(content.title(of: tree.nestedSubfolder.folderName), timeout: .networkCall, "Folder page")
        WaitFor(content.resourceRow(named: tree.nestedResourceName), timeout: .networkCall, "Folder content")
        Tap(content.backButton, "Go back")
        WaitFor(content.title(of: tree.tree.folderName), "Back on the searched folder")
        WaitFor(content.nestedResultsHeader, "Search results are still displayed")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20413
  /// https://passbolt.testrail.io/index.php?/cases/view/3178
  func test_onTheFolderWorkspaceClearingTheSearchRestoresTheContentOfTheFolder() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    await executeSteps {
      OpenFolder(tree.tree)
      On(FolderContentScreen.self) { content in
        TypeText(tree.queryMatchingEverywhere, into: content.searchField, "Search in the folder")
        WaitFor(content.directResultsHeader(folderName: tree.tree.folderName), timeout: .networkCall)
      }
      ClearSearchField()
      On(FolderContentScreen.self) { content in
        WaitForDisappearance(content.anySectionHeader, "Search section titles are gone")
        Verify(content.searchField.hasKeyboardFocus == false, "Search bar is not focused")
        Verify(content.resourceRow(named: tree.nestedResourceName).exists == false, "Nested content is not listed")
        WaitFor(content.folderRow(named: tree.alphaSubfolder.folderName), "Direct content is listed again")
        Verify(content.createButton.isHittable, "List is scrolled back to the top")
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/20414
  ///
  /// The created resource is deleted at the end so repeated runs keep the folder tree unchanged.
  func test_onTheFolderWorkspaceICanStillCreateAnItemWhileSearching() async throws {
    let tree: FolderTreeTestData.Type = FolderTreeTestData.self
    let resourceName: String = "iOSFolderSearchCreateTest".withDateSuffix().withRandomSuffix()
    await executeSteps {
      OpenFolder(tree.tree)
      On(FolderContentScreen.self) { content in
        TypeText(tree.queryMatchingEverywhere, into: content.searchField, "Search in the folder")
        WaitFor(content.directResultsHeader(folderName: tree.tree.folderName), timeout: .networkCall)
        Verify(content.createButton.exists, "Create button is still displayed")
        Verify(
          content.createButton.isAbove(content.directResultsHeader(folderName: tree.tree.folderName)),
          "Create button is the first item of the list"
        )
      }
      CreateResourceInFolder(resourceName: resourceName)
      Group("The resource is created in the searched folder") {
        On(FolderContentScreen.self, timeout: .longNetworkCall) { content in
          WaitFor(content.title(of: tree.tree.folderName), timeout: .longNetworkCall, "Back on the folder page")
        }
        ClearSearchField()
        On(FolderContentScreen.self) { content in
          WaitFor(
            content.folderRow(named: tree.alphaSubfolder.folderName),
            timeout: .longNetworkCall,
            "Content of the folder is listed again"
          )
          // The folder holds enough items to push the created resource below the fold.
          ScrollUntilVisible(content.resourceRow(named: resourceName), "Scroll to the created resource")
          WaitFor(content.resourceRow(named: resourceName), "Created resource is listed")
        }
      }
      Group("Delete the created resource") {
        DeleteResource(resourceName: resourceName)
      }
    }
  }
}
