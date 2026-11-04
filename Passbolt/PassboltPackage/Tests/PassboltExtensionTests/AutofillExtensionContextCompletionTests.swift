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

  @MainActor func test_listedPasskeyAssertion_isSystemRequest_forPasskeySignIn() {
    let context: AutofillExtensionContext = self.context(request: .passkey(.assertion(self.assertionRequest)))

    XCTAssertEqual(
      context.listedPasskeyAssertion(),
      PasskeyAssertionParameters(
        relyingPartyID: "webauthn.io",
        clientDataHash: Data(repeating: 0xCD, count: 32),
        allowedCredentialIDs: [Data([0x01, 0x02])]
      )
    )
  }

  @MainActor func test_listedPasskeyAssertion_isNone_forOtherRequests() {
    XCTAssertNil(self.context(kind: .password).listedPasskeyAssertion())
    XCTAssertNil(self.context(kind: .oneTimeCode).listedPasskeyAssertion())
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
