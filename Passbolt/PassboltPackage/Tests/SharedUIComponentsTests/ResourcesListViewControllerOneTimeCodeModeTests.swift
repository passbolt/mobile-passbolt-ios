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

import Accounts
import FeatureScopes
import Resources
import SessionData
import TestExtensions

@testable import Display
@testable import SharedUIComponents

/// The autofill extension asks for a one-time code by switching the list into one-time code mode, and the list then
/// has to request only TOTP resources - whatever base filter the presentation mode provides.
// swift-format-ignore: AlwaysUseLowerCamelCase
final class ResourcesListViewControllerOneTimeCodeModeTests: FeaturesTestCase {

  private let requestedOTPOnly: CriticalState<Bool?> = .init(.none)

  override func commonPrepare() async throws {
    try await super.commonPrepare()

    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default
      )
    )

    patch(
      \AccountDetails.avatarImage,
      with: always(Data?.none)
    )
    patch(
      \SessionData.lastUpdate,
      with: Variable<Timestamp>(initial: .init(rawValue: 0)).asAnyUpdatable()
    )
    patch(
      \SessionData.refreshProgress,
      with: Variable<Double?>(initial: .none).asAnyUpdatable()
    )
    let requestedOTPOnly: CriticalState<Bool?> = self.requestedOTPOnly
    patch(
      \ResourcesController.filteredResourcesList,
      with: { @Sendable (filter: ResourcesFilter) -> Array<ResourceListItemDSV> in
        requestedOTPOnly.set(filter.otpOnly)
        return []
      }
    )
  }

  private func makeContext(
    baseFilter: ResourcesFilter,
    oneTimeCodeMode: Bool
  ) -> ResourcesListViewController.Context {
    .init(
      title: .raw("Resources"),
      titleIconName: .tag,
      baseFilter: baseFilter,
      appModeContext: .init(
        onPresentationMenuTap: {},
        onAvatarTap: {},
        createResource: {},
        selectResource: { (_: Resource.ID) in },
        backAction: .none,
        oneTimeCodeMode: oneTimeCodeMode
      )
    )
  }

  func test_contentFilter_isOTPOnly_inOneTimeCodeMode() async throws {
    let tested: ResourcesListViewController = try self.testedInstance(
      context: makeContext(
        baseFilter: .init(sorting: .nameAlphabetically),
        oneTimeCodeMode: true
      )
    )

    await tested.contentController.viewState.updateIfNeeded()

    XCTAssertEqual(requestedOTPOnly.get(\.self), true)
  }

  func test_contentFilter_isNotOTPOnly_outsideOneTimeCodeMode() async throws {
    let tested: ResourcesListViewController = try self.testedInstance(
      context: makeContext(
        baseFilter: .init(sorting: .nameAlphabetically),
        oneTimeCodeMode: false
      )
    )

    await tested.contentController.viewState.updateIfNeeded()

    XCTAssertEqual(requestedOTPOnly.get(\.self), false)
  }

  func test_contentFilter_keepsBaseFilterOTPOnly_outsideOneTimeCodeMode() async throws {
    let tested: ResourcesListViewController = try self.testedInstance(
      context: makeContext(
        baseFilter: .init(
          sorting: .nameAlphabetically,
          otpOnly: true
        ),
        oneTimeCodeMode: false
      )
    )

    await tested.contentController.viewState.updateIfNeeded()

    XCTAssertEqual(requestedOTPOnly.get(\.self), true)
  }
}
