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
import CommonModels
import Features
import Resources

import struct Foundation.URL

public struct AutofillExtensionContext: Sendable {

  public var completeWithCredential: @MainActor (Credential) -> Void
  public var completeWithOneTimeCode: @MainActor (String) -> Void
  public var completeWithPasskeyRegistration: @MainActor (PasskeyRegistrationResult) -> Void
  public var completeWithPasskeyAssertion: @MainActor (PasskeyAssertionResult) -> Void
  public var completeWithError: @MainActor (TheError) -> Void
  public var cancelAndCloseExtension: @MainActor () -> Void
  public var requestedServiceIdentifiers: @MainActor () -> Array<ServiceIdentifier>
  /// What the system asked for in the current extension invocation.
  public var request: @MainActor () -> Request

  public init(
    completeWithCredential: @escaping @MainActor (Credential) -> Void,
    completeWithOneTimeCode: @escaping @MainActor (String) -> Void,
    completeWithPasskeyRegistration: @escaping @MainActor (PasskeyRegistrationResult) -> Void,
    completeWithPasskeyAssertion: @escaping @MainActor (PasskeyAssertionResult) -> Void,
    completeWithError: @escaping @MainActor (TheError) -> Void,
    cancelAndCloseExtension: @escaping @MainActor () -> Void,
    requestedServiceIdentifiers: @escaping @MainActor () -> Array<ServiceIdentifier>,
    request: @escaping @MainActor () -> Request
  ) {
    self.completeWithCredential = completeWithCredential
    self.completeWithOneTimeCode = completeWithOneTimeCode
    self.completeWithPasskeyRegistration = completeWithPasskeyRegistration
    self.completeWithPasskeyAssertion = completeWithPasskeyAssertion
    self.completeWithError = completeWithError
    self.cancelAndCloseExtension = cancelAndCloseExtension
    self.requestedServiceIdentifiers = requestedServiceIdentifiers
    self.request = request
  }
}

extension AutofillExtensionContext {

  public enum ServiceIdentifierTag {}
  public typealias ServiceIdentifier = Tagged<String, ServiceIdentifierTag>

  /// Kind of credential requested by the system for the current autofill session.
  public enum CredentialKind: Sendable {

    /// Username and password pair.
    case password
    /// One-time code (TOTP).
    case oneTimeCode
    /// Passkey (WebAuthn credential).
    case passkey
  }

  /// Request of the current extension invocation.
  public enum Request: Sendable, Equatable {

    /// Credential picked by the user from a list filtered by the requested service identifiers.
    case list(CredentialKind)
    /// Credential already picked by the user in the QuickType bar or the system sheet,
    /// completed without showing the list.
    case picked(CredentialKind, CredentialRecordIdentifier)
    /// Passkey registration or sign in requested in the system passkey sheet.
    case passkey(PasskeyRequest)

    public var credentialKind: CredentialKind {
      switch self {
      case .list(let kind), .picked(let kind, _):
        return kind

      case .passkey:
        return .passkey
      }
    }
  }

  public struct Credential: Sendable {

    public let user: String
    public let password: String

    public init(
      user: String,
      password: String
    ) {
      self.user = user
      self.password = password
    }
  }
}

extension AutofillExtensionContext: StaticFeature {

  #if DEBUG
  public static var placeholder: Self {
    Self(
      completeWithCredential: unimplemented1(),
      completeWithOneTimeCode: unimplemented1(),
      completeWithPasskeyRegistration: unimplemented1(),
      completeWithPasskeyAssertion: unimplemented1(),
      completeWithError: unimplemented1(),
      cancelAndCloseExtension: unimplemented0(),
      requestedServiceIdentifiers: unimplemented0(),
      request: unimplemented0()
    )
  }
  #endif
}

extension AutofillExtensionContext {

  @MainActor internal func requestedCredentialKind() -> CredentialKind {
    self.request().credentialKind
  }

  /// Passkey sign in requested in the system sheet, the resources list is limited to passkeys able to sign it.
  /// None for other requests.
  @MainActor internal func listedPasskeyAssertion() -> PasskeyAssertionParameters? {
    guard case .passkey(.assertion(let request)) = self.request()
    else { return .none }
    return request.parameters
  }

  @MainActor internal func complete(
    with resource: Resource,
    using features: Features
  ) throws {
    switch self.requestedCredentialKind() {
    case .password:
      guard let password: String = resource.firstPasswordString
      else {
        throw
          ResourceSecretInvalid
          .error("Missing resource password in secret.")
      }
      self.completeWithCredential(
        Credential(
          user: resource.meta.username.stringValue ?? "",
          password: password
        )
      )

    case .oneTimeCode:
      // searching only for the first totp field, can't identify totp otherwise now
      guard let totpSecret: TOTPSecret = resource.firstTOTPSecret
      else {
        throw
          InvalidResourceData
          .error(message: "Invalid or missing TOTP in secret")
      }
      let totpCodeGenerator: TOTPCodeGenerator = try features.instance()
      let totp: TOTPValue =
        totpCodeGenerator.prepare(
          .init(
            resourceID: resource.id,
            secret: totpSecret
          )
        )()
      self.completeWithOneTimeCode(totp.otp.rawValue)

    case .passkey:
      // passkeys are signed with `completePasskeyAssertion`, their secret is never filled
      throw
        InternalInconsistency
        .error("Passkey request completed with a resource")
    }
  }

  /// Signs the passkey sign in requested in the system sheet with the passkey picked from the resources list.
  @MainActor internal func completePasskeyAssertion(
    with resourceID: Resource.ID,
    using features: Features
  ) async throws {
    guard case .passkey(.assertion(let request)) = self.request()
    else {
      throw
        InternalInconsistency
        .error("Passkey picked without a passkey sign in request")
    }
    try await self.completePasskeyAssertion(
      request,
      with: resourceID,
      using: features
    )
  }

  /// Signs the passkey sign in request with the passkey resource, the relying party gets the assertion.
  @MainActor internal func completePasskeyAssertion(
    _ request: PasskeyAssertionRequest,
    with resourceID: Resource.ID,
    using features: Features
  ) async throws {
    let passkeyCredentials: PasskeyCredentials = try features.instance()
    let outcome: PasskeyAssertionOutcome = try await passkeyCredentials.signAssertion(
      resourceID,
      request.parameters
    )
    self.completeWithPasskeyAssertion(
      .init(
        relyingPartyID: request.relyingPartyID,
        userHandle: outcome.userHandle,
        clientDataHash: request.clientDataHash,
        credentialID: outcome.credentialID,
        authenticatorData: outcome.authenticatorData,
        signature: outcome.signature
      )
    )
  }
}

extension PasskeyAssertionRequest {

  /// Parameters checked when signing, the passkey must match the relying party and credentials allowed by it.
  internal var parameters: PasskeyAssertionParameters {
    .init(
      relyingPartyID: self.relyingPartyID,
      clientDataHash: self.clientDataHash,
      allowedCredentialIDs: self.allowedCredentialIDs
    )
  }
}

extension AutofillExtensionContext.ServiceIdentifier {

  internal func matches(url: String) -> Bool {
    URLString.domain(
      forURL: .init(rawValue: rawValue),
      matches: .init(rawValue: url)
    )
  }
}

extension Array where Element == AutofillExtensionContext.ServiceIdentifier {

  internal func matches(_ resource: ResourceListItemDSV) -> Bool {
    contains { (serviceIdentifier: AutofillExtensionContext.ServiceIdentifier) -> Bool in
      resource.uris.contains { (resourceURI: String) -> Bool in
        serviceIdentifier.matches(url: resourceURI)
      }
    }
  }
}
