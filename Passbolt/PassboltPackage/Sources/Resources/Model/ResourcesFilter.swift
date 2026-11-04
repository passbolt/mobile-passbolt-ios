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

public struct ResourcesFilter {

  public var sorting: ResourcesSorting
  public var text: String
  public var favoriteOnly: Bool
  public var otpOnly: Bool
  /// Limits resources to passkeys able to sign the assertion, none lists resources of any type.
  public var passkeyAssertion: PasskeyAssertionParameters?
  public var permissions: OrderedSet<Permission>
  public var tags: Set<ResourceTag.ID>
  public var userGroups: Set<UserGroup.ID>
  public var folders: ResourcesFolderFilter?
  public var expiredOnly: Bool
  public var limit: Int?
  public var offset: Int

  public init(
    sorting: ResourcesSorting,
    text: String = .init(),
    favoriteOnly: Bool = false,
    otpOnly: Bool = false,
    passkeyAssertion: PasskeyAssertionParameters? = .none,
    permissions: OrderedSet<Permission> = .init(),
    tags: Set<ResourceTag.ID> = .init(),
    userGroups: Set<UserGroup.ID> = .init(),
    folders: ResourcesFolderFilter? = .none,
    expiredOnly: Bool = false,
    limit: Int? = .none,
    offset: Int = 0
  ) {
    self.sorting = sorting
    self.text = text
    self.favoriteOnly = favoriteOnly
    self.otpOnly = otpOnly
    self.passkeyAssertion = passkeyAssertion
    self.permissions = permissions
    self.tags = tags
    self.userGroups = userGroups
    self.folders = folders
    self.expiredOnly = expiredOnly
    self.limit = limit
    self.offset = offset
  }
}

extension ResourcesFilter: Hashable {}
extension ResourcesFilter: Sendable {}

extension HomePresentationMode {

  public var baseFilter: ResourcesFilter {
    switch self {
    case .plainResourcesList:
      return .init(sorting: .nameAlphabetically)
    case .favoriteResourcesList:
      return .init(sorting: .modifiedRecently, favoriteOnly: true)
    case .modifiedResourcesList:
      return .init(sorting: .modifiedRecently)
    case .sharedResourcesList:
      return .init(sorting: .modifiedRecently, permissions: [.read, .write])
    case .ownedResourcesList:
      return .init(sorting: .modifiedRecently, permissions: [.owner])
    case .expiredResourcesList:
      return .init(sorting: .expiryDate, expiredOnly: true)
    default:
      return .init(sorting: .nameAlphabetically)
    }
  }
}
