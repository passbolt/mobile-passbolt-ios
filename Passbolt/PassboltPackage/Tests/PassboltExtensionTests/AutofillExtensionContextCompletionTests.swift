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

@testable import PassboltExtension

// swift-format-ignore: AlwaysUseLowerCamelCase
final class AutofillExtensionContextCompletionTests: FeaturesTestCase {

  private let completedCredential: CriticalState<AutofillExtensionContext.Credential?> = .init(.none)
  private let completedCode: CriticalState<String?> = .init(.none)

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
  }

  @MainActor func test_complete_withPasswordKind_completesWithCredential() throws {
    try self.context(kind: .password)
      .complete(with: .mock_1, using: self.testedFeatures)

    XCTAssertEqual(self.completedCredential.get(\.self)?.password, "R@nD0m")
    XCTAssertEqual(self.completedCredential.get(\.self)?.user, "")
    XCTAssertNil(self.completedCode.get(\.self))
  }

  @MainActor func test_complete_withPasswordKind_throws_whenPasswordIsMissing() {
    XCTAssertThrowsError(
      try self.context(kind: .password)
        .complete(with: .mock_totp, using: self.testedFeatures)
    ) { (error: Error) in
      XCTAssertTrue(error is ResourceSecretInvalid)
    }
    XCTAssertNil(self.completedCredential.get(\.self))
    XCTAssertNil(self.completedCode.get(\.self))
  }

  @MainActor func test_complete_withOneTimeCodeKind_completesWithCurrentCode() throws {
    try self.context(kind: .oneTimeCode)
      .complete(with: .mock_totp, using: self.testedFeatures)

    // filled as generated, even when close to expiry
    XCTAssertEqual(self.completedCode.get(\.self), "123456")
    XCTAssertNil(self.completedCredential.get(\.self))
  }

  @MainActor func test_complete_withOneTimeCodeKind_throws_whenTOTPIsMissing() {
    XCTAssertThrowsError(
      try self.context(kind: .oneTimeCode)
        .complete(with: .mock_1, using: self.testedFeatures)
    ) { (error: Error) in
      XCTAssertTrue(error is InvalidResourceData)
    }
    XCTAssertNil(self.completedCredential.get(\.self))
    XCTAssertNil(self.completedCode.get(\.self))
  }

  @MainActor func test_complete_withPasskeyKind_throws_withoutCompleting() {
    XCTAssertThrowsError(
      try self.context(kind: .passkey)
        .complete(with: .mock_1, using: self.testedFeatures)
    ) { (error: Error) in
      XCTAssertTrue(error is InternalInconsistency)
    }
    XCTAssertNil(self.completedCredential.get(\.self))
    XCTAssertNil(self.completedCode.get(\.self))
  }

  @MainActor func test_completePasskeyAssertion_signsPickedResource_withSystemRequest() async throws {
    let signed: CriticalState<PasskeyAssertionParameters?> = .init(.none)
    let signedResourceID: CriticalState<Resource.ID?> = .init(.none)
    patch(
      \PasskeyCredentials.signAssertion,
      with: { (resourceID: Resource.ID, parameters: PasskeyAssertionParameters) -> PasskeyAssertionOutcome in
        signedResourceID.set(resourceID)
        signed.set(parameters)
        return .init(
          userHandle: Data([0xFB, 0xFF]),
          credentialID: Data([0x01, 0x02]),
          authenticatorData: Data([0x0A]),
          signature: Data([0x0B])
        )
      }
    )
    let completed: CriticalState<PasskeyAssertionResult?> = .init(.none)
    var context: AutofillExtensionContext = self.context(request: .passkey(.assertion(self.assertionRequest)))
    context.completeWithPasskeyAssertion = { (result: PasskeyAssertionResult) in
      completed.set(result)
    }

    try await context.completePasskeyAssertion(with: .mock_2, using: self.testedFeatures)

    XCTAssertEqual(signedResourceID.get(\.self), .mock_2)
    XCTAssertEqual(
      signed.get(\.self),
      PasskeyAssertionParameters(
        relyingPartyID: "webauthn.io",
        clientDataHash: Data(repeating: 0xCD, count: 32),
        allowedCredentialIDs: [Data([0x01, 0x02])]
      )
    )
    XCTAssertEqual(
      completed.get(\.self),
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

  @MainActor func test_completePasskeyAssertion_throws_withoutSigning_forOtherRequests() async throws {
    patch(
      \PasskeyCredentials.signAssertion,
      with: { (_: Resource.ID, _: PasskeyAssertionParameters) -> PasskeyAssertionOutcome in
        XCTFail("Passkey must not be signed without a passkey sign in request")
        throw MockIssue.error()
      }
    )

    await verifyIf(
      try await self.context(kind: .password)
        .completePasskeyAssertion(with: .mock_2, using: self.testedFeatures),
      throws: InternalInconsistency.self
    )
  }

  @MainActor func test_listedPasskeys_isSignableOnly_forPasskeySignIn() {
    let context: AutofillExtensionContext = self.context(request: .passkey(.assertion(self.assertionRequest)))

    XCTAssertEqual(
      context.listedPasskeys(),
      .signableOnly(
        PasskeyAssertionParameters(
          relyingPartyID: "webauthn.io",
          clientDataHash: Data(repeating: 0xCD, count: 32),
          allowedCredentialIDs: [Data([0x01, 0x02])]
        )
      )
    )
  }

  @MainActor func test_listedPasskeys_isSignableWithOtherResources_forPasswordOrPasskey() {
    let context: AutofillExtensionContext = self.context(request: .passwordOrPasskey(self.assertionRequest))

    XCTAssertEqual(
      context.listedPasskeys(),
      .signableWithOtherResources(
        PasskeyAssertionParameters(
          relyingPartyID: "webauthn.io",
          clientDataHash: Data(repeating: 0xCD, count: 32),
          allowedCredentialIDs: [Data([0x01, 0x02])]
        )
      )
    )
  }

  @MainActor func test_listedPasskeys_isNone_forOtherRequests() {
    XCTAssertNil(self.context(kind: .password).listedPasskeys())
    XCTAssertNil(self.context(kind: .oneTimeCode).listedPasskeys())
  }

  @MainActor func test_complete_withPasswordOrPasskeyRequest_completesWithCredential() throws {
    try self.context(request: .passwordOrPasskey(self.assertionRequest))
      .complete(with: .mock_1, using: self.testedFeatures)

    XCTAssertEqual(self.completedCredential.get(\.self)?.password, "R@nD0m")
    XCTAssertNil(self.completedCode.get(\.self))
  }

  @MainActor func test_completePasskeyAssertionIfSignable_signsPasskey_whenItCanSign() async throws {
    // read on the main actor, the mock runs outside of it
    let signingPasskey: PasskeyCredentialDSV = self.signingPasskey
    patch(
      \PasskeyCredentials.matching,
      with: always([signingPasskey])
    )
    let signedResourceID: CriticalState<Resource.ID?> = .init(.none)
    patch(
      \PasskeyCredentials.signAssertion,
      with: { (resourceID: Resource.ID, _: PasskeyAssertionParameters) -> PasskeyAssertionOutcome in
        signedResourceID.set(resourceID)
        return .init(
          userHandle: Data([0xFB, 0xFF]),
          credentialID: Data([0x01, 0x02]),
          authenticatorData: Data([0x0A]),
          signature: Data([0x0B])
        )
      }
    )
    let completed: CriticalState<PasskeyAssertionResult?> = .init(.none)
    var context: AutofillExtensionContext = self.context(request: .passwordOrPasskey(self.assertionRequest))
    context.completeWithPasskeyAssertion = { (result: PasskeyAssertionResult) in
      completed.set(result)
    }

    let signed: Bool = try await context.completePasskeyAssertionIfSignable(
      with: .mock_2,
      using: self.testedFeatures
    )

    XCTAssertTrue(signed)
    XCTAssertEqual(signedResourceID.get(\.self), .mock_2)
    XCTAssertEqual(completed.get(\.self)?.relyingPartyID, "webauthn.io")
    XCTAssertNil(self.completedCredential.get(\.self))
  }

  @MainActor func test_completePasskeyAssertionIfSignable_returnsFalse_withoutSigning_forOtherResources() async throws {
    // read on the main actor, the mock runs outside of it
    let signingPasskey: PasskeyCredentialDSV = self.signingPasskey
    patch(
      \PasskeyCredentials.matching,
      with: always([signingPasskey])
    )
    patch(
      \PasskeyCredentials.signAssertion,
      with: { (_: Resource.ID, _: PasskeyAssertionParameters) -> PasskeyAssertionOutcome in
        XCTFail("Resource which is not a signing passkey must not be signed")
        throw MockIssue.error()
      }
    )

    let signed: Bool = try await self.context(request: .passwordOrPasskey(self.assertionRequest))
      .completePasskeyAssertionIfSignable(with: .mock_1, using: self.testedFeatures)

    // filled as a password by the caller
    XCTAssertFalse(signed)
  }

  @MainActor func test_completePasskeyAssertionIfSignable_returnsFalse_withoutSigning_forOtherRequests() async throws {
    patch(
      \PasskeyCredentials.matching,
      with: { (_: PasskeyAssertionParameters) -> Array<PasskeyCredentialDSV> in
        XCTFail("Passkeys must not be matched without a waiting passkey sign in")
        throw MockIssue.error()
      }
    )

    let signed: Bool = try await self.context(kind: .password)
      .completePasskeyAssertionIfSignable(with: .mock_2, using: self.testedFeatures)

    XCTAssertFalse(signed)
  }

  @MainActor func test_completeSelection_signsPickedPasskey_forPasskeyOnlyList() async throws {
    let signedResourceID: CriticalState<Resource.ID?> = .init(.none)
    patch(
      \PasskeyCredentials.signAssertion,
      with: { (resourceID: Resource.ID, _: PasskeyAssertionParameters) -> PasskeyAssertionOutcome in
        signedResourceID.set(resourceID)
        return .init(
          userHandle: Data([0xFB, 0xFF]),
          credentialID: Data([0x01, 0x02]),
          authenticatorData: Data([0x0A]),
          signature: Data([0x0B])
        )
      }
    )
    let completed: CriticalState<PasskeyAssertionResult?> = .init(.none)
    var context: AutofillExtensionContext = self.context(request: .passkey(.assertion(self.assertionRequest)))
    context.completeWithPasskeyAssertion = { (result: PasskeyAssertionResult) in
      completed.set(result)
    }

    try await context.completeSelection(of: .mock_2, using: self.testedFeatures)

    XCTAssertEqual(signedResourceID.get(\.self), .mock_2)
    XCTAssertEqual(completed.get(\.self)?.relyingPartyID, "webauthn.io")
    XCTAssertNil(self.completedCredential.get(\.self))
  }

  @MainActor func test_completeSelection_signsPasskey_forPasswordsWithPasskeysList_whenItCanSign() async throws {
    // read on the main actor, the mock runs outside of it
    let signingPasskey: PasskeyCredentialDSV = self.signingPasskey
    patch(
      \PasskeyCredentials.matching,
      with: always([signingPasskey])
    )
    patch(
      \PasskeyCredentials.signAssertion,
      with: always(
        PasskeyAssertionOutcome(
          userHandle: Data([0xFB, 0xFF]),
          credentialID: Data([0x01, 0x02]),
          authenticatorData: Data([0x0A]),
          signature: Data([0x0B])
        )
      )
    )
    patch(
      \ResourceController.fetchSecretIfNeeded,
      with: { (_: Bool) async throws -> JSON in
        XCTFail("Passkey able to sign must not have its secret filled")
        throw MockIssue.error()
      }
    )
    let completed: CriticalState<PasskeyAssertionResult?> = .init(.none)
    var context: AutofillExtensionContext = self.context(request: .passwordOrPasskey(self.assertionRequest))
    context.completeWithPasskeyAssertion = { (result: PasskeyAssertionResult) in
      completed.set(result)
    }

    try await context.completeSelection(of: .mock_2, using: self.testedFeatures)

    XCTAssertEqual(completed.get(\.self)?.relyingPartyID, "webauthn.io")
    XCTAssertNil(self.completedCredential.get(\.self))
  }

  @MainActor func test_completeSelection_fillsPassword_forPasswordsWithPasskeysList_forOtherResources() async throws {
    // read on the main actor, the mock runs outside of it
    let signingPasskey: PasskeyCredentialDSV = self.signingPasskey
    patch(
      \PasskeyCredentials.matching,
      with: always([signingPasskey])
    )
    patch(
      \PasskeyCredentials.signAssertion,
      with: { (_: Resource.ID, _: PasskeyAssertionParameters) -> PasskeyAssertionOutcome in
        XCTFail("Resource which is not a signing passkey must not be signed")
        throw MockIssue.error()
      }
    )
    patch(
      \ResourceController.fetchSecretIfNeeded,
      with: always(.null)
    )
    patch(
      \ResourceController.state,
      with: Constant(Resource.mock_1).asAnyUpdatable()
    )

    try await self.context(request: .passwordOrPasskey(self.assertionRequest))
      .completeSelection(of: .mock_1, using: self.testedFeatures)

    XCTAssertEqual(self.completedCredential.get(\.self)?.password, "R@nD0m")
  }

  private var signingPasskey: PasskeyCredentialDSV {
    .init(
      resourceID: .mock_2,
      name: "webauthn.io",
      passkey: .init(
        relyingPartyID: "webauthn.io",
        credentialID: Data([0x01, 0x02]),
        userHandle: Data([0xFB, 0xFF]),
        userName: "demo1"
      )
    )
  }

  private var assertionRequest: PasskeyAssertionRequest {
    .init(
      relyingPartyID: "webauthn.io",
      clientDataHash: Data(repeating: 0xCD, count: 32),
      allowedCredentialIDs: [Data([0x01, 0x02])],
      recordIdentifier: .none
    )
  }

  private func context(
    kind: AutofillExtensionContext.CredentialKind
  ) -> AutofillExtensionContext {
    self.context(request: .list(kind))
  }

  private func context(
    request: AutofillExtensionContext.Request
  ) -> AutofillExtensionContext {
    let completedCredential: CriticalState<AutofillExtensionContext.Credential?> = self.completedCredential
    let completedCode: CriticalState<String?> = self.completedCode
    return .init(
      completeWithCredential: { (credential: AutofillExtensionContext.Credential) in
        completedCredential.set(credential)
      },
      completeWithOneTimeCode: { (code: String) in
        completedCode.set(code)
      },
      completeWithPasskeyRegistration: { (_: PasskeyRegistrationResult) in
        XCTFail("Unexpected passkey registration")
      },
      completeWithPasskeyAssertion: { (_: PasskeyAssertionResult) in
        XCTFail("Unexpected passkey assertion")
      },
      completeWithError: { (_: TheError) in
        XCTFail("Unexpected completion with error")
      },
      cancelAndCloseExtension: {
        XCTFail("Unexpected cancellation")
      },
      requestedServiceIdentifiers: { .init() },
      request: { request }
    )
  }
}
