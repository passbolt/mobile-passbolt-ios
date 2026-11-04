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
import Display
import OSFeatures
import Session
import SessionData
import SharedUIComponents

internal final class AutofillRootViewController: ViewController {

  private static let sessionSubscriptionTask: CriticalState<Task<Void, Never>?> = .init(.none)

  private let accounts: Accounts
  private let session: Session
  private let sessionConfigurationLoader: SessionConfigurationLoader
  private let navigationRestoration: NavigationRestoration
  private let restorationAccount: CriticalState<Account?> = .init(.none)
  // picked credential is completed at most once per extension invocation
  private let pickedRecordConsumed: CriticalState<Bool> = .init(false)
  // passkey registration is started at most once per extension invocation, it writes to the server
  private let passkeyRegistrationStarted: CriticalState<Bool> = .init(false)

  private let features: Features

  @MainActor public init(
    context: Void,
    features: Features
  ) throws {
    self.features = features

    self.accounts = try features.instance()
    self.session = try features.instance()
    self.sessionConfigurationLoader = try features.instance()
    self.navigationRestoration = try features.instance()
  }
}

extension AutofillRootViewController {

  /// Credential picked before the extension was launched, none when the list was requested.
  private func pickedRecord() -> CredentialRecordIdentifier? {
    let autofillContext: AutofillExtensionContext = self.features.instance()
    guard case .picked(_, let record) = autofillContext.request()
    else { return .none }
    return record
  }

  /// Account owning the credential picked in the QuickType bar or the system sheet, passkeys included.
  internal func pickedAccountID() -> Account.LocalID? {
    if let record: CredentialRecordIdentifier = self.pickedRecord() {
      return record.accountID
    }
    else if let request: PasskeyAssertionRequest = self.passkeyAssertionRequest() {
      return request.recordIdentifier?.accountID
    }
    else {
      return .none
    }
  }

  /// Passkey sign in requested in the system sheet, none for other requests.
  internal func passkeyAssertionRequest() -> PasskeyAssertionRequest? {
    let autofillContext: AutofillExtensionContext = self.features.instance()
    guard case .passkey(.assertion(let request)) = autofillContext.request()
    else { return .none }
    return request
  }

  /// Passkey picked in the system sheet, signed without a selection screen.
  /// None when Passbolt was picked without a passkey, the resources list limited to passkeys is shown then.
  internal func pickedPasskeyAssertionRequest() -> PasskeyAssertionRequest? {
    guard
      let request: PasskeyAssertionRequest = self.passkeyAssertionRequest(),
      request.recordIdentifier != .none
    else { return .none }
    return request
  }

  /// Picked credential to complete for the authorized account, returned only once per extension invocation.
  /// Any later authorization, or an authorization of another account, shows the list.
  internal func takePickedRecord(
    for account: Account
  ) -> CredentialRecordIdentifier? {
    let alreadyConsumed: Bool = self.pickedRecordConsumed.access { (consumed: inout Bool) -> Bool in
      defer { consumed = true }
      return consumed
    }
    guard
      !alreadyConsumed,
      let record: CredentialRecordIdentifier = self.pickedRecord(),
      record.accountID == account.localID
    else { return .none }
    return record
  }

  /// Passkey registration requested in the system sheet, none for other requests.
  internal func passkeyRegistrationRequest() -> PasskeyRegistrationRequest? {
    let autofillContext: AutofillExtensionContext = self.features.instance()
    guard case .passkey(.registration(let request)) = autofillContext.request()
    else { return .none }
    return request
  }

  /// True only the first time it is called, any later authorization must not register again.
  internal func startPasskeyRegistration() -> Bool {
    self.passkeyRegistrationStarted.access { (started: inout Bool) -> Bool in
      defer { started = true }
      return !started
    }
  }

  /// Account authorized first: the one owning the picked credential,
  /// otherwise the last used one or the only stored one.
  internal static func initialAccount(
    storedAccounts: Array<AccountWithProfile>,
    pickedAccountID: Account.LocalID?,
    lastUsedAccount: AccountWithProfile?
  ) -> AccountWithProfile? {
    if let pickedAccount: AccountWithProfile = storedAccounts.first(where: { (account: AccountWithProfile) -> Bool in
      account.account.localID == pickedAccountID
    }) {
      return pickedAccount
    }
    else if let lastUsedAccount: AccountWithProfile = lastUsedAccount {
      return lastUsedAccount
    }
    else if storedAccounts.count == 1, let singleAccount: AccountWithProfile = storedAccounts.first {
      return singleAccount
    }
    else {
      return .none
    }
  }

  @Sendable internal final func activate() async {
    // Close any existing session to ensure fresh authorization
    // produces a new `.authorized` event on re-invocation.
    await self.session.close(.none)

    let storedAccounts: Array<AccountWithProfile> = accounts.storedAccounts()

    if storedAccounts.isEmpty {
      await consumingErrors {
        let navigationToNoAccounts: NavigationToNoAccounts = try await features.instance()
        try await navigationToNoAccounts.perform()
      }
    }
    else {
      let initialAccount: AccountWithProfile? = Self.initialAccount(
        storedAccounts: storedAccounts,
        pickedAccountID: self.pickedAccountID(),
        lastUsedAccount: accounts.lastUsedAccount()
      )

      await consumingErrors {
        let navigationToAccountSelection: NavigationToAccountSelection = try await features.instance()
        try await navigationToAccountSelection.perform(
          context: .signIn
        )
        if let account: AccountWithProfile = initialAccount {
          let navigationToAuthorization: NavigationToAuthorization = try await features.instance()
          try await navigationToAuthorization.perform(
            context: account.account
          )
        }
      }
    }

    Self.sessionSubscriptionTask.access { task in
      task?.cancel()
      task = Task {
        do {
          try await SessionStateChangeEvent.subscribe { (event: SessionStateChangeEvent) async throws in
            switch event {
            case .authorized(let account):
              if let restorationAccount: Account = self.restorationAccount.get(),
                restorationAccount == account,
                try await self.navigationRestoration.canRestore()
              {
                self.restorationAccount.set(.none)
                try await self.navigationRestoration.restore()
              }
              else {
                let features: Features = try await self.features
                  .branchIfNeeded(scope: AccountScope.self, context: account)
                  .branchIfNeeded(
                    scope: SessionScope.self,
                    context: .init(
                      account: account,
                      configuration: await self.sessionConfigurationLoader.sessionConfiguration()
                    )
                  )
                if let registration: PasskeyRegistrationRequest = await self.passkeyRegistrationRequest() {
                  guard await self.startPasskeyRegistration()
                  else {
                    let autofillContext: AutofillExtensionContext = await self.features.instance()
                    return await autofillContext.completeWithError(
                      InternalInconsistency
                        .error("Passkey registration already started")
                    )
                  }
                  let navigationToPasskeyRegistration: NavigationToPasskeyRegistration =
                    try await features.instance()
                  try await navigationToPasskeyRegistration.perform(context: registration)
                }
                else if let assertion: PasskeyAssertionRequest = await self.pickedPasskeyAssertionRequest() {
                  let navigationToPasskeyAssertion: NavigationToPasskeyAssertion = try await features.instance()
                  try await navigationToPasskeyAssertion.perform(context: assertion)
                }
                else if let record: CredentialRecordIdentifier = await self.takePickedRecord(for: account) {
                  let navigationToPickedCredential: NavigationToPickedCredential = try await features.instance()
                  try await navigationToPickedCredential.perform(context: record.resourceID)
                }
                else {
                  let navigationToHome: NavigationToHome = try await features.instance()
                  try await navigationToHome.perform(
                    context: .init(
                      account: account,
                      configuration: self.sessionConfigurationLoader.sessionConfiguration()
                    )
                  )
                }
              }
            case .requestedPassphrase(let account):
              self.restorationAccount.set(account)

              await consumingErrors {
                try await self.navigationRestoration.saveCurrent()
                let navigationToAccountSelection: NavigationToAccountSelection = try await self.features.instance()
                try await navigationToAccountSelection.perform(
                  context: .signIn
                )

                let navigationToAuthorization: NavigationToAuthorization = try await self.features.instance()
                try await navigationToAuthorization.perform(context: account)

              }

            case .requestedMFA(_, let providers):
              await self.features.navigateToMFAAuthorizationCatching(providers: providers)

            case .closed:
              self.restorationAccount.set(.none)
              if self.accounts.storedAccounts().isEmpty {
                let navigateToNoAccounts: NavigationToNoAccounts = try await self.features.instance()
                try await navigateToNoAccounts.perform()
              }
              else {
                await consumingErrors {
                  try await self.navigationRestoration.saveCurrent()
                  let navigationToAccountSelection: NavigationToAccountSelection = try await self.features.instance()
                  try await navigationToAccountSelection.perform(
                    context: .signIn
                  )
                }
              }
            }
          }
        }
        catch is CancellationError {
          // Expected when a new controller's activate() cancels this subscription
        }
        catch {
          error
            .asTheError()
            .asFatalError(message: "Session monitoring broken.")
        }
      }
    }
  }
}
