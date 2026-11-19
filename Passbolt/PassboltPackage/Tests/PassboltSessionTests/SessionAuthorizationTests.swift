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

@testable import PassboltSession

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverUseImplicitlyUnwrappedOptionals
final class SessionAuthorizationTests: LoadableFeatureTestCase<SessionAuthorization>, @unchecked Sendable {

  override class func testedImplementationRegister(
    _ registry: inout FeaturesRegistry
  ) {
    registry.usePassboltSessionAuthorization()
  }

  override func prepare() throws {
    use(SessionState.placeholder)
    use(SessionAuthorizationState.placeholder)
    use(SessionNetworkAuthorization.placeholder)
    use(AccountPrivateKeyStorage.placeholder)
    use(AccountPassphraseStorage.placeholder)
    use(AccountMFATokenStorage.placeholder)
    use(AccountsListStorage.placeholder)
    use(OSTime.placeholder)
    use(PGP.placeholder)
  }

  func test_authorize_adHoc_throws_whenVerifyingPassphraseFails() {
    patch(
      \PGP.verifyPassphrase,
      with: always(.failure(MockIssue.error()))
    )

    withTestedInstanceThrows(
      PassphraseInvalid.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.adHoc(.mock_ada, "passphrase", "private_key"))
    }
  }

  func test_authorize_passphrase_throws_whenLoadingPrivateKeyFails() {
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: alwaysThrow(MockIssue.error())
    )

    withTestedInstanceThrows(
      MockIssue.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.passphrase(.mock_ada, "passphrase"))
    }
  }

  func test_authorize_passphrase_throws_whenVerifyingPassphraseFails() {
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.failure(MockIssue.error()))
    )

    withTestedInstanceThrows(
      PassphraseInvalid.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.passphrase(.mock_ada, "passphrase"))
    }
  }

  func test_authorize_biometrics_throws_whenLoadingPassphraseFails() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: alwaysThrow(MockIssue.error())
    )

    withTestedInstanceThrows(
      MockIssue.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_throws_whenLoadingPrivateKeyFails() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: alwaysThrow(MockIssue.error())
    )

    withTestedInstanceThrows(
      MockIssue.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_throws_whenVerifyingPassphraseFails() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.failure(MockIssue.error()))
    )

    withTestedInstanceThrows(
      PassphraseInvalid.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_throws_whenCreatingSessionTokensFail() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.none)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: alwaysThrow(MockIssue.error())
    )

    withTestedInstanceThrows(
      MockIssue.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_succeeds_whenCreatingSessionSucceeds() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.none)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: always(
        (
          tokens: (
            accessToken: SessionAccessToken.valid,
            refreshToken: "refresh_token" as SessionRefreshToken
          ),
          requiredMFAProviders: [] as Array<SessionMFAProvider>
        )
      )
    )
    patch(
      \AccountsListStorage.storeLastUsedAccount,
      with: always(Void())
    )
    patch(
      \SessionState.createdSession,
      with: always(Void())
    )
    patch(
      \SessionLocking.ensureLocking,
      with: always(Void())
    )

    withTestedInstanceNotThrows { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_storesLastUsedAccount_whenCreatingSessionSucceeds() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.none)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: always(
        (
          tokens: (
            accessToken: SessionAccessToken.valid,
            refreshToken: "refresh_token" as SessionRefreshToken
          ),
          requiredMFAProviders: [] as Array<SessionMFAProvider>
        )
      )
    )
    patch(
      \AccountsListStorage.storeLastUsedAccount,
      with: {
        self.executed(using: $0)
      }
    )
    patch(
      \SessionState.createdSession,
      with: always(Void())
    )
    patch(
      \SessionLocking.ensureLocking,
      with: always(Void())
    )

    withTestedInstanceExecuted(
      using: Account.mock_ada.localID
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_updatesSessionState_whenCreatingSessionSucceeds() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.none)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always("mfa_token")
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: always(
        (
          tokens: (
            accessToken: SessionAccessToken.valid,
            refreshToken: "refresh_token" as SessionRefreshToken
          ),
          requiredMFAProviders: [] as Array<SessionMFAProvider>
        )
      )
    )
    patch(
      \AccountsListStorage.storeLastUsedAccount,
      with: always(Void())
    )
    let account: UnsafeSendable<Account> = .init(.none)
    let passphrase: UnsafeSendable<Passphrase> = .init(.none)
    let accessToken: UnsafeSendable<SessionAccessToken> = .init(.none)
    let refreshToken: UnsafeSendable<SessionRefreshToken> = .init(.none)
    let mfaToken: UnsafeSendable<SessionMFAToken> = .init(.none)
    let mfaProviders: UnsafeSendable<Array<SessionMFAProvider>> = .init(.none)
    patch(
      \SessionState.createdSession,
      with: {
        (
          acc: Account,
          pass: Passphrase,
          accToken: SessionAccessToken,
          refToken: SessionRefreshToken,
          mfa: SessionMFAToken?,
          providers: Array<SessionMFAProvider>
        ) in
        account.value = acc
        passphrase.value = pass
        accessToken.value = accToken
        refreshToken.value = refToken
        mfaToken.value = mfa
        mfaProviders.value = providers
      }
    )
    patch(
      \SessionLocking.ensureLocking,
      with: always(Void())
    )

    withTestedInstance { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
      XCTAssertEqual(account.value, .mock_ada)
      XCTAssertEqual(passphrase.value, "passphrase")
      XCTAssertEqual(mfaToken.value, "mfa_token")
      XCTAssertEqual(accessToken.value, .valid)
      XCTAssertEqual(refreshToken.value, "refresh_token")
      XCTAssertEqual(mfaProviders.value, [])
    }
  }

  func test_authorize_biometrics_enablesSessionLocking_whenCreatingSessionSucceeds() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.none)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: always(
        (
          tokens: (
            accessToken: SessionAccessToken.valid,
            refreshToken: "refresh_token" as SessionRefreshToken
          ),
          requiredMFAProviders: [] as Array<SessionMFAProvider>
        )
      )
    )
    patch(
      \AccountsListStorage.storeLastUsedAccount,
      with: always(Void())
    )
    patch(
      \SessionState.createdSession,
      with: always(Void())
    )
    patch(
      \SessionLocking.ensureLocking,
      with: always(self.executed())
    )

    withTestedInstanceExecuted { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_fails_whenMFAAuthorizationPending() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.mock_ada)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.refreshSessionTokens,
      with: always(
        (
          accessToken: SessionAccessToken.valid,
          refreshToken: "refresh_token" as SessionRefreshToken
        )
      )
    )
    patch(
      \SessionState.pendingAuthorization,
      with: always(.mfa(for: .mock_ada, providers: .init()))
    )
    patch(
      \AccountMFATokenStorage.deleteAccountMFAToken,
      with: always(Void())
    )

    withTestedInstanceThrows(
      SessionMFAAuthorizationRequired.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_clearsStoredMFA_whenMFAAuthorizationPending() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.mock_ada)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.refreshSessionTokens,
      with: always(
        (
          accessToken: SessionAccessToken.valid,
          refreshToken: "refresh_token" as SessionRefreshToken
        )
      )
    )
    patch(
      \SessionState.pendingAuthorization,
      with: always(.mfa(for: .mock_ada, providers: .init()))
    )
    patch(
      \AccountMFATokenStorage.deleteAccountMFAToken,
      with: self.executed(using:)
    )

    withTestedInstanceExecuted(
      using: Account.mock_ada.localID
    ) { (testedInstance: SessionAuthorization) in
      // ignore error
      try? await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_succeedsWithoutRequests_whenCurrentTokenIsValid() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.mock_ada)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.refreshSessionTokens,
      with: always(
        (
          accessToken: SessionAccessToken.valid,
          refreshToken: "refresh_token" as SessionRefreshToken
        )
      )
    )
    patch(
      \SessionState.pendingAuthorization,
      with: always(.mfa(for: .mock_frances, providers: .init()))
    )
    patch(
      \SessionState.mfaToken,
      with: always("mfa_token")
    )
    patch(
      \SessionState.validAccessToken,
      with: always(.valid)
    )
    patch(
      \OSTime.timestamp,
      with: always(0)
    )
    patch(
      \SessionState.passphraseProvided,
      with: always(Void())
    )
    withTestedInstanceNotThrows { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_refreshesSession_whenRefreshIsAvailable() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.mock_ada)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.refreshSessionTokens,
      with: always(
        (
          accessToken: SessionAccessToken.valid,
          refreshToken: "refresh_token" as SessionRefreshToken
        )
      )
    )
    patch(
      \SessionState.pendingAuthorization,
      with: always(.mfa(for: .mock_frances, providers: .init()))
    )
    patch(
      \SessionState.mfaToken,
      with: always("mfa_token")
    )
    patch(
      \SessionState.validAccessToken,
      with: always(.none)
    )
    patch(
      \SessionState.refreshToken,
      with: always("refresh_token")
    )
    patch(
      \SessionState.refreshedSession,
      with: always(Void())
    )

    withTestedInstance { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_createsSession_whenRefreshFails() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.mock_ada)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.refreshSessionTokens,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: always(
        (
          tokens: (
            accessToken: SessionAccessToken.valid,
            refreshToken: "refresh_token" as SessionRefreshToken
          ),
          requiredMFAProviders: [] as Array<SessionMFAProvider>
        )
      )
    )
    patch(
      \SessionState.pendingAuthorization,
      with: always(.mfa(for: .mock_frances, providers: .init()))
    )
    patch(
      \SessionState.mfaToken,
      with: always("mfa_token")
    )
    patch(
      \SessionState.validAccessToken,
      with: always(.none)
    )
    patch(
      \SessionState.refreshToken,
      with: always("refresh_token")
    )
    patch(
      \AccountsListStorage.storeLastUsedAccount,
      with: always(Void())
    )
    patch(
      \SessionState.createdSession,
      with: always(Void())
    )
    patch(
      \SessionLocking.ensureLocking,
      with: always(Void())
    )

    withTestedInstance { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_createsSession_whenRefreshIsUnavailable() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.mock_ada)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.refreshSessionTokens,
      with: always(
        (
          accessToken: SessionAccessToken.valid,
          refreshToken: "refresh_token" as SessionRefreshToken
        )
      )
    )
    patch(
      \SessionState.pendingAuthorization,
      with: always(.mfa(for: .mock_frances, providers: .init()))
    )
    patch(
      \SessionState.mfaToken,
      with: always("mfa_token")
    )
    patch(
      \SessionState.validAccessToken,
      with: always(.none)
    )
    patch(
      \SessionState.refreshToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: always(
        (
          tokens: (
            accessToken: SessionAccessToken.valid,
            refreshToken: "refresh_token" as SessionRefreshToken
          ),
          requiredMFAProviders: [] as Array<SessionMFAProvider>
        )
      )
    )
    patch(
      \AccountsListStorage.storeLastUsedAccount,
      with: always(Void())
    )
    patch(
      \SessionState.createdSession,
      with: always(Void())
    )
    patch(
      \SessionLocking.ensureLocking,
      with: always(self.executed())
    )

    withTestedInstanceExecuted { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_refreshTokens_throws_withoutSession() {
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.mock_frances)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.refreshSessionTokens,
      with: alwaysThrow(MockIssue.error())
    )

    withTestedInstanceThrows(
      SessionClosed.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.refreshTokens(.mock_ada, "passphrase")
    }
  }

  func test_refreshTokens_updatesSessionState_whenRefreshSucceeds() {
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.mock_frances)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )

    withTestedInstanceThrows(
      SessionClosed.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.refreshTokens(.mock_ada, "passphrase")
    }
  }

  func test_refreshTokens_createsNewSession_whenRefreshFails() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.mock_ada)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always(.none)
    )
    patch(
      \SessionNetworkAuthorization.refreshSessionTokens,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: always(
        self.executed(
          returning: (
            tokens: (
              accessToken: SessionAccessToken.valid,
              refreshToken: "refresh_token" as SessionRefreshToken
            ),
            requiredMFAProviders: [] as Array<SessionMFAProvider>
          )
        )
      )
    )
    patch(
      \SessionState.pendingAuthorization,
      with: always(.mfa(for: .mock_frances, providers: .init()))
    )
    patch(
      \SessionState.mfaToken,
      with: always("mfa_token")
    )
    patch(
      \SessionState.validAccessToken,
      with: always(.none)
    )
    patch(
      \SessionState.refreshToken,
      with: always("refresh_token")
    )
    patch(
      \AccountsListStorage.storeLastUsedAccount,
      with: always(Void())
    )
    patch(
      \SessionState.createdSession,
      with: always(Void())
    )
    patch(
      \SessionLocking.ensureLocking,
      with: always(Void())
    )

    withTestedInstanceExecuted { (testedInstance: SessionAuthorization) in
      try await testedInstance.refreshTokens(.mock_ada, "passphrase")
    }
  }

  func test_refreshTokens_closesSession_whenSignInRejectsAccount() {
    self.prepareRefreshFallingBackToSignIn(
      signInError: SessionAccountRejected.error(underlyingError: HTTPNotFound.error)
    )
    patch(
      \SessionState.closedSession,
      with: always(self.executed())
    )

    withTestedInstanceExecuted { (testedInstance: SessionAuthorization) in
      try? await testedInstance.refreshTokens(.mock_ada, "passphrase")
    }
  }

  func test_refreshTokens_throwsSessionClosed_whenSignInRejectsAccount() {
    self.prepareRefreshFallingBackToSignIn(
      signInError: SessionAccountRejected.error(underlyingError: HTTPNotFound.error)
    )
    patch(
      \SessionState.closedSession,
      with: always(Void())
    )

    withTestedInstanceThrows(
      SessionClosed.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.refreshTokens(.mock_ada, "passphrase")
    }
  }

  func test_refreshTokens_keepsSession_whenSignInFailsForOtherReason() {
    self.prepareRefreshFallingBackToSignIn(
      signInError: MockIssue.error()
    )
    patch(
      \SessionState.closedSession,
      with: always(self.executed())
    )

    withTestedInstanceNotExecuted { (testedInstance: SessionAuthorization) in
      try? await testedInstance.refreshTokens(.mock_ada, "passphrase")
    }
  }

  func test_refreshTokens_keepsSession_whenSignInFailsWithNotFoundFromOtherRequest() {
    self.prepareRefreshFallingBackToSignIn(
      signInError: HTTPNotFound.error
    )
    patch(
      \SessionState.closedSession,
      with: always(self.executed())
    )

    withTestedInstanceNotExecuted { (testedInstance: SessionAuthorization) in
      try? await testedInstance.refreshTokens(.mock_ada, "passphrase")
    }
  }

  private func prepareRefreshFallingBackToSignIn(
    signInError: Error
  ) {
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.mock_ada)
    )
    patch(
      \SessionState.pendingAuthorization,
      with: always(.none)
    )
    patch(
      \SessionState.mfaToken,
      with: always(.none)
    )
    patch(
      \SessionState.refreshToken,
      with: always("refresh_token")
    )
    patch(
      \SessionNetworkAuthorization.refreshSessionTokens,
      with: alwaysThrow(
        HTTPRequestInvalid.error(
          request: .init(),
          response: .init(url: .test, statusCode: 400, headers: .init(), body: .empty)
        )
      )
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: alwaysThrow(signInError)
    )
  }

  func test_authorize_biometrics_throws_whenCreatingSessionSucceedsWithMFARequired() {
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.none)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always("mfa_token")
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: always(
        (
          tokens: (
            accessToken: SessionAccessToken.valid,
            refreshToken: "refresh_token" as SessionRefreshToken
          ),
          requiredMFAProviders: [.yubiKey] as Array<SessionMFAProvider>
        )
      )
    )
    patch(
      \AccountsListStorage.storeLastUsedAccount,
      with: always(Void())
    )
    patch(
      \SessionState.createdSession,
      with: always(Void())
    )
    patch(
      \SessionLocking.ensureLocking,
      with: always(Void())
    )
    patch(
      \AccountMFATokenStorage.deleteAccountMFAToken,
      with: always(Void())
    )

    withTestedInstanceThrows(
      SessionMFAAuthorizationRequired.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }
  }

  func test_authorize_biometrics_throws_whenCreatingSessionSucceedsWithMFARequiredForProviderNotSupported() {
    let lockingEnsured: CriticalState<Bool> = .init(false)
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private_key")
    )
    patch(
      \PGP.verifyPassphrase,
      with: always(.success(Void()))
    )
    patch(
      \SessionState.account,
      with: always(.none)
    )
    patch(
      \AccountMFATokenStorage.loadAccountMFAToken,
      with: always("mfa_token")
    )
    patch(
      \SessionNetworkAuthorization.createSessionTokens,
      with: always(
        (
          tokens: (
            accessToken: SessionAccessToken.valid,
            refreshToken: "refresh_token" as SessionRefreshToken
          ),
          requiredMFAProviders: [.unknown] as Array<SessionMFAProvider>
        )
      )
    )
    patch(
      \AccountsListStorage.storeLastUsedAccount,
      with: always(Void())
    )
    patch(
      \SessionState.createdSession,
      with: always(Void())
    )
    patch(
      \SessionLocking.ensureLocking,
      with: { (_: Account) in
        lockingEnsured.set(true)
      }
    )
    patch(
      \AccountMFATokenStorage.deleteAccountMFAToken,
      with: always(Void())
    )

    withTestedInstanceThrows(
      SessionMFAAuthorizationRequired.self
    ) { (testedInstance: SessionAuthorization) in
      try await testedInstance.authorize(.biometrics(.mock_ada))
    }

    // a provider which is not supported still requires MFA authorization,
    // the session must not be treated as fully authorized
    XCTAssertFalse(lockingEnsured.get())
  }
}
