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

import Resources
import TestExtensions

@testable import Display
@testable import PassboltApp

// swift-format-ignore: AlwaysUseLowerCamelCase
final class ResourceDeleteAlertControllerTests: FeaturesTestCase {

  func test_deleteAction_failsWithMessage_whenDeleteFails() async throws {
    patch(
      \ResourceController.delete,
      with: alwaysThrow(MockIssue.error())
    )

    let messagesSubscription = SnackBarMessageEvent.subscribe()

    let tested: ResourceDeleteAlertController = try self.testedInstance(
      context: .init(
        resourceID: .mock_1
      )
    )

    guard let testedAction: AlertAction = tested.actions.last
    else { return XCTFail("Missing action") }

    testedAction.action()

    let message: SnackBarMessageEvent.Payload? = try await messagesSubscription.nextEvent()
    XCTAssertEqual(message, SnackBarMessageEvent.Payload.show(.error("generic.error")))
  }

  func test_deleteAction_succeedsWithMessage_whenDeleteSucceeds() async throws {
    patch(
      \ResourceController.delete,
      with: always(Void())
    )

    let messagesSubscription = SnackBarMessageEvent.subscribe()

    let tested: ResourceDeleteAlertController = try self.testedInstance(
      context: .init(
        resourceID: .mock_1
      )
    )

    guard let testedAction: AlertAction = tested.actions.last
    else { return XCTFail("Missing action") }

    testedAction.action()

    let message: SnackBarMessageEvent.Payload? = try await messagesSubscription.nextEvent()
    XCTAssertEqual(message, SnackBarMessageEvent.Payload.show(.info("resource.delete.succeeded")))
  }

  func test_message_warnsAboutRelyingParty_forPasskey() throws {
    let tested: ResourceDeleteAlertController = try self.testedInstance(
      context: .init(
        resourceID: .mock_1,
        passkeyRelyingPartyID: "github.com"
      )
    )

    XCTAssertEqual(
      tested.message?.string(),
      "This will permanently remove this passkey from your account. "
        + "github.com keeps trusting this passkey until it is removed there too."
    )
  }

  func test_message_warnsWithoutTheName_forPasskeyWithoutRelyingParty() throws {
    let tested: ResourceDeleteAlertController = try self.testedInstance(
      context: .init(
        resourceID: .mock_1,
        passkeyRelyingPartyID: ""
      )
    )

    XCTAssertEqual(tested.message, "resource.delete.passkey.message.unknown")
  }

  func test_message_warnsAboutEncryptedData_forPasskeyWithPRF() throws {
    let tested: ResourceDeleteAlertController = try self.testedInstance(
      context: .init(
        resourceID: .mock_1,
        passkeyRelyingPartyID: "github.com",
        passkeySupportsPRF: true
      )
    )

    XCTAssertEqual(
      tested.message?.string(),
      "This will permanently remove this passkey from your account. "
        + "github.com keeps trusting this passkey until it is removed there too. "
        + "Data github.com encrypted with this passkey may become permanently inaccessible."
    )
  }

  func test_message_warnsAboutEncryptedData_forPasskeyWithPRFWithoutRelyingParty() throws {
    let tested: ResourceDeleteAlertController = try self.testedInstance(
      context: .init(
        resourceID: .mock_1,
        passkeyRelyingPartyID: "",
        passkeySupportsPRF: true
      )
    )

    XCTAssertEqual(tested.message, "resource.delete.passkey.prf.message.unknown")
  }

  func test_message_isGeneric_forOtherResources() throws {
    let tested: ResourceDeleteAlertController = try self.testedInstance(
      context: .init(
        resourceID: .mock_1
      )
    )

    XCTAssertEqual(tested.message, "resource.delete.message")
  }
}
