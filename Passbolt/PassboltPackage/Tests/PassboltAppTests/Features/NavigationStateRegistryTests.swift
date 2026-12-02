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
import XCTest

@testable import Display

// swift-format-ignore: AlwaysUseLowerCamelCase
final class NavigationStateRegistryTests: FeaturesTestCase {

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    register(
      { $0.useLiveNavigationStateRegistry() },
      for: NavigationStateRegistry.self
    )
  }

  @MainActor func test_activeState_returnsState_whenSameStateIsActivatedAgain() throws {
    let testedInstance: NavigationStateRegistry = try self.testedInstance()
    let state: NavigationState = .init()

    testedInstance.setActive(state)
    testedInstance.setActive(state)

    XCTAssertTrue(testedInstance.activeState() === state)
  }

  @MainActor func test_activeState_returnsLastActivatedState_whenSwitchingBetweenStates() throws {
    let testedInstance: NavigationStateRegistry = try self.testedInstance()
    let firstState: NavigationState = .init()
    let secondState: NavigationState = .init()

    testedInstance.setActive(firstState)
    testedInstance.setActive(secondState)
    testedInstance.setActive(firstState)

    XCTAssertTrue(testedInstance.activeState() === firstState)
  }

  @MainActor func test_activeState_returnsActivatedState_whenItReusesIdentifierOfReleasedState() throws {
    let testedInstance: NavigationStateRegistry = try self.testedInstance()
    let releasedIdentifier: ObjectIdentifier
    do {
      let releasedState: NavigationState = .init()
      releasedIdentifier = ObjectIdentifier(releasedState)
      testedInstance.setActive(releasedState)
    }

    // address reuse is up to the allocator, allocated states are kept
    // alive so that each attempt gets a different address
    var allocatedStates: Array<NavigationState> = .init()
    var reusingState: NavigationState? = .none
    while reusingState == nil, allocatedStates.count < 1000 {
      let state: NavigationState = .init()
      if ObjectIdentifier(state) == releasedIdentifier {
        reusingState = state
      }
      else {
        allocatedStates.append(state)
      }
    }
    guard let reusingState: NavigationState = reusingState
    else { throw XCTSkip("Memory of the released navigation state was not reused") }

    testedInstance.setActive(reusingState)

    XCTAssertTrue(testedInstance.activeState() === reusingState)
  }
}
