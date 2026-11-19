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

/// The autofill extension asks for a passkey by passing the sign in request to the list, and the list then
/// has to request only passkeys able to sign it - whatever base filter the presentation mode provides.
// swift-format-ignore: AlwaysUseLowerCamelCase
final class ResourcesListViewControllerPasskeyModeTests: FeaturesTestCase {

  private let assertion: PasskeyAssertionParameters = .init(
    relyingPartyID: "webauthn.io",
    clientDataHash: Data(repeating: 0xCD, count: 32),
    allowedCredentialIDs: [Data([0x01, 0x02])]
  )
  private let requestedFilter: CriticalState<ResourcesFilter?> = .init(.none)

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
    let requestedFilter: CriticalState<ResourcesFilter?> = self.requestedFilter
    patch(
      \ResourcesController.filteredResourcesList,
      with: { @Sendable (filter: ResourcesFilter) -> Array<ResourceListItemDSV> in
        requestedFilter.set(filter)
        return []
      }
    )
  }

  private func makeContext(
    passkeys: PasskeyListing?,
    createResource: (@Sendable () async throws -> Void)? = {}
  ) -> ResourcesListViewController.Context {
    .init(
      title: .raw("Resources"),
      titleIconName: .tag,
      baseFilter: .init(sorting: .nameAlphabetically),
      appModeContext: .init(
        onPresentationMenuTap: {},
        onAvatarTap: {},
        createResource: createResource,
        selectResource: { (_: Resource.ID) in },
        backAction: .none,
        passkeys: passkeys
      )
    )
  }

  func test_contentFilter_isLimitedToSigningPasskeys_forPasskeySignIn() async throws {
    let tested: ResourcesListViewController = try self.testedInstance(
      context: makeContext(passkeys: .signableOnly(self.assertion))
    )

    await tested.contentController.viewState.updateIfNeeded()

    XCTAssertEqual(requestedFilter.get(\.self)?.passkeys, .signableOnly(self.assertion))
  }

  func test_contentFilter_listsSigningPasskeysWithOtherResources_forPasswordOrPasskey() async throws {
    let tested: ResourcesListViewController = try self.testedInstance(
      context: makeContext(passkeys: .signableWithOtherResources(self.assertion))
    )

    await tested.contentController.viewState.updateIfNeeded()

    XCTAssertEqual(requestedFilter.get(\.self)?.passkeys, .signableWithOtherResources(self.assertion))
  }

  func test_contentFilter_isNotLimitedToPasskeys_withoutPasskeySignIn() async throws {
    let tested: ResourcesListViewController = try self.testedInstance(
      context: makeContext(passkeys: .none)
    )

    await tested.contentController.viewState.updateIfNeeded()

    XCTAssertNotNil(requestedFilter.get(\.self))
    XCTAssertNil(requestedFilter.get(\.self)?.passkeys)
  }

  @MainActor func test_createResourceAction_isNone_withoutCreateResource() throws {
    let tested: ResourcesListViewController = try self.testedInstance(
      context: makeContext(passkeys: .signableOnly(self.assertion), createResource: .none)
    )

    XCTAssertNil(tested.contentController.createResourceAction)
  }

  @MainActor func test_createResourceAction_isAvailable_withCreateResource() throws {
    let tested: ResourcesListViewController = try self.testedInstance(
      context: makeContext(passkeys: .none)
    )

    XCTAssertNotNil(tested.contentController.createResourceAction)
  }
}
