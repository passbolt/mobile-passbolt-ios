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

import SwiftUI
import TestExtensions
import XCTest

@testable import Display

// swift-format-ignore: AlwaysUseLowerCamelCase
final class NavigationRestorationTests: LoadableFeatureTestCase<NavigationRestoration>, @unchecked Sendable {

  override class func testedImplementationRegister(
    _ registry: inout FeaturesRegistry
  ) {
    registry.useLiveNavigationRestoration()
  }

  @MainActor func test_restore_doesNotRestore_whenSavedForDifferentAccount() async throws {
    let rootNavigation: RootNavigation = .placeholder
    use(rootNavigation)
    let testedInstance: NavigationRestoration = try self.testedInstance()
    let adaRoot: AnyNavigationItem = .init(id: NavigationToRootDestination.identifier) { EmptyView() }
    let authorizationRoot: AnyNavigationItem = .init(id: NavigationToRootDestination.identifier) { EmptyView() }

    rootNavigation.state.setRoot(adaRoot, withNavigationStack: false)
    try await testedInstance.saveCurrent(.mock_ada)
    rootNavigation.state.setRoot(authorizationRoot, withNavigationStack: false)

    let restored: Bool = try await testedInstance.restore(.mock_frances)

    XCTAssertFalse(restored)
    XCTAssertEqual(rootNavigation.state.currentRoot, authorizationRoot)
  }

  @MainActor func test_restore_discardsSavedRoot_whenSavedForDifferentAccount() async throws {
    let rootNavigation: RootNavigation = .placeholder
    use(rootNavigation)
    let testedInstance: NavigationRestoration = try self.testedInstance()
    let adaRoot: AnyNavigationItem = .init(id: NavigationToRootDestination.identifier) { EmptyView() }

    rootNavigation.state.setRoot(adaRoot, withNavigationStack: false)
    try await testedInstance.saveCurrent(.mock_ada)
    _ = try await testedInstance.restore(.mock_frances)

    let restored: Bool = try await testedInstance.restore(.mock_ada)

    XCTAssertFalse(restored)
  }

  @MainActor func test_restore_restoresSavedRoot_whenSavedForSameAccount() async throws {
    let rootNavigation: RootNavigation = .placeholder
    use(rootNavigation)
    let testedInstance: NavigationRestoration = try self.testedInstance()
    let adaRoot: AnyNavigationItem = .init(id: NavigationToRootDestination.identifier) { EmptyView() }
    let authorizationRoot: AnyNavigationItem = .init(id: NavigationToRootDestination.identifier) { EmptyView() }

    rootNavigation.state.setRoot(adaRoot, withNavigationStack: false)
    try await testedInstance.saveCurrent(.mock_ada)
    rootNavigation.state.setRoot(authorizationRoot, withNavigationStack: false)

    let restored: Bool = try await testedInstance.restore(.mock_ada)

    XCTAssertTrue(restored)
    XCTAssertEqual(rootNavigation.state.currentRoot, adaRoot)
  }

  @MainActor func test_restore_doesNotRestore_whenSavedAgainWithoutRoot() async throws {
    let rootNavigation: RootNavigation = .placeholder
    use(rootNavigation)
    let testedInstance: NavigationRestoration = try self.testedInstance()
    let adaRoot: AnyNavigationItem = .init(id: NavigationToRootDestination.identifier) { EmptyView() }

    rootNavigation.state.setRoot(adaRoot, withNavigationStack: false)
    try await testedInstance.saveCurrent(.mock_ada)
    rootNavigation.state.currentRoot = .none
    try await testedInstance.saveCurrent(.mock_ada)

    let restored: Bool = try await testedInstance.restore(.mock_ada)

    XCTAssertFalse(restored)
  }

  @MainActor func test_restore_doesNotRestore_afterDiscard() async throws {
    let rootNavigation: RootNavigation = .placeholder
    use(rootNavigation)
    let testedInstance: NavigationRestoration = try self.testedInstance()
    let adaRoot: AnyNavigationItem = .init(id: NavigationToRootDestination.identifier) { EmptyView() }

    rootNavigation.state.setRoot(adaRoot, withNavigationStack: false)
    try await testedInstance.saveCurrent(.mock_ada)
    testedInstance.discard()

    let restored: Bool = try await testedInstance.restore(.mock_ada)

    XCTAssertFalse(restored)
  }
}
