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
import Metadata
import Resources
import SharedUIComponents

internal final class PasskeyRegistrationViewController: ViewController {

  internal struct ViewState: Equatable, Sendable {

    internal var phase: Phase
  }

  internal enum Phase: Equatable, Sendable {

    /// Checking if passkeys can be created, the user can still cancel.
    case registering
    /// Generating the key and sending the resource, closing now could leave a passkey the relying party never gets.
    case saving
    /// Server or organisation settings do not allow passkeys.
    case unavailable(message: DisplayableString)
    /// Registration failed, nothing was stored.
    case failed(message: DisplayableString)
  }

  internal nonisolated let viewState: ViewStateSource<ViewState>

  private let context: Context
  private let features: Features
  private let autofillContext: AutofillExtensionContext
  private let passkeyCredentials: PasskeyCredentials
  // view re-creation must not register twice
  private var activated: Bool = false
  // failure shown to the user, reported to the system when the screen is closed
  private var failure: TheError?

  internal init(
    context: Context,
    features: Features
  ) throws {
    try features.ensureScope(SessionScope.self)
    self.context = context
    self.features = features.takeOwned()
    self.autofillContext = features.instance()
    self.passkeyCredentials = try features.instance()
    self.viewState = .init(
      initial: .init(
        phase: .registering
      )
    )
  }
}

extension PasskeyRegistrationViewController {

  internal typealias Context = PasskeyRegistrationRequest
}

extension PasskeyRegistrationViewController {

  internal final func activate() async {
    guard !self.activated else { return }
    self.activated = true
    await self.runRegistration()
  }

  private func runRegistration() async {
    do {
      try await self.register()
    }
    catch is CancellationError where Task.isCancelled {
      // the screen is closing, nothing is left to show;
      // never retried, the resource may already be stored on the server
      // and a second attempt would create another passkey
    }
    catch let error as MetadataPinnedKeyValidationError {
      // stays below the dialog, the way out when the key is not trusted
      self.showFailure(error)
      await presentMetadataPinnedKeyValidation(
        features: self.features,
        reason: error.reason,
        onTrustedKey: { [weak self] in
          await self?.registerWithTrustedKey()
        }
      )
    }
    catch {
      // also a cancellation coming from elsewhere, the saving screen has no close button
      self.showFailure(error)
    }
  }

  /// The key is checked before anything is sent, registering again cannot create a second passkey.
  private func registerWithTrustedKey() async {
    self.failure = .none
    self.viewState.update { (state: inout ViewState) in
      state.phase = .registering
    }
    await self.runRegistration()
  }

  private func showFailure(
    _ error: Error
  ) {
    let failure: TheError = error.logged()
    self.failure = failure
    let message: DisplayableString = failure.displayableMessage
    self.viewState.update { (state: inout ViewState) in
      state.phase = .failed(message: message)
    }
  }

  internal final func close() {
    self.autofillContext.cancelAndCloseExtension()
  }

  /// Closes the failure screen, the relying party is told that the registration failed.
  internal final func closeAfterFailure() {
    if let failure: TheError = self.failure {
      self.autofillContext.completeWithError(failure)
    }
    else {
      self.autofillContext.cancelAndCloseExtension()
    }
  }

  private func register() async throws {
    let availability: PasskeyAvailability
    do {
      availability = try await self.passkeyCredentials.availability()
    }
    catch is CancellationError {
      throw CancellationError()
    }
    catch {
      error.logged()
      availability = .available  // e.g. offline, registration refreshes and checks again
    }
    guard availability == .available
    else { return self.showUnavailable(availability) }

    self.viewState.update { (state: inout ViewState) in
      state.phase = .saving
    }

    let outcome: PasskeyRegistrationOutcome
    do {
      outcome = try await self.passkeyCredentials.register(
        .init(
          relyingPartyID: self.context.relyingPartyID,
          userName: self.context.userName,
          userHandle: self.context.userHandle,
          supportedAlgorithms: self.context.supportedAlgorithms,
          excludedCredentialIDs: self.context.excludedCredentialIDs,
          prf: self.context.prf
        )
      )
    }
    catch let error as PasskeyCredentialError {
      // refreshed data may reveal that the server or settings do not allow passkeys
      guard case .unavailable(let availability) = error.reason
      else { throw error }
      return self.showUnavailable(availability)
    }

    self.autofillContext.completeWithPasskeyRegistration(
      .init(
        relyingPartyID: self.context.relyingPartyID,
        clientDataHash: self.context.clientDataHash,
        credentialID: outcome.credentialID,
        attestationObject: outcome.attestationObject,
        prf: outcome.prf
      )
    )
  }

  private func showUnavailable(
    _ availability: PasskeyAvailability
  ) {
    let message: DisplayableString = PasskeyCredentialError.error(.unavailable(availability)).displayableMessage
    self.viewState.update { (state: inout ViewState) in
      state.phase = .unavailable(message: message)
    }
  }
}
