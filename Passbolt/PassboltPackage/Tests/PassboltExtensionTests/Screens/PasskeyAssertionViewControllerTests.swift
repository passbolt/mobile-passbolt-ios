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
final class PasskeyAssertionViewControllerTests: FeaturesTestCase {

  private let outcome: PasskeyAssertionOutcome = .init(
    userHandle: Data([0xFB, 0xFF]),
    credentialID: Data([0x01, 0x02]),
    authenticatorData: Data([0x0A]),
    signature: Data([0x0B])
  )
  private let completed: CriticalState<PasskeyAssertionResult?> = .init(.none)
  private let signedResourceID: CriticalState<Resource.ID?> = .init(.none)

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default
      )
    )
    let completed: CriticalState<PasskeyAssertionResult?> = self.completed
    patch(
      \AutofillExtensionContext.completeWithPasskeyAssertion,
      with: { (result: PasskeyAssertionResult) in
        completed.set(result)
      }
    )
    let signedResourceID: CriticalState<Resource.ID?> = self.signedResourceID
    patch(
      \PasskeyCredentials.signAssertion,
      with: { [outcome] (resourceID: Resource.ID, _: PasskeyAssertionParameters) -> PasskeyAssertionOutcome in
        signedResourceID.set(resourceID)
        return outcome
      }
    )
  }

  func test_activate_signsPickedPasskey() async throws {
    let tested: PasskeyAssertionViewController = try self.testedInstance(
      context: self.request(recordIdentifier: self.record(account: .mock_ada))
    )
    await tested.activate()

    XCTAssertEqual(self.signedResourceID.get(\.self), .mock_2)
    XCTAssertEqual(
      self.completed.get(\.self),
      PasskeyAssertionResult(
        relyingPartyID: "webauthn.io",
        userHandle: Data([0xFB, 0xFF]),
        clientDataHash: Data(repeating: 0xCD, count: 32),
        credentialID: Data([0x01, 0x02]),
        authenticatorData: Data([0x0A]),
        signature: Data([0x0B])
      )
    )
  }

  func test_activate_passesPRFInputAndOutput_through() async throws {
    let prfInput: PasskeyPRFAssertionInput = .init(
      salts: .init(first: Data([0x01]), second: .none),
      perCredentialSalts: [:]
    )
    let prfOutput: PasskeyPRFOutput = .init(first: Data(repeating: 0x0F, count: 32), second: .none)
    let signedParameters: CriticalState<PasskeyAssertionParameters?> = .init(.none)
    patch(
      \PasskeyCredentials.signAssertion,
      with: { (_: Resource.ID, parameters: PasskeyAssertionParameters) -> PasskeyAssertionOutcome in
        signedParameters.set(parameters)
        return .init(
          userHandle: Data([0xFB, 0xFF]),
          credentialID: Data([0x01, 0x02]),
          authenticatorData: Data([0x0A]),
          signature: Data([0x0B]),
          prfOutput: prfOutput
        )
      }
    )

    let tested: PasskeyAssertionViewController = try self.testedInstance(
      context: self.request(recordIdentifier: self.record(account: .mock_ada), prf: prfInput)
    )
    await tested.activate()

    XCTAssertEqual(signedParameters.get(\.self)?.prf, prfInput)
    XCTAssertEqual(self.completed.get(\.self)?.prfOutput, prfOutput)
  }

  func test_activate_showsOtherAccountError_forPasskeyOfOtherAccount() async throws {
    let tested: PasskeyAssertionViewController = try self.testedInstance(
      context: self.request(recordIdentifier: self.record(account: .mock_frances))
    )
    await tested.activate()

    let state: PasskeyAssertionViewController.ViewState = await tested.viewState.current
    XCTAssertFalse(state.loading)
    XCTAssertEqual(state.message, PasskeyCredentialError.error(.otherAccount).displayableMessage.string())
    XCTAssertNil(self.signedResourceID.get(\.self))
    XCTAssertNil(self.completed.get(\.self))
  }

  func test_activate_showsFailure_withoutSigning_whenNoPasskeyIsPicked() async throws {
    let tested: PasskeyAssertionViewController = try self.testedInstance(
      context: self.request(recordIdentifier: .none)
    )
    await tested.activate()

    let state: PasskeyAssertionViewController.ViewState = await tested.viewState.current
    XCTAssertFalse(state.loading)
    XCTAssertNotNil(state.message)
    XCTAssertNil(self.signedResourceID.get(\.self))
    XCTAssertNil(self.completed.get(\.self))
  }

  func test_activate_showsFailure_whenSigningFails() async throws {
    patch(
      \PasskeyCredentials.signAssertion,
      with: alwaysThrow(PasskeyCredentialError.error(.invalidSecret))
    )

    let tested: PasskeyAssertionViewController = try self.testedInstance(
      context: self.request(recordIdentifier: self.record(account: .mock_ada))
    )
    await tested.activate()

    let state: PasskeyAssertionViewController.ViewState = await tested.viewState.current
    XCTAssertFalse(state.loading)
    XCTAssertEqual(state.message, PasskeyCredentialError.error(.invalidSecret).displayableMessage.string())
    XCTAssertNil(self.completed.get(\.self))
  }

  func test_activate_signsPickedPasskey_withoutRefresh() async throws {
    patch(
      \SessionData.refreshIfNeeded,
      with: { () async throws -> Void in
        XCTFail("A passkey picked in the system sheet is signed without waiting for a refresh")
      }
    )

    let tested: PasskeyAssertionViewController = try self.testedInstance(
      context: self.request(recordIdentifier: self.record(account: .mock_ada))
    )
    await tested.activate()

    XCTAssertNotNil(self.completed.get(\.self))
  }

  func test_activate_signsOnce_whenActivatedAgain() async throws {
    let signatures: CriticalState<Int> = .init(0)
    patch(
      \PasskeyCredentials.signAssertion,
      with: { [outcome] (_: Resource.ID, _: PasskeyAssertionParameters) -> PasskeyAssertionOutcome in
        signatures.access { (count: inout Int) in count += 1 }
        return outcome
      }
    )

    let tested: PasskeyAssertionViewController = try self.testedInstance(
      context: self.request(recordIdentifier: self.record(account: .mock_ada))
    )
    await tested.activate()
    await tested.activate()

    XCTAssertEqual(signatures.get(\.self), 1)
  }

  private func record(
    account: Account
  ) -> CredentialRecordIdentifier {
    .init(
      accountID: account.localID,
      resourceID: .mock_2
    )
  }

  private func request(
    recordIdentifier: CredentialRecordIdentifier?,
    prf: PasskeyPRFAssertionInput? = .none
  ) -> PasskeyAssertionRequest {
    .init(
      relyingPartyID: "webauthn.io",
      clientDataHash: Data(repeating: 0xCD, count: 32),
      allowedCredentialIDs: .init(),
      recordIdentifier: recordIdentifier,
      prf: prf
    )
  }
}
