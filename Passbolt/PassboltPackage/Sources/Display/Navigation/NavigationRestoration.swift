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

import Features

public struct NavigationRestoration: Sendable {

  /// Remember currently displayed navigation as belonging
  /// to the given account, replacing anything remembered before.
  public var saveCurrent: @Sendable (Account) async throws -> Void
  /// Restore navigation remembered for the given account.
  /// Returns false if there was nothing to restore.
  public var restore: @Sendable (Account) async throws -> Bool
  /// Forget remembered navigation, if any.
  public var discard: @Sendable () -> Void
}

extension NavigationRestoration: LoadableFeature {

  public static var placeholder: Self {
    .init(
      saveCurrent: unimplemented1(),
      restore: unimplemented1(),
      discard: unimplemented0()
    )
  }

  @MainActor fileprivate static func load(
    features: Features
  ) throws -> Self {
    let rootNavigation: RootNavigation = try features.instance()
    // saved root holds features and state of the account
    // it was created for, it can't be restored for other account
    let restorationPoint: CriticalState<(account: Account, item: AnyNavigationItem, useNavigationStack: Bool)?> =
      .init(.none)

    return .init(
      saveCurrent: { [rootNavigation] (account: Account) in
        await MainActor.run {
          if let currentRoot: AnyNavigationItem = rootNavigation.state.currentRoot {
            restorationPoint.set((account, currentRoot, rootNavigation.state.useNavigationStack))
          }
          else {
            restorationPoint.set(.none)
          }
        }
      },
      restore: { [rootNavigation] (account: Account) -> Bool in
        guard
          let saved: (account: Account, item: AnyNavigationItem, useNavigationStack: Bool) =
            restorationPoint.exchange(with: .none),
          saved.account == account
        else { return false }
        await MainActor.run {
          rootNavigation.state.setRoot(saved.item, withNavigationStack: saved.useNavigationStack)
        }
        return true
      },
      discard: {
        restorationPoint.set(.none)
      }
    )
  }
}

extension FeaturesRegistry {

  internal mutating func useLiveNavigationRestoration() {
    self.use(
      .lazyLoaded(
        NavigationRestoration.self,
        load: { try NavigationRestoration.load(features: $0) }
      )
    )
  }
}
