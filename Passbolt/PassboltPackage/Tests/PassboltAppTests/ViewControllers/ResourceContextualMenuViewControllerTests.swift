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

import OSFeatures
import Resources
import TestExtensions

@testable import Display
@testable import PassboltApp

// swift-format-ignore: AlwaysUseLowerCamelCase
final class ResourceContextualMenuViewControllerTests: FeaturesTestCase {

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default
      )
    )
    set(
      ResourceScope.self,
      context: .mock_1
    )
    usePlaceholder(for: OSLinkOpener.self)
    usePlaceholder(for: OSPasteboard.self)
  }

  func test_accessMenu_offersURIActions_forPasskeyURIOfRelyingParty() async throws {
    self.useResource(passkey(uri: "https://login.webauthn.io"))

    let tested: ResourceContextualMenuViewController = try self.testedInstance(context: .init())
    let state: ResourceContextualMenuViewController.ViewState = await tested.viewState.current

    XCTAssertTrue(state.accessMenuItems.contains(.openURI))
    XCTAssertTrue(state.accessMenuItems.contains(.copyURI))
  }

  func test_accessMenu_offersURIActions_forPasskeyURIOutsideRelyingParty() async throws {
    self.useResource(passkey(uri: "https://accounts.example.com/login"))

    let tested: ResourceContextualMenuViewController = try self.testedInstance(context: .init())
    let state: ResourceContextualMenuViewController.ViewState = await tested.viewState.current

    XCTAssertTrue(state.accessMenuItems.contains(.openURI))
    XCTAssertTrue(state.accessMenuItems.contains(.copyURI))
  }

  private func useResource(
    _ resource: Resource
  ) {
    patch(
      \ResourceController.state,
      with: Constant(resource).asAnyUpdatable()
    )
  }
}

private func passkey(
  uri: String
) -> Resource {
  var resource: Resource = .init(id: .mock_1, type: .init(id: .mock_1, slug: .v5Passkey))
  resource.meta.name = .string("webauthn.io")
  resource.meta.username = .string("alice")
  resource.meta.passkey.rp_id = .string("webauthn.io")
  resource[keyPath: \.meta.uris] = .array([.string(uri)])
  return resource
}
