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

import class AuthenticationServices.ASCredentialProviderViewController
import protocol AuthenticationServices.ASCredentialRequest
import class AuthenticationServices.ASCredentialServiceIdentifier
import struct AuthenticationServices.ASExtensionError
import class AuthenticationServices.ASPasskeyCredentialRequest
import class AuthenticationServices.ASPasskeyCredentialRequestParameters
import Commons
import Foundation.NSCoder
import PassboltExtension
import UIKit

@objc(RootViewController)
@MainActor internal final class RootViewController: ASCredentialProviderViewController {

  // Not using lazy var - super.init() may trigger viewDidLoad() before
  // the lazy var backing storage is finalized, causing double initialization.
  @MainActor private var applicationExtension: ApplicationExtension?

  @MainActor internal init() {
    super.init(nibName: nil, bundle: nil)
    let appExtension: ApplicationExtension = .init(rootViewController: self)
    self.applicationExtension = appExtension
    appExtension.initialize()
    let rootHostingController: UIViewController = appExtension.makeRootHostingController()
    rootHostingController.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    rootHostingController.view.frame = view.bounds
    addChild(rootHostingController)
    view.addSubview(rootHostingController.view)
    rootHostingController.didMove(toParent: self)
  }

  @available(*, unavailable)
  internal required init?(coder: NSCoder) {
    unreachable(#function)
  }

  @MainActor override internal func prepareCredentialList(
    for serviceIdentifiers: Array<ASCredentialServiceIdentifier>
  ) {
    guard let applicationExtension: ApplicationExtension = self.applicationExtension
    else { return }
    applicationExtension
      .requestSuggestions(for: serviceIdentifiers)
    applicationExtension
      .prepareCredentialList()
  }

  @available(iOS 18.0, *)
  @MainActor override internal func prepareOneTimeCodeCredentialList(
    for serviceIdentifiers: Array<ASCredentialServiceIdentifier>
  ) {
    guard let applicationExtension: ApplicationExtension = self.applicationExtension
    else { return }
    applicationExtension
      .requestSuggestions(for: serviceIdentifiers, credentialKind: .oneTimeCode)
    applicationExtension
      .prepareCredentialList()
  }

  /// Credential list requested while the relying party waits for a passkey sign in.
  ///
  /// The system calls it not only when the user picked Passbolt in the passkey sheet, but also
  /// when the user opened the credential list from the keyboard on a page using passkey autofill
  /// (WebAuthn conditional mediation, i.e. `autocomplete="username webauthn"`). Both cases look the same here,
  /// so passwords are listed together with passkeys able to sign in - a passkey-only list would be empty
  /// for accounts without passkeys for the relying party.
  @MainActor override internal func prepareCredentialList(
    for serviceIdentifiers: Array<ASCredentialServiceIdentifier>,
    requestParameters: ASPasskeyCredentialRequestParameters
  ) {
    guard let applicationExtension: ApplicationExtension = self.applicationExtension
    else { return }
    let request: PasskeyAssertionRequest = .init(requestParameters)
    applicationExtension
      .requestSuggestions(for: serviceIdentifiers)
    if request.isWithinLimits {
      applicationExtension
        .requestPasswordOrPasskey(request)
    }  // else only passwords are listed, the passkey request can not be answered
    applicationExtension
      .prepareCredentialList()
  }

  /// Relying party asked to create a passkey in Passbolt.
  @MainActor override internal func prepareInterface(
    forPasskeyRegistration registrationRequest: any ASCredentialRequest
  ) {
    guard
      let applicationExtension: ApplicationExtension = self.applicationExtension,
      let passkeyRequest: ASPasskeyCredentialRequest = registrationRequest as? ASPasskeyCredentialRequest,
      let request: PasskeyRegistrationRequest = .init(passkeyRequest),
      request.acceptsES256,
      request.isWithinLimits,
      request.requiresLargeBlob == false
    else {
      return self.extensionContext.cancelRequest(withError: ASExtensionError(.failed))
    }
    applicationExtension
      .requestSuggestions(for: [passkeyRequest.credentialIdentity.serviceIdentifier])
    applicationExtension
      .requestPasskey(.registration(request))
    applicationExtension
      .prepareCredentialList()
  }

  @MainActor override internal func provideCredentialWithoutUserInteraction(
    for credentialRequest: any ASCredentialRequest
  ) {
    // Vault access always requires authorization, the system will call
    // prepareInterfaceToProvideCredential(for:) with the same request.
    self.extensionContext
      .cancelRequest(withError: ASExtensionError(.userInteractionRequired))
  }

  @MainActor override internal func prepareInterfaceToProvideCredential(
    for credentialRequest: any ASCredentialRequest
  ) {
    guard let applicationExtension: ApplicationExtension = self.applicationExtension
    else { return }
    let serviceIdentifier: ASCredentialServiceIdentifier = credentialRequest.credentialIdentity.serviceIdentifier
    let recordIdentifier: String? = credentialRequest.credentialIdentity.recordIdentifier
    if let passkeyRequest: ASPasskeyCredentialRequest = credentialRequest as? ASPasskeyCredentialRequest {
      guard
        let request: PasskeyAssertionRequest = .init(passkeyRequest),
        request.isWithinLimits
      else {
        return self.extensionContext.cancelRequest(withError: ASExtensionError(.failed))
      }
      applicationExtension
        .requestSuggestions(for: [serviceIdentifier])
      applicationExtension
        .requestPasskey(.assertion(request))
    }
    else if #available(iOS 18.0, *), credentialRequest.type == .oneTimeCode {
      applicationExtension
        .requestSuggestions(
          for: [serviceIdentifier],
          credentialKind: .oneTimeCode,
          pickedRecordIdentifier: recordIdentifier
        )
    }
    else {
      applicationExtension
        .requestSuggestions(
          for: [serviceIdentifier],
          pickedRecordIdentifier: recordIdentifier
        )
    }
    applicationExtension
      .prepareCredentialList()
  }

  @MainActor override internal func prepareInterfaceForExtensionConfiguration() {
    guard let applicationExtension: ApplicationExtension = self.applicationExtension
    else { return }
    applicationExtension
      .prepareInterfaceForExtensionConfiguration()
  }
}
