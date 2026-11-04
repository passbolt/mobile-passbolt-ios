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
import Combine
import FeatureScopes
import NetworkOperations
import TestExtensions

@testable import Display
@testable import SharedUIComponents

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverUseImplicitlyUnwrappedOptionals
final class DUOAuthorizationViewControllerTests: FeaturesTestCase {

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    patch(
      \Session.currentAccount,
      with: { .mock_ada }
    )
    patch(
      \Session.authorizeMFA,
      with: always(Void())
    )
    patch(
      \DUOAuthorizationPromptNetworkOperation.execute,
      with: always(
        DUOAuthorizationPromptNetworkOperationResult(
          authorizationURL: .init(string: "https://passbolt.dev/duo?state=mock")
            ?? URL(fileURLWithPath: "/"),
          stateID: "mock"
        )
      )
    )
  }

  // server issues only a session bound MFA token for Duo (no remember support
  // on the mobile Duo endpoints), storing it locally would keep a useless token
  func test_requestAuthorization_doesNotRememberDevice() async throws {
    let rememberDeviceValue: CriticalState<Bool?> = .init(.none)
    patch(
      \Session.authorizeMFA,
      with: { (method: SessionMFAAuthorizationMethod) in
        if case .duo(_, _, _, _, let rememberDevice) = method {
          rememberDeviceValue.set(rememberDevice)
        }
      }
    )

    let tested: DUOAuthorizationViewController = try self.testedInstance(
      context: ()
    )

    await self.completeAuthorization(tested)

    XCTAssertEqual(rememberDeviceValue.get(), false)
  }

  /// Runs the Duo authorization, delivering tokens as soon as the web request is presented.
  /// Uses Combine because it is the only observation point of `ViewStateSource`.
  private func completeAuthorization(
    _ tested: DUOAuthorizationViewController
  ) async {
    let presented: XCTestExpectation = self.expectation(description: "Duo request presented")
    let subscription: AnyCancellable =
      tested.viewState
      .updatesPublisher
      .compactMap { (state: DUOAuthorizationViewController.ViewState) -> DUOWebAuthorizationRequest? in
        state.request
      }
      .first()
      .sink { (_: DUOWebAuthorizationRequest) in
        presented.fulfill()
      }

    let authorization: Task<Void, Never> = .init { @MainActor in
      await tested.requestAuthorization()
    }
    await self.fulfillment(of: [presented], timeout: 1.0)
    tested.handleAuthorization(
      duoCode: "code",
      duoToken: "duo-token",
      passboltToken: "passbolt-token"
    )
    await authorization.value
    subscription.cancel()
  }
}
