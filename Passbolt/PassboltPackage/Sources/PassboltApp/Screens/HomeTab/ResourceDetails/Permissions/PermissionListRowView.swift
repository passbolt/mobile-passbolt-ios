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
import UICommons

internal struct PermissionListRowView: View {

  private let item: PermissionListRowItem
  private let action: @MainActor () async throws -> Void

  internal init(
    _ item: PermissionListRowItem,
    action: @escaping @MainActor () async throws -> Void
  ) {
    self.item = item
    self.action = action
  }

  internal var body: some View {
    switch self.item {
    case .user(let details, let imageData):
      CommonListRow(
        contentAction: self.action,
        content: {
          HStack(spacing: 8) {
            AsyncUserAvatarView(imageLoad: imageData)
              .frame(
                width: 40,
                height: 40
              )

            ListRowTitleWithSubtitleView(
              title: DisplayableString(stringLiteral: details.title),
              subtitle: "\(details.username)"
            )
          }
          .opacity(details.isSuspended ? 0.6 : 1)
        },
        accessory: {
          HStack(spacing: 4) {
            ResourcePermissionTypeCompactView(
              permission: details.permission
            )
            DisclosureIndicatorImage()
          }
        }
      )
      .padding(
        top: 8,
        bottom: 8
      )
      .frame(height: 64)

    case .userGroup(let details):
      CommonListRow(
        contentAction: self.action,
        content: {
          HStack(spacing: 8) {
            UserGroupAvatarView()
              .frame(
                width: 40,
                height: 40
              )

            Text("\(details.name)")
              .text(
                font: .inter(
                  ofSize: 14,
                  weight: .semibold
                ),
                color: .passboltPrimaryText
              )
          }
        },
        accessory: {
          HStack(spacing: 4) {
            ResourcePermissionTypeCompactView(
              permission: details.permission
            )
            DisclosureIndicatorImage()
          }
        }
      )
      .padding(
        top: 8,
        bottom: 8
      )
      .frame(height: 64)
    }
  }
}

#if DEBUG

internal struct PermissionListRowView_Previews: PreviewProvider {

  internal static var previews: some View {
    VStack(spacing: 0) {
      PermissionListRowView(
        .user(
          details: .init(
            id: .init(),
            username: "ada@passbolt.com",
            firstName: "Ada",
            lastName: "Lovelace",
            fingerprint: "FINGERPRINT",
            avatarImageURL: "https://passbolt.com/image/ada.png",
            permission: .owner,
            isSuspended: false
          ),
          imageData: { .none }
        ),
        action: {}
      )

      PermissionListRowView(
        .user(
          details: .init(
            id: .init(),
            username: "betty@passbolt.com",
            firstName: "Betty",
            lastName: "Holberton",
            fingerprint: "FINGERPRINT",
            avatarImageURL: "https://passbolt.com/image/betty.png",
            permission: .read,
            isSuspended: true
          ),
          imageData: { .none }
        ),
        action: {}
      )

      PermissionListRowView(
        .userGroup(
          details: .init(
            id: .init(),
            name: "User group",
            permission: .write,
            members: []
          )
        ),
        action: {}
      )

      PermissionListRowView(
        .userGroup(
          details: .init(
            id: .init(),
            name: "A user group name long enough that it cannot fit on a single line and gets truncated",
            permission: .read,
            members: []
          )
        ),
        action: {}
      )
    }
  }
}
#endif

extension UserPermissionDetailsDSV {
  fileprivate var title: String {
    let nameTitle = "\(firstName) \(lastName)"
    let suspendedMark = isSuspended ? " (suspended)" : ""
    return nameTitle + suspendedMark
  }
}
