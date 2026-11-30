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

import Metadata
import TestExtensions

@testable import Display
@testable import PassboltExtension
@testable import SharedUIComponents

// swift-format-ignore: AlwaysUseLowerCamelCase
final class PasskeyRegistrationViewControllerTests: FeaturesTestCase {

  private let request: PasskeyRegistrationRequest = .init(
    relyingPartyID: "webauthn.io",
    userName: "alice",
    userHandle: Data([0xFB, 0xFF]),
    clientDataHash: Data(repeating: 0xCD, count: 32),
    supportedAlgorithms: [-7]
  )
  private let outcome: PasskeyRegistrationOutcome = .init(
    resourceID: .mock_1,
    credentialID: Data([0x01, 0x02]),
    attestationObject: Data([0xA3])
  )
  private let completed: CriticalState<PasskeyRegistrationResult?> = .init(.none)

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default
      )
    )
    let completed: CriticalState<PasskeyRegistrationResult?> = self.completed
    patch(
      \AutofillExtensionContext.completeWithPasskeyRegistration,
      with: { (result: PasskeyRegistrationResult) in
        completed.set(result)
      }
    )
    patch(
      \PasskeyCredentials.availability,
      with: always(.available)
    )
    patch(
      \PasskeyCredentials.register,
      with: always(self.outcome)
    )
  }

  func test_activate_completesRegistration_withRegisteredCredential() async throws {
    let registered: CriticalState<PasskeyRegistrationParameters?> = .init(.none)
    patch(
      \PasskeyCredentials.register,
      with: { [outcome] (parameters: PasskeyRegistrationParameters) -> PasskeyRegistrationOutcome in
        registered.set(parameters)
        return outcome
      }
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()

    XCTAssertEqual(
      registered.get(\.self),
      PasskeyRegistrationParameters(
        relyingPartyID: "webauthn.io",
        userName: "alice",
        userHandle: Data([0xFB, 0xFF]),
        supportedAlgorithms: [-7]
      )
    )
    XCTAssertEqual(
      self.completed.get(\.self),
      PasskeyRegistrationResult(
        relyingPartyID: "webauthn.io",
        clientDataHash: Data(repeating: 0xCD, count: 32),
        credentialID: Data([0x01, 0x02]),
        attestationObject: Data([0xA3])
      )
    )
  }

  func test_activate_passesExcludedCredentialIDs_toRegistration() async throws {
    let registered: CriticalState<PasskeyRegistrationParameters?> = .init(.none)
    patch(
      \PasskeyCredentials.register,
      with: { [outcome] (parameters: PasskeyRegistrationParameters) -> PasskeyRegistrationOutcome in
        registered.set(parameters)
        return outcome
      }
    )
    let request: PasskeyRegistrationRequest = .init(
      relyingPartyID: "webauthn.io",
      userName: "alice",
      userHandle: Data([0xFB, 0xFF]),
      clientDataHash: Data(repeating: 0xCD, count: 32),
      supportedAlgorithms: [-7],
      excludedCredentialIDs: [Data([0x01])]
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: request)
    await tested.activate()

    XCTAssertEqual(registered.get(\.self)?.excludedCredentialIDs, [Data([0x01])])
  }

  func test_activate_showsFailure_andReportsExcludedCredential_onClose() async throws {
    let reported: CriticalState<TheError?> = .init(.none)
    patch(
      \AutofillExtensionContext.completeWithError,
      with: { (error: TheError) in
        reported.set(error)
      }
    )
    patch(
      \PasskeyCredentials.register,
      with: alwaysThrow(PasskeyCredentialError.error(.excludedCredential))
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()

    let state: PasskeyRegistrationViewController.ViewState = await tested.viewState.current
    XCTAssertEqual(state.phase, .failed(message: "error.passkey.credential.excluded"))

    tested.closeAfterFailure()

    XCTAssertEqual(reported.get(\.self)?.isPasskeyExcludedCredentialMatch, true)
  }

  func test_activate_passesPRFInputAndResult_through() async throws {
    let prfInput: PasskeyPRFRegistrationInput = .init(salts: .init(first: Data([0x01]), second: .none))
    let prfOutput: PasskeyPRFRegistrationOutput = .init(
      output: .init(first: Data(repeating: 0x0F, count: 32), second: .none)
    )
    let registered: CriticalState<PasskeyRegistrationParameters?> = .init(.none)
    patch(
      \PasskeyCredentials.register,
      with: { (parameters: PasskeyRegistrationParameters) -> PasskeyRegistrationOutcome in
        registered.set(parameters)
        return .init(
          resourceID: .mock_1,
          credentialID: Data([0x01, 0x02]),
          attestationObject: Data([0xA3]),
          prf: prfOutput
        )
      }
    )
    let request: PasskeyRegistrationRequest = .init(
      relyingPartyID: "webauthn.io",
      userName: "alice",
      userHandle: Data([0xFB, 0xFF]),
      clientDataHash: Data(repeating: 0xCD, count: 32),
      supportedAlgorithms: [-7],
      prf: prfInput
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: request)
    await tested.activate()

    XCTAssertEqual(registered.get(\.self)?.prf, prfInput)
    XCTAssertEqual(self.completed.get(\.self)?.prf, prfOutput)
  }

  func test_activate_showsUnavailable_withoutRegistering_whenServerDoesNotSupportPasskeys() async throws {
    patch(
      \PasskeyCredentials.availability,
      with: always(.unsupportedServer)
    )
    patch(
      \PasskeyCredentials.register,
      with: { (_: PasskeyRegistrationParameters) -> PasskeyRegistrationOutcome in
        XCTFail("Passkey must not be registered when passkeys are unavailable")
        throw MockIssue.error()
      }
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()

    let state: PasskeyRegistrationViewController.ViewState = await tested.viewState.current
    XCTAssertEqual(state.phase, .unavailable(message: "error.passkey.server.unsupported"))
    XCTAssertNil(self.completed.get(\.self))
  }

  func test_activate_registers_whenAvailabilityCheckFails() async throws {
    patch(
      \PasskeyCredentials.availability,
      with: alwaysThrow(MockIssue.error())
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()

    // registration refreshes and checks availability again, e.g. when offline during the first check
    XCTAssertNotNil(self.completed.get(\.self))
  }

  func test_activate_showsUnavailable_whenRegistrationFindsPasskeysUnavailable() async throws {
    patch(
      \PasskeyCredentials.register,
      with: alwaysThrow(PasskeyCredentialError.error(.unavailable(.unsupportedServer)))
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()

    let state: PasskeyRegistrationViewController.ViewState = await tested.viewState.current
    XCTAssertEqual(state.phase, .unavailable(message: "error.passkey.server.unsupported"))
    XCTAssertNil(self.completed.get(\.self))
  }

  func test_activate_showsFailure_withoutCompleting_whenRegistrationFails() async throws {
    patch(
      \PasskeyCredentials.register,
      with: alwaysThrow(PasskeyCredentialError.error(.ownPassboltServer))
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()

    let state: PasskeyRegistrationViewController.ViewState = await tested.viewState.current
    XCTAssertEqual(state.phase, .failed(message: "error.passkey.own.server"))
    XCTAssertNil(self.completed.get(\.self))
  }

  func test_activate_showsFailure_whenRegistrationIsCancelledElsewhere() async throws {
    // e.g. a concurrent session authorization, the screen task itself is not cancelled
    patch(
      \PasskeyCredentials.register,
      with: alwaysThrow(CancellationError())
    )
    let reported: CriticalState<Bool> = .init(false)
    patch(
      \AutofillExtensionContext.completeWithError,
      with: { (_: TheError) in
        reported.set(true)
      }
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()

    let state: PasskeyRegistrationViewController.ViewState = await tested.viewState.current
    guard case .failed = state.phase
    else { return XCTFail("Expected the failure screen, got \(state.phase).") }
    tested.closeAfterFailure()
    XCTAssertTrue(reported.get(\.self))
  }

  func test_activate_offersKeyTrust_andCompletesRegistration_afterKeyIsTrusted() async throws {
    let attempts: CriticalState<Int> = .init(0)
    patch(
      \PasskeyCredentials.register,
      with: { [outcome] (_: PasskeyRegistrationParameters) -> PasskeyRegistrationOutcome in
        let attempt: Int = attempts.access { (count: inout Int) -> Int in
          count += 1
          return count
        }
        guard attempt > 1
        else {
          throw MetadataPinnedKeyValidationError.error(reason: .deleted, context: .context(.message("Mock")))
        }
        return outcome
      }
    )
    let offered: CriticalState<MetadataPinnedKeyValidationDialogViewController.Context?> = .init(.none)
    patch(
      \NavigationToMetadataPinnedKeyValidationDialog.mockPerform,
      with: { (_: Bool, context: MetadataPinnedKeyValidationDialogViewController.Context) in
        offered.set(context)
      }
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()

    // the failure screen stays below the dialog until the key is trusted
    let state: PasskeyRegistrationViewController.ViewState = await tested.viewState.current
    guard case .failed = state.phase
    else { return XCTFail("Expected the failure screen, got \(state.phase).") }
    XCTAssertNil(self.completed.get(\.self))
    let dialog: MetadataPinnedKeyValidationDialogViewController.Context = try XCTUnwrap(offered.get(\.self))

    try await dialog.onTrustedKey()

    XCTAssertEqual(attempts.get(\.self), 2)
    XCTAssertNotNil(self.completed.get(\.self))
  }

  func test_activate_reportsKeyFailure_onClose_whenKeyIsNotTrusted() async throws {
    patch(
      \PasskeyCredentials.register,
      with: alwaysThrow(
        MetadataPinnedKeyValidationError.error(reason: .deleted, context: .context(.message("Mock")))
      )
    )
    patch(
      \NavigationToMetadataPinnedKeyValidationDialog.mockPerform,
      with: { (_: Bool, _: MetadataPinnedKeyValidationDialogViewController.Context) in }
    )
    let reported: CriticalState<TheError?> = .init(.none)
    patch(
      \AutofillExtensionContext.completeWithError,
      with: { (error: TheError) in
        reported.set(error)
      }
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()
    tested.closeAfterFailure()

    XCTAssertTrue(reported.get(\.self) is MetadataPinnedKeyValidationError)
    XCTAssertNil(self.completed.get(\.self))
  }

  func test_closeAfterFailure_reportsFailure_toTheSystem() async throws {
    patch(
      \PasskeyCredentials.register,
      with: alwaysThrow(PasskeyCredentialError.error(.ownPassboltServer))
    )
    let reported: CriticalState<TheError?> = .init(.none)
    patch(
      \AutofillExtensionContext.completeWithError,
      with: { (error: TheError) in
        reported.set(error)
      }
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()
    tested.closeAfterFailure()

    XCTAssertTrue(reported.get(\.self) is PasskeyCredentialError)
  }

  func test_activate_blocksClosing_whileSaving() async throws {
    let tested: CriticalState<PasskeyRegistrationViewController?> = .init(.none)
    let phaseWhileSaving: CriticalState<PasskeyRegistrationViewController.Phase?> = .init(.none)
    patch(
      \PasskeyCredentials.register,
      with: { [outcome] (_: PasskeyRegistrationParameters) -> PasskeyRegistrationOutcome in
        let phase: PasskeyRegistrationViewController.Phase? = await tested.get(\.self)?.viewState.current.phase
        phaseWhileSaving.set(phase)
        return outcome
      }
    )

    let controller: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    tested.set(controller)
    await controller.activate()

    XCTAssertEqual(phaseWhileSaving.get(\.self), .saving)
  }

  func test_activate_registersOnce_whenActivatedAgain() async throws {
    let registrations: CriticalState<Int> = .init(0)
    patch(
      \PasskeyCredentials.register,
      with: { [outcome] (_: PasskeyRegistrationParameters) -> PasskeyRegistrationOutcome in
        registrations.access { (count: inout Int) in count += 1 }
        return outcome
      }
    )

    let tested: PasskeyRegistrationViewController = try self.testedInstance(context: self.request)
    await tested.activate()
    await tested.activate()

    XCTAssertEqual(registrations.get(\.self), 1)
  }
}
