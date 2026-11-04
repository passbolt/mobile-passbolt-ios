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

import Display
import FeatureScopes
import Resources

/// Signs the passkey picked in the system sheet after unlock, without a selection screen.
/// Passbolt picked in the sheet without a passkey shows the resources list limited to passkeys instead.
internal final class PasskeyAssertionViewController: ViewController {

  internal struct ViewState: Equatable, Sendable {

    internal var relyingPartyID: String
    /// Signing the passkey picked in the system sheet, the whole screen is covered.
    internal var loading: Bool
    internal var message: String?
  }

  internal nonisolated let viewState: ViewStateSource<ViewState>

  private let context: Context
  // keeps the session container alive, it is not retained elsewhere after navigation
  private let features: Features
  private let account: Account
  private let autofillContext: AutofillExtensionContext
  // view re-creation must not sign twice
  private var activated: Bool = false

  internal init(
    context: Context,
    features: Features
  ) throws {
    try features.ensureScope(SessionScope.self)
    self.context = context
    self.features = features.takeOwned()
    self.account = try features.sessionAccount()
    self.autofillContext = features.instance()
    self.viewState = .init(
      initial: .init(
        relyingPartyID: context.relyingPartyID,
        loading: true,
        message: .none
      )
    )
  }
}

extension PasskeyAssertionViewController {

  internal typealias Context = PasskeyAssertionRequest
}

extension PasskeyAssertionViewController {

  internal final func activate() async {
    guard !self.activated else { return }
    self.activated = true
    do {
      guard let record: CredentialRecordIdentifier = self.context.recordIdentifier
      else {
        throw
          InternalInconsistency
          .error("Passkey sign in without a picked passkey")
      }
      guard record.accountID == self.account.localID
      else { throw PasskeyCredentialError.error(.otherAccount) }
      // no refresh, signing fetches the secret from the server
      // which fails for passkeys deleted or unshared since the last refresh
      try await self.autofillContext.completePasskeyAssertion(
        self.context,
        with: record.resourceID,
        using: self.features
      )
    }
    catch is CancellationError {
      // extension closed by the user, the system cancels the request
      self.activated = false
    }
    catch {
      let message: String = error.logged().displayableMessage.string()
      self.viewState.update { (state: inout ViewState) in
        state.loading = false
        state.message = message
      }
    }
  }

  internal final func cancel() {
    self.autofillContext.cancelAndCloseExtension()
  }
}
