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

  private func context(
    kind: AutofillExtensionContext.CredentialKind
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
      completeWithError: { (_: TheError) in
        XCTFail("Unexpected completion with error")
      },
      cancelAndCloseExtension: {
        XCTFail("Unexpected cancellation")
      },
      requestedServiceIdentifiers: { .init() },
      requestedCredentialKind: { kind }
    )
  }
}
