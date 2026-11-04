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

@testable import Display
@testable import PassboltExtension

// swift-format-ignore: AlwaysUseLowerCamelCase
final class PickedCredentialViewControllerTests: FeaturesTestCase {

  private let completedCode: CriticalState<String?> = .init(.none)
  private let homeContext: CriticalState<SessionScope.Context?> = .init(.none)

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default
      )
    )
    let completedCode: CriticalState<String?> = self.completedCode
    patch(
      \AutofillExtensionContext.request,
      with: always(
        .picked(
          .oneTimeCode,
          CredentialRecordIdentifier(accountID: Account.mock_ada.localID, resourceID: .mock_3)
        )
      )
    )
    patch(
      \AutofillExtensionContext.completeWithOneTimeCode,
      with: { (code: String) in
        completedCode.set(code)
      }
    )
    patch(
      \TOTPCodeGenerator.prepare,
      with: always(
        always(
          TOTPValue(
            resourceID: .mock_3,
            otp: "123456",
            timeLeft: 3,
            period: 30
          )
        )
      )
    )
    patch(
      \ResourceController.fetchSecretIfNeeded,
      with: always(.null)
    )
    let homeContext: CriticalState<SessionScope.Context?> = self.homeContext
    patch(
      \NavigationToHome.mockPerform,
      with: { (_: Bool, context: SessionScope.Context) async throws -> Void in
        homeContext.set(context)
      }
    )
  }

  func test_activate_completesWithPickedResource_withoutShowingList() async throws {
    patch(
      \ResourceController.state,
      with: Constant(Resource.mock_totp).asAnyUpdatable()
    )

    let tested: PickedCredentialViewController = try self.testedInstance(context: .mock_3)
    await tested.activate()

    XCTAssertEqual(self.completedCode.get(\.self), "123456")
    XCTAssertNil(self.homeContext.get(\.self))
  }

  func test_activate_showsList_whenPickedResourceIsNotAccessible() async throws {
    patch(
      \ResourceController.state,
      with: Constant(MockIssue.error()).asAnyUpdatable()
    )

    let tested: PickedCredentialViewController = try self.testedInstance(context: .mock_3)
    await tested.activate()

    XCTAssertNil(self.completedCode.get(\.self))
    XCTAssertEqual(self.homeContext.get(\.self)?.account, Account.mock_ada)
  }

  func test_activate_completesOnce_whenActivatedAgain() async throws {
    patch(
      \ResourceController.state,
      with: Constant(Resource.mock_totp).asAnyUpdatable()
    )
    let completions: CriticalState<Int> = .init(0)
    patch(
      \AutofillExtensionContext.completeWithOneTimeCode,
      with: { (_: String) in
        completions.access { (count: inout Int) in
          count += 1
        }
      }
    )

    let tested: PickedCredentialViewController = try self.testedInstance(context: .mock_3)
    await tested.activate()
    await tested.activate()

    XCTAssertEqual(completions.get(\.self), 1)
  }

  func test_activate_completes_whenActivatedAgainAfterCancellation() async throws {
    patch(
      \ResourceController.state,
      with: Constant(Resource.mock_totp).asAnyUpdatable()
    )
    let fetches: CriticalState<Int> = .init(0)
    patch(
      \ResourceController.fetchSecretIfNeeded,
      with: { (_: Bool) async throws -> JSON in
        let fetch: Int = fetches.access { (count: inout Int) -> Int in
          count += 1
          return count
        }
        if fetch == 1 {
          throw CancellationError()
        }
        else {
          return .null
        }
      }
    )

    let tested: PickedCredentialViewController = try self.testedInstance(context: .mock_3)
    await tested.activate()

    XCTAssertNil(self.completedCode.get(\.self))
    XCTAssertNil(self.homeContext.get(\.self))

    await tested.activate()

    XCTAssertEqual(self.completedCode.get(\.self), "123456")
    XCTAssertNil(self.homeContext.get(\.self))
  }

  func test_closeExtension_cancelsAutofillRequest() async throws {
    let cancellations: CriticalState<Int> = .init(0)
    patch(
      \AutofillExtensionContext.cancelAndCloseExtension,
      with: { () -> Void in
        cancellations.access { (count: inout Int) in
          count += 1
        }
      }
    )

    let tested: PickedCredentialViewController = try self.testedInstance(context: .mock_3)
    tested.closeExtension()

    XCTAssertEqual(cancellations.get(\.self), 1)
  }
}
