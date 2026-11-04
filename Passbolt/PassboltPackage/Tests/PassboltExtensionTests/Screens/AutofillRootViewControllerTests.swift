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
final class AutofillRootViewControllerTests: FeaturesTestCase {

  private let pickedAdaRecord: CredentialRecordIdentifier = .init(
    accountID: Account.mock_ada.localID,
    resourceID: .mock_3
  )

  private let registrationRequest: PasskeyRegistrationRequest = .init(
    relyingPartyID: "webauthn.io",
    userName: "alice",
    userHandle: Data([0xFB, 0xFF]),
    clientDataHash: Data([0x01]),
    supportedAlgorithms: [-7]
  )

  func test_initialAccount_isPickedAccount_whenStored() {
    let initialAccount: AccountWithProfile? = AutofillRootViewController.initialAccount(
      storedAccounts: [.mock_ada, .mock_frances],
      pickedAccountID: Account.mock_frances.localID,
      lastUsedAccount: .mock_ada
    )

    XCTAssertEqual(initialAccount, AccountWithProfile.mock_frances)
  }

  func test_initialAccount_isLastUsedAccount_whenPickedAccountIsNotStored() {
    let initialAccount: AccountWithProfile? = AutofillRootViewController.initialAccount(
      storedAccounts: [.mock_ada],
      pickedAccountID: Account.mock_frances.localID,
      lastUsedAccount: .mock_ada
    )

    XCTAssertEqual(initialAccount, AccountWithProfile.mock_ada)
  }

  func test_initialAccount_isSingleStoredAccount_withoutPickedAndLastUsedAccount() {
    let initialAccount: AccountWithProfile? = AutofillRootViewController.initialAccount(
      storedAccounts: [.mock_frances],
      pickedAccountID: .none,
      lastUsedAccount: .none
    )

    XCTAssertEqual(initialAccount, AccountWithProfile.mock_frances)
  }

  func test_initialAccount_isNone_withMultipleStoredAccountsWithoutPickedAndLastUsedAccount() {
    let initialAccount: AccountWithProfile? = AutofillRootViewController.initialAccount(
      storedAccounts: [.mock_ada, .mock_frances],
      pickedAccountID: .none,
      lastUsedAccount: .none
    )

    XCTAssertNil(initialAccount)
  }

  func test_takePickedRecord_returnsRecordOnce_forPickedAccount() throws {
    patch(
      \AutofillExtensionContext.request,
      with: always(.picked(.oneTimeCode, self.pickedAdaRecord))
    )

    let tested: AutofillRootViewController = try self.testedInstance()

    XCTAssertEqual(tested.takePickedRecord(for: .mock_ada), self.pickedAdaRecord)
    XCTAssertNil(tested.takePickedRecord(for: .mock_ada))
  }

  func test_takePickedRecord_returnsNone_forOtherAccount() throws {
    patch(
      \AutofillExtensionContext.request,
      with: always(.picked(.oneTimeCode, self.pickedAdaRecord))
    )

    let tested: AutofillRootViewController = try self.testedInstance()

    XCTAssertNil(tested.takePickedRecord(for: .mock_frances))
    XCTAssertNil(tested.takePickedRecord(for: .mock_ada))
  }

  func test_takePickedRecord_returnsNone_forListRequest() throws {
    patch(
      \AutofillExtensionContext.request,
      with: always(.list(.oneTimeCode))
    )

    let tested: AutofillRootViewController = try self.testedInstance()

    XCTAssertNil(tested.takePickedRecord(for: .mock_ada))
  }

  func test_passkeyRegistrationRequest_returnsRequest_forRegistration() throws {
    patch(
      \AutofillExtensionContext.request,
      with: always(.passkey(.registration(self.registrationRequest)))
    )

    let tested: AutofillRootViewController = try self.testedInstance()

    XCTAssertEqual(tested.passkeyRegistrationRequest(), self.registrationRequest)
  }

  func test_passkeyRegistrationRequest_returnsNone_forOtherRequests() throws {
    patch(
      \AutofillExtensionContext.request,
      with: always(.list(.password))
    )

    let tested: AutofillRootViewController = try self.testedInstance()

    XCTAssertNil(tested.passkeyRegistrationRequest())
  }

  func test_startPasskeyRegistration_returnsTrue_onlyOnce() throws {
    let tested: AutofillRootViewController = try self.testedInstance()

    XCTAssertTrue(tested.startPasskeyRegistration())
    XCTAssertFalse(tested.startPasskeyRegistration())
  }

  func test_pickedAccountID_isPasskeyRecordAccount_forPickedPasskey() throws {
    let request: PasskeyAssertionRequest = self.assertionRequest(recordIdentifier: self.pickedAdaRecord)
    patch(
      \AutofillExtensionContext.request,
      with: always(.passkey(.assertion(request)))
    )

    let tested: AutofillRootViewController = try self.testedInstance()

    XCTAssertEqual(tested.pickedAccountID(), Account.mock_ada.localID)
    // passkeys are signed by their own screen, never completed as a picked credential
    XCTAssertNil(tested.takePickedRecord(for: .mock_ada))
  }

  func test_pickedAccountID_isNone_whenPassboltIsPickedWithoutPasskey() throws {
    let request: PasskeyAssertionRequest = self.assertionRequest(recordIdentifier: .none)
    patch(
      \AutofillExtensionContext.request,
      with: always(.passkey(.assertion(request)))
    )

    let tested: AutofillRootViewController = try self.testedInstance()

    XCTAssertNil(tested.pickedAccountID())
    XCTAssertNotNil(tested.passkeyAssertionRequest())
  }

  func test_pickedPasskeyAssertionRequest_returnsRequest_forPickedPasskey() throws {
    let request: PasskeyAssertionRequest = self.assertionRequest(recordIdentifier: self.pickedAdaRecord)
    patch(
      \AutofillExtensionContext.request,
      with: always(.passkey(.assertion(request)))
    )

    let tested: AutofillRootViewController = try self.testedInstance()

    XCTAssertEqual(tested.pickedPasskeyAssertionRequest(), request)
  }

  func test_pickedPasskeyAssertionRequest_returnsNone_whenPassboltIsPickedWithoutPasskey() throws {
    let request: PasskeyAssertionRequest = self.assertionRequest(recordIdentifier: .none)
    patch(
      \AutofillExtensionContext.request,
      with: always(.passkey(.assertion(request)))
    )

    let tested: AutofillRootViewController = try self.testedInstance()

    // the resources list limited to passkeys is shown instead
    XCTAssertNil(tested.pickedPasskeyAssertionRequest())
    XCTAssertNil(tested.takePickedRecord(for: .mock_ada))
  }

  private func assertionRequest(
    recordIdentifier: CredentialRecordIdentifier?
  ) -> PasskeyAssertionRequest {
    .init(
      relyingPartyID: "webauthn.io",
      clientDataHash: Data([0x01]),
      allowedCredentialIDs: .init(),
      recordIdentifier: recordIdentifier
    )
  }
}
