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

/// Rows of the folders explorer list, shared by the root (`FoldersScreen`) and a folder page (`FolderContentScreen`).
///
/// Every row carries the identifier `ResourceFolderContentView` derives from it: `folder_contents_folder_<name>`,
/// `folder_contents_resource_<name>`, `folder_contents_section_header_<title>`. Rows are matched among all
/// descendants, not only buttons - a row is a container, and its accessibility type is not part of the contract.
@MainActor
internal protocol FolderContentListing {

  var application: XCUIApplication { get }
}

extension FolderContentListing {

  /// The home list container, exposing the refresh state - see `WaitForRefreshToComplete`.
  internal var list: XCUIElement {
    self.application.scrollViews["home.list.collection.view"]
  }

  internal func folderRow(named folderName: String) -> XCUIElement {
    self.row(identifier: "folder_contents_folder_\(folderName)")
  }

  internal func resourceRow(named resourceName: String) -> XCUIElement {
    self.row(identifier: "folder_contents_resource_\(resourceName)")
  }

  /// The '3 dots' of a resource row, opening its contextual menu.
  internal func resourceMenuButton(named resourceName: String) -> XCUIElement {
    self.application
      .buttons
      .containing(
        NSPredicate(format: "identifier == %@ AND label == %@", "folder_contents_resource_\(resourceName)", "More")
      )
      .firstMatch
  }

  /// First folder row of the list, whichever folder it is.
  internal var firstFolderRow: XCUIElement {
    self.row(prefix: "folder_contents_folder_")
  }

  /// First resource row of the list, whichever resource it is.
  internal var firstResourceRow: XCUIElement {
    self.row(prefix: "folder_contents_resource_")
  }

  /// Header of the search section listing the items directly contained in the folder - `in "<folder name>":`.
  internal func directResultsHeader(folderName: String) -> XCUIElement {
    self.row(identifier: "folder_contents_section_header_in \"\(folderName)\":")
  }

  /// Header of the search section listing the items found in the subfolders - `in subfolders:`.
  internal var nestedResultsHeader: XCUIElement {
    self.row(identifier: "folder_contents_section_header_in subfolders:")
  }

  /// Separator between the direct and the nested search sections.
  internal var resultsDivider: XCUIElement {
    self.row(identifier: "folder_contents_divider_direct_nested")
  }

  internal var anySectionHeader: XCUIElement {
    self.row(prefix: "folder_contents_section_header_")
  }

  internal var loadingIndicator: XCUIElement {
    self.row(identifier: "folder_contents_loading_indicator")
  }

  internal var emptyStateImage: XCUIElement {
    self.application.images["EmptyState"]
  }

  /// Whether the row of a folder displays the given text - its location or its item count.
  internal func folderRow(named folderName: String, displays text: String) -> Bool {
    self.row(identifier: "folder_contents_folder_\(folderName)", displays: text)
  }

  /// Item count displayed on the row of a folder, `nil` when the row is missing or displays no count.
  ///
  /// The count is the only text of the row made of digits alone - read from the merged label of the row
  /// (`<name>, <location>, <count>`) or from its separate text elements.
  internal func folderItemCount(named folderName: String) -> Int? {
    let rowElements: XCUIElementQuery = self.application
      .descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == %@", "folder_contents_folder_\(folderName)"))
    let labels: Array<String> =
      rowElements.allElementsBoundByIndex.map(\.label)
      + rowElements.firstMatch.descendants(matching: .staticText).allElementsBoundByIndex.map(\.label)
    return
      labels
      .flatMap { (label: String) -> Array<Substring> in label.split(separator: ",") }
      .compactMap { (text: Substring) -> Int? in Int(text.trimmingCharacters(in: .whitespaces)) }
      .last
  }

  /// SwiftUI either merges the texts of a row into the label of its container, or exposes them as separate
  /// elements which may inherit the identifier of the row - all of these are accepted.
  private func row(identifier: String, displays text: String) -> Bool {
    let rowElements: XCUIElementQuery = self.application
      .descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == %@", identifier))
    let textPredicate: NSPredicate = .init(format: "label CONTAINS %@", text)
    return rowElements.matching(textPredicate).firstMatch.exists
      || rowElements.firstMatch.descendants(matching: .any).matching(textPredicate).firstMatch.exists
  }

  private func row(identifier: String) -> XCUIElement {
    self.application
      .descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == %@", identifier))
      .firstMatch
  }

  private func row(prefix: String) -> XCUIElement {
    self.application
      .descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
      .firstMatch
  }
}
