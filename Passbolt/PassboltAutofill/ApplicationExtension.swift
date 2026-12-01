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

import AuthenticationServices
import CommonModels
import Commons
import Crypto
import Display
import Features
import PassboltExtension
import SwiftUI

import struct CryptoKit.SymmetricKey
import class AuthenticationServices.ASAuthorizationPlatformPublicKeyCredentialDescriptor
import struct AuthenticationServices.ASCOSEAlgorithmIdentifier
import class AuthenticationServices.ASCredentialProviderViewController
import class AuthenticationServices.ASCredentialServiceIdentifier
import struct AuthenticationServices.ASExtensionError
import class AuthenticationServices.ASOneTimeCodeCredential
import class AuthenticationServices.ASPasskeyAssertionCredential
import class AuthenticationServices.ASPasskeyCredentialIdentity
import class AuthenticationServices.ASPasskeyCredentialRequest
import class AuthenticationServices.ASPasskeyCredentialRequestParameters
import class AuthenticationServices.ASPasskeyRegistrationCredential

import struct Foundation.Data

@MainActor
internal final class ApplicationExtension {

  private let ui: UI
  private let features: Features
  private let requestedServiceIdentifiers:
    CriticalState<[AutofillExtensionContext.ServiceIdentifier]>
  private let request: CriticalState<AutofillExtensionContext.Request>
  private let rootViewControllerRef: WeakRef<ASCredentialProviderViewController>
  private var isInitialized: Bool = false

  @MainActor internal init(rootViewController: ASCredentialProviderViewController) {
    let requestedServiceIdentifiers:
      CriticalState<[AutofillExtensionContext.ServiceIdentifier]> = .init(
        .init()
      )
    let request: CriticalState<AutofillExtensionContext.Request> = .init(.list(.password))
    let rootViewControllerRef: WeakRef<ASCredentialProviderViewController> = .init()
    rootViewControllerRef.value = rootViewController
    let features: Features = FeaturesFactory {
      (registry: inout FeaturesRegistry) in
      registry.usePassboltFeatures()
      registry.usePassboltInitialization()
      registry.use(
        ConfigurationExtensionContext(
          completeExtensionConfiguration: {
            rootViewControllerRef.value?
              .extensionContext
              .completeExtensionConfigurationRequest()
          }
        )
      )
      registry.use(
        AutofillExtensionContext(
          completeWithCredential: { credential in
            rootViewControllerRef.value?
              .extensionContext
              .completeRequest(
                withSelectedCredential: .init(
                  user: credential.user,
                  password: credential.password
                ),
                completionHandler: nil
              )
          },
          completeWithOneTimeCode: { code in
            // One-time code requests are issued by the system only from iOS 18.
            guard #available(iOS 18.0, *)
            else {
              rootViewControllerRef.value?
                .extensionContext
                .cancelRequest(withError: ASExtensionError(.failed))
              return
            }
            rootViewControllerRef.value?
              .extensionContext
              .completeOneTimeCodeRequest(
                using: ASOneTimeCodeCredential(code: code),
                completionHandler: nil
              )
          },
          completeWithPasskeyRegistration: { (result: PasskeyRegistrationResult) in
            rootViewControllerRef.value?
              .extensionContext
              .completeRegistrationRequest(
                using: ASPasskeyRegistrationCredential.make(from: result),
                completionHandler: nil
              )
          },
          completeWithPasskeyAssertion: { (result: PasskeyAssertionResult) in
            rootViewControllerRef.value?
              .extensionContext
              .completeAssertionRequest(
                using: ASPasskeyAssertionCredential.make(from: result),
                completionHandler: nil
              )
          },
          completeWithError: { (error: TheError) in
            error.logged()
            // the system expects errors from the AuthenticationServices domain only
            let extensionError: ASExtensionError
            if #available(iOS 18.0, *), error.isPasskeyExcludedCredentialMatch {
              // the relying party receives InvalidStateError, as from any authenticator holding the credential
              extensionError = ASExtensionError(.matchedExcludedCredential)
            }
            else {
              extensionError = ASExtensionError(.failed)
            }
            rootViewControllerRef.value?
              .extensionContext
              .cancelRequest(withError: extensionError)
          },
          cancelAndCloseExtension: {
            rootViewControllerRef.value?
              .extensionContext
              .cancelRequest(withError: ASExtensionError(.userCanceled))
          },
          requestedServiceIdentifiers: {
            requestedServiceIdentifiers.get(\.self)
          },
          request: {
            request.get(\.self)
          }
        )
      )
      registry.useLiveDisplay()
      registry.useResourceEditNavigation()
      registry.useLiveNavigationToOTPEditForm()
      registry.useLiveNavigationToOTPScanning()
      registry.useLiveNavigationToOTPScanningSuccess()
      registry.useLiveNavigationToOTPEditForm()
      registry.useLiveNavigationToOTPEditAdvancedForm()
      registry.useLiveNavigationToOTPAttachSelectionList()
    }
    self.ui = UI(
      features: features
    )
    self.features = features
    self.requestedServiceIdentifiers = requestedServiceIdentifiers
    self.request = request
    self.rootViewControllerRef = rootViewControllerRef
  }
}

extension ApplicationExtension {

  @MainActor internal func updateRootViewController(
    _ rootViewController: ASCredentialProviderViewController
  ) {
    self.rootViewControllerRef.value = rootViewController
    self.requestedServiceIdentifiers.access { identifiers in
      identifiers = .init()
    }
    self.request.set(.list(.password))
    setupSnackBarMessages(within: rootViewController.view)
  }

  @MainActor internal func initialize() {
    guard !self.isInitialized else { return }
    self.isInitialized = true
    do {
      try self.features
        .instance(of: Initialization.self)
        .initialize()
    } catch {
      error
        .asTheError()
        .asFatalError()
    }
  }

  /// - Parameter pickedRecordIdentifier: Record identifier of the credential picked in the QuickType bar
  ///   or the system sheet, the list is shown when it is missing or has an unknown format.
  internal func requestSuggestions(
    for identifiers: [ASCredentialServiceIdentifier],
    credentialKind: AutofillExtensionContext.CredentialKind = .password,
    pickedRecordIdentifier: String? = .none
  ) {
    if let record: CredentialRecordIdentifier = pickedRecordIdentifier.flatMap(
      CredentialRecordIdentifier.init(rawValue:)
    ) {
      self.request.set(.picked(credentialKind, record))
    }
    else {
      self.request.set(.list(credentialKind))
    }
    self.requestedServiceIdentifiers.access { requestedIdentifiers in
      requestedIdentifiers =
        identifiers
        .map { identifier in
          AutofillExtensionContext.ServiceIdentifier(
            rawValue: identifier.identifier
          )
        }
    }
  }

  /// Passkey requested in the system passkey sheet, replaces the request set by `requestSuggestions`.
  internal func requestPasskey(
    _ passkeyRequest: PasskeyRequest
  ) {
    self.request.set(.passkey(passkeyRequest))
  }

  /// Passkey sign in waiting while the credential list was requested, replaces the request set by
  /// `requestSuggestions`. Passwords are listed together with passkeys able to sign in.
  internal func requestPasswordOrPasskey(
    _ assertionRequest: PasskeyAssertionRequest
  ) {
    self.request.set(.passwordOrPasskey(assertionRequest))
  }

  internal func prepareCredentialList() {
    self.ui.prepareCredentialList()
  }

  internal func prepareInterfaceForExtensionConfiguration() {
    self.ui.prepareInterfaceForExtensionConfiguration()
  }

  @MainActor internal func makeRootHostingController() -> UIViewController {
    do {
      let rootNavigation: RootNavigation = try features.instance()
      return UIHostingController(
        rootView: RootView(rootState: rootNavigation.state) { EmptyView() }
      )
    }
    catch {
      error
        .asTheError()
        .asFatalError()
    }
  }
}

// MARK: - Passkeys

extension PasskeyRegistrationRequest {

  /// Registration request of the system passkey sheet, nil when the passkey identity is incomplete.
  internal init?(
    _ request: ASPasskeyCredentialRequest
  ) {
    guard
      let identity: ASPasskeyCredentialIdentity = request.credentialIdentity as? ASPasskeyCredentialIdentity,
      !identity.relyingPartyIdentifier.isEmpty,
      !identity.userHandle.isEmpty
    else { return nil }
    let excludedCredentialIDs: Array<Data>
    if #available(iOS 18.0, *) {
      excludedCredentialIDs = (request.excludedCredentials ?? .init())
        .map { (descriptor: ASAuthorizationPlatformPublicKeyCredentialDescriptor) -> Data in
          descriptor.credentialID
        }
    }
    else {
      excludedCredentialIDs = .init()
    }
    let prf: PasskeyPRFRegistrationInput?
    if #available(iOS 18.0, *),
      case .registration(let extensionInput) = request.extensionInput,
      let prfInput: ASAuthorizationPublicKeyCredentialPRFRegistrationInput = extensionInput.prf
    {
      prf = .init(salts: prfInput.inputValues.map(PasskeyPRFSalts.init(_:)))
    }
    else {
      prf = .none  // not requested, or no extension support before iOS 18
    }
    let requiresLargeBlob: Bool
    if #available(iOS 18.0, *),
      case .registration(let extensionInput) = request.extensionInput,
      extensionInput.largeBlob?.supportRequirement == .required
    {
      requiresLargeBlob = true
    }
    else {
      requiresLargeBlob = false  // preferred or not requested, unknown before iOS 18
    }
    self.init(
      relyingPartyID: identity.relyingPartyIdentifier,
      userName: identity.userName,
      userHandle: identity.userHandle,
      clientDataHash: request.clientDataHash,
      supportedAlgorithms: request.supportedAlgorithms.map { (algorithm: ASCOSEAlgorithmIdentifier) -> Int in
        algorithm.rawValue
      },
      excludedCredentialIDs: excludedCredentialIDs,
      prf: prf,
      requiresLargeBlob: requiresLargeBlob
    )
  }
}

extension PasskeyAssertionRequest {

  /// Passkey picked in the system sheet, the request is limited to that passkey.
  internal init?(
    _ request: ASPasskeyCredentialRequest
  ) {
    guard
      let identity: ASPasskeyCredentialIdentity = request.credentialIdentity as? ASPasskeyCredentialIdentity,
      !identity.relyingPartyIdentifier.isEmpty
    else { return nil }
    let prf: PasskeyPRFAssertionInput?
    if #available(iOS 18.0, *),
      case .assertion(let extensionInput) = request.extensionInput
    {
      prf = .init(extensionInput.prf)
    }
    else {
      prf = .none  // not requested, or no extension support before iOS 18
    }
    self.init(
      relyingPartyID: identity.relyingPartyIdentifier,
      clientDataHash: request.clientDataHash,
      allowedCredentialIDs: [identity.credentialID],
      recordIdentifier: identity.recordIdentifier.flatMap(CredentialRecordIdentifier.init(rawValue:)),
      prf: prf
    )
  }

  /// Passkey sign in waiting without a specific passkey picked, i.e. Passbolt picked in the passkey sheet
  /// or the credential list opened from the keyboard on a page with passkey autofill.
  internal init(
    _ parameters: ASPasskeyCredentialRequestParameters
  ) {
    let prf: PasskeyPRFAssertionInput?
    if #available(iOS 18.0, *) {
      prf = .init(parameters.extensionInput?.prf)
    }
    else {
      prf = .none  // no extension support before iOS 18
    }
    self.init(
      relyingPartyID: parameters.relyingPartyIdentifier,
      clientDataHash: parameters.clientDataHash,
      // passed unchanged: dropping entries could turn a restricted request into "any passkey"
      allowedCredentialIDs: parameters.allowedCredentials,
      recordIdentifier: .none,
      prf: prf
    )
  }
}

// MARK: - Passkey PRF

// Salts are passed to the shared code as given by the relying party,
// `PasskeyAuthenticator.evaluatePRF` applies the WebAuthn salt mapping itself.

@available(iOS 18.0, *)
extension PasskeyPRFSalts {

  fileprivate init(
    _ values: ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues
  ) {
    self.init(
      first: values.saltInput1,
      second: values.saltInput2
    )
  }
}

@available(iOS 18.0, *)
extension PasskeyPRFAssertionInput {

  /// Nil when the relying party did not ask for PRF.
  fileprivate init?(
    _ input: ASAuthorizationPublicKeyCredentialPRFAssertionInput?
  ) {
    guard let input: ASAuthorizationPublicKeyCredentialPRFAssertionInput = input
    else { return nil }
    self.init(
      salts: input.inputValues.map(PasskeyPRFSalts.init(_:)),
      perCredentialSalts: (input.perCredentialInputValues ?? [:])
        .mapValues(PasskeyPRFSalts.init(_:))
    )
  }
}

extension ASPasskeyRegistrationCredential {

  fileprivate static func make(
    from result: PasskeyRegistrationResult
  ) -> ASPasskeyRegistrationCredential {
    if #available(iOS 18.0, *), let prf: PasskeyPRFRegistrationOutput = result.prf {
      let prfOutput: ASAuthorizationPublicKeyCredentialPRFRegistrationOutput
      if let output: PasskeyPRFOutput = prf.output {
        prfOutput = .init(
          first: SymmetricKey(data: output.first),
          second: output.second.map { (second: Data) -> SymmetricKey in
            SymmetricKey(data: second)
          }
        )
      }
      else {
        prfOutput = .supported  // no salts given, only the support is reported
      }
      return ASPasskeyRegistrationCredential(
        relyingParty: result.relyingPartyID,
        clientDataHash: result.clientDataHash,
        credentialID: result.credentialID,
        attestationObject: result.attestationObject,
        extensionOutput: ASPasskeyRegistrationCredentialExtensionOutput(
          largeBlob: .none,
          prf: prfOutput
        )
      )
    }
    else {
      return ASPasskeyRegistrationCredential(
        relyingParty: result.relyingPartyID,
        clientDataHash: result.clientDataHash,
        credentialID: result.credentialID,
        attestationObject: result.attestationObject
      )
    }
  }
}

extension ASPasskeyAssertionCredential {

  fileprivate static func make(
    from result: PasskeyAssertionResult
  ) -> ASPasskeyAssertionCredential {
    if #available(iOS 18.0, *), let prfOutput: PasskeyPRFOutput = result.prfOutput {
      return ASPasskeyAssertionCredential(
        userHandle: result.userHandle,
        relyingParty: result.relyingPartyID,
        signature: result.signature,
        clientDataHash: result.clientDataHash,
        authenticatorData: result.authenticatorData,
        credentialID: result.credentialID,
        extensionOutput: ASPasskeyAssertionCredentialExtensionOutput(
          largeBlob: .none,
          prf: ASAuthorizationPublicKeyCredentialPRFAssertionOutput(
            first: SymmetricKey(data: prfOutput.first),
            second: prfOutput.second.map { (second: Data) -> SymmetricKey in
              SymmetricKey(data: second)
            }
          )
        )
      )
    }
    else {
      return ASPasskeyAssertionCredential(
        userHandle: result.userHandle,
        relyingParty: result.relyingPartyID,
        signature: result.signature,
        clientDataHash: result.clientDataHash,
        authenticatorData: result.authenticatorData,
        credentialID: result.credentialID
      )
    }
  }
}

/// Mutable weak reference wrapper used to allow closures
/// to read the current root view controller without
/// capturing a specific instance.
@MainActor
private final class WeakRef<T: AnyObject> {

  fileprivate weak var value: T?

  fileprivate init() {
    self.value = .none
  }
}
