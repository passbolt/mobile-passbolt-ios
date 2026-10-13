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

/// Folders and resources prepared on the automation account for the folders explorer scenarios. Names are distinct enough to be used as search queries.
internal enum FolderTreeTestData {

  /// Root level folder owned by the automation account and not shared with anyone else:
  ///
  ///     E2E Folders Tree
  ///     ├── E2E Alpha Subfolder
  ///     │   └── E2E Nested Subfolder
  ///     │       └── E2E Nested Resource
  ///     ├── E2E Beta Subfolder
  ///     ├── E2E Alpha Resource
  ///     └── E2E Beta Resource
  internal static let tree: FolderTestData = .init(folderName: "E2E Folders Tree")
  internal static let alphaSubfolder: FolderTestData = .init(folderName: "E2E Alpha Subfolder")
  internal static let betaSubfolder: FolderTestData = .init(folderName: "E2E Beta Subfolder")
  internal static let nestedSubfolder: FolderTestData = .init(folderName: "E2E Nested Subfolder")
  internal static let alphaResourceName: String = "E2E Alpha Resource"
  internal static let betaResourceName: String = "E2E Beta Resource"
  internal static let nestedResourceName: String = "E2E Nested Resource"
  /// Items seeded directly in `tree` - two subfolders and two resources. The actual count can only be higher:
  /// a creation scenario which fails before its cleanup leaves its resource in `tree`.
  internal static let treeSeededItemCount: Int = 4

  /// Query matching items both directly in `tree` and in its subfolders.
  internal static let queryMatchingEverywhere: String = "E2E"
  /// Query matching only items directly contained in `tree`.
  internal static let queryMatchingDirectContent: String = "Beta"
  /// Query matching only items contained in the subfolders of `tree`.
  internal static let queryMatchingNestedContent: String = "Nested"

  /// Root level folder owned by the secondary account and shared with the automation account with the
  /// "can read" permission - which makes it a shared folder as well:
  ///
  ///     E2E Read Only Folder
  ///     ├── E2E Read Only Subfolder
  ///     └── E2E Read Only Resource
  internal static let readOnlyFolder: FolderTestData = .init(folderName: "E2E Read Only Folder")
  internal static let readOnlySubfolder: FolderTestData = .init(folderName: "E2E Read Only Subfolder")
  internal static let readOnlyResourceName: String = "E2E Read Only Resource"

  /// Root level folder owned by the automation account, holding more items than a single page (50) of the list:
  /// resources named "E2E Large Item 01" up to "E2E Large Item 55".
  internal static let largeFolder: FolderTestData = .init(folderName: "E2E Large Folder")
  internal static let largeFolderItemCount: Int = 55

  internal static func largeFolderResourceName(_ index: Int) -> String {
    String(format: "E2E Large Item %02d", index)
  }
}
