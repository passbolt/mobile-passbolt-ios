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

import TestExtensions

@testable import PassboltResources

// swift-format-ignore: AlwaysUseLowerCamelCase
final class PermissionSnapshotRestrictionTests: FeaturesTestCase {

  private let confirmedUserID: User.ID = .init()
  private let removedUserID: User.ID = .init()
  private let memberID: User.ID = .init()
  private let groupID: UserGroup.ID = .init()
  private let removedGroupID: UserGroup.ID = .init()
  private let removedMemberID: User.ID = .init()

  func test_restricted_keepsTheUsersTheConfirmedSetNames() async throws {
    let restricted: PermissionSnapshot = self.snapshot()
      .restricted(to: [.user(id: self.confirmedUserID, permission: .read, permissionID: .none)])

    await verifyIf(restricted.user(self.confirmedUserID) != nil, isEqual: true)
  }

  func test_restricted_dropsAUserPickedAndThenRemoved() async throws {
    let restricted: PermissionSnapshot = self.snapshot()
      .restricted(to: [.user(id: self.confirmedUserID, permission: .read, permissionID: .none)])

    await verifyIf(restricted.user(self.removedUserID) == nil, isEqual: true)
  }

  func test_restricted_keepsTheMembersOfAConfirmedGroup() async throws {
    let restricted: PermissionSnapshot = self.snapshot()
      .restricted(to: [.userGroup(id: self.groupID, permission: .read, permissionID: .none)])

    await verifyIf(restricted.user(self.memberID) != nil, isEqual: true)
  }

  func test_restricted_dropsTheMembersOfAGroupLeftOut() async throws {
    let restricted: PermissionSnapshot = self.snapshot()
      .restricted(to: [.userGroup(id: self.groupID, permission: .read, permissionID: .none)])

    await verifyIf(restricted.user(self.removedMemberID) == nil, isEqual: true)
  }

  func test_restricted_describesNobody_forAGroupTheCaptureDoesNotDescribe() async throws {
    let restricted: PermissionSnapshot = self.snapshot()
      .restricted(to: [.userGroup(id: .init(), permission: .read, permissionID: .none)])

    await verifyIf(restricted.users.isEmpty, isEqual: true)
  }

  func test_restricted_keepsAUserNamedDirectlyAndThroughAGroup_once() async throws {
    let restricted: PermissionSnapshot = self.snapshot()
      .restricted(
        to: [
          .user(id: self.memberID, permission: .read, permissionID: .none),
          .userGroup(id: self.groupID, permission: .read, permissionID: .none),
        ]
      )

    await verifyIf(Array(restricted.users.keys), isEqual: [self.memberID])
  }

  func test_restricted_describesNobody_whenNothingIsConfirmed() async throws {
    let restricted: PermissionSnapshot = self.snapshot().restricted(to: .init())

    await verifyIf(restricted.users.isEmpty, isEqual: true)
  }

  private func snapshot() -> PermissionSnapshot {
    var users: OrderedDictionary<User.ID, PermissionSnapshotUser> = .init()
    for id: User.ID in [self.confirmedUserID, self.removedUserID, self.memberID, self.removedMemberID] {
      users[id] = PermissionSnapshotUser.mock(id: id)
    }
    return .init(
      permissions: .init(),
      users: users,
      groups: [
        self.groupID: .init(id: self.groupID, name: "Team", members: [self.memberID]),
        self.removedGroupID: .init(id: self.removedGroupID, name: "Others", members: [self.removedMemberID]),
      ],
      created: 0
    )
  }
}
