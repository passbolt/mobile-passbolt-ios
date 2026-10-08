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

import CommonModels
import Commons
import SwiftUI

// MARK: - Row Data Model
private enum ResourceTagsListRowData: DynamicListItem {

  case tag(ResourceTagListItemDSV)
  case loadingIndicator

  fileprivate var id: String {
    switch self {
    case .tag(let tag):
      return "tag_\(tag.id.rawValue.rawValue.uuidString)"
    case .loadingIndicator:
      return "loading"
    }
  }

  fileprivate var estimatedHeight: CGFloat {
    switch self {
    case .tag:
      return 64
    case .loadingIndicator:
      return 44
    }
  }

  fileprivate var accessibilityIdentifier: String? {
    switch self {
    case .tag(let tag):
      return "tags_list_tag_\(tag.slug.rawValue)"
    case .loadingIndicator:
      return "tags_list_loading_indicator"
    }
  }
}

extension ResourceTagsListRowData: Hashable {

  fileprivate static func == (lhs: ResourceTagsListRowData, rhs: ResourceTagsListRowData) -> Bool {
    lhs.id == rhs.id
  }

  fileprivate func hash(into hasher: inout Hasher) {
    hasher.combine(id)
  }
}

public struct ResourceTagsListView: View {

  private let tags: Array<ResourceTagListItemDSV>
  private let hasMoreData: Bool
  private let isLoadingMore: Bool
  private let contentResetToken: Int
  private let refreshAction: @Sendable () async -> Void
  private let refreshSource: AnyUpdatable<Double?>?
  private let loadMoreAction: @Sendable () async -> Void
  private let createAction: (@Sendable () async throws -> Void)?
  private let tagTapAction: (ResourceTag.ID) async throws -> Void

  public init(
    tags: Array<ResourceTagListItemDSV>,
    hasMoreData: Bool,
    isLoadingMore: Bool,
    contentResetToken: Int = 0,
    refreshAction: @escaping @Sendable () async -> Void,
    refreshSource: AnyUpdatable<Double?>? = nil,
    loadMoreAction: @escaping @Sendable () async -> Void,
    createAction: (@Sendable () async throws -> Void)?,
    tagTapAction: @escaping (ResourceTag.ID) async throws -> Void
  ) {
    self.tags = tags
    self.hasMoreData = hasMoreData
    self.isLoadingMore = isLoadingMore
    self.contentResetToken = contentResetToken
    self.refreshAction = refreshAction
    self.refreshSource = refreshSource
    self.loadMoreAction = loadMoreAction
    self.createAction = createAction
    self.tagTapAction = tagTapAction
  }

  public var body: some View {
    let rowData: Array<ResourceTagsListRowData> = self.rowData
    DynamicList(
      items: rowData,
      hasMoreData: hasMoreData,
      isLoadingMore: isLoadingMore,
      onLoadMore: loadMoreAction,
      refreshAction: refreshAction,
      refreshSource: refreshSource,
      contentResetToken: contentResetToken,
      content: { viewForRow($0) }
    )
    .background {
      if rowData.hasTags == false {
        EmptyListView()
      }
    }
  }

  private var rowData: Array<ResourceTagsListRowData> {
    var rows: Array<ResourceTagsListRowData> = []

    for tag in self.tags {
      rows.append(.tag(tag))
    }

    if self.isLoadingMore {
      rows.append(.loadingIndicator)
    }

    return rows
  }

  @ViewBuilder
  private func viewForRow(_ row: ResourceTagsListRowData) -> some View {
    switch row {
    case .tag(let tag):
      ResourceTagListItemView(
        name: tag.slug.rawValue,
        shared: tag.shared,
        contentCount: tag.contentCount,
        action: {
          try await self.tagTapAction(tag.id)
        }
      )
      .frame(height: row.estimatedHeight)

    case .loadingIndicator:
      HStack {
        Spacer()
        SwiftUI.ProgressView()
        Spacer()
      }
      .frame(height: row.estimatedHeight)
      .padding()
    }
  }
}

extension Array where Element == ResourceTagsListRowData {

  fileprivate var hasTags: Bool {
    self.contains { row in
      switch row {
      case .tag:
        return true
      case .loadingIndicator:
        return false
      }
    }
  }
}
