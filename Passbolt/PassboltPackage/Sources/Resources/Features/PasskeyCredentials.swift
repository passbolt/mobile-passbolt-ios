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

import CommonModels
import Features

import struct Foundation.Data

public struct PasskeyCredentials: Sendable {

  /// Refreshes session data, then checks if passkeys can be created for the session account.
  /// Has to precede `register`, which relies on the refreshed resource types, metadata keys and settings.
  public var availability: @Sendable () async throws -> PasskeyAvailability
  /// Creates a passkey and stores it as a new resource in the vault root.
  /// Returns only after the server confirmed the resource, so a failure never leaves a key that exists nowhere.
  public var register: @Sendable (PasskeyRegistrationParameters) async throws -> PasskeyRegistrationOutcome
  /// Passkeys with the requested relying party ID (ignoring case), filtered by the allow list when it is not empty.
  public var matching: @Sendable (PasskeyAssertionParameters) async throws -> Array<PasskeyCredentialDSV>
  /// Fetches the passkey secret and signs the assertion.
  public var signAssertion: @Sendable (Resource.ID, PasskeyAssertionParameters) async throws -> PasskeyAssertionOutcome

  public init(
    availability: @escaping @Sendable () async throws -> PasskeyAvailability,
    register: @escaping @Sendable (PasskeyRegistrationParameters) async throws -> PasskeyRegistrationOutcome,
    matching: @escaping @Sendable (PasskeyAssertionParameters) async throws -> Array<PasskeyCredentialDSV>,
    signAssertion: @escaping @Sendable (Resource.ID, PasskeyAssertionParameters) async throws -> PasskeyAssertionOutcome
  ) {
    self.availability = availability
    self.register = register
    self.matching = matching
    self.signAssertion = signAssertion
  }
}

extension PasskeyCredentials: LoadableFeature {

  #if DEBUG
  public nonisolated static var placeholder: Self {
    .init(
      availability: unimplemented0(),
      register: unimplemented1(),
      matching: unimplemented1(),
      signAssertion: unimplemented2()
    )
  }
  #endif
}

public enum PasskeyAvailability: Sendable, Equatable {

  case available
  /// The administrator switched passkeys in AutoFill off, existing passkeys stay visible and manageable in the app.
  case disabledByAdministrator
  /// The server has no active `v5-passkey` resource type - a Passbolt version without passkey support, or the type
  /// was deleted or disabled by the administrator.
  case unsupportedServer
  /// The organisation does not allow creating v5 resources, existing passkeys can still be used.
  case v5CreationNotAllowed
  /// No key is available to encrypt the metadata of a new passkey, existing passkeys can still be used.
  case metadataKeyUnavailable
}

public struct PasskeyRegistrationParameters: Sendable, Equatable {

  /// Relying party (domain) the passkey is created for.
  public let relyingPartyID: String
  /// User name given by the relying party.
  public let userName: String
  /// User handle assigned by the relying party.
  public let userHandle: Data
  /// COSE algorithm identifiers accepted by the relying party, empty when not provided.
  public let supportedAlgorithms: Array<Int>
  /// Raw credential IDs the relying party already holds for this account (`excludeCredentials`).
  public let excludedCredentialIDs: Array<Data>
  /// PRF extension input, none when the relying party did not ask for PRF.
  public let prf: PasskeyPRFRegistrationInput?

  public init(
    relyingPartyID: String,
    userName: String,
    userHandle: Data,
    supportedAlgorithms: Array<Int>,
    excludedCredentialIDs: Array<Data> = .init(),
    prf: PasskeyPRFRegistrationInput? = .none
  ) {
    self.relyingPartyID = relyingPartyID
    self.userName = userName
    self.userHandle = userHandle
    self.supportedAlgorithms = supportedAlgorithms
    self.excludedCredentialIDs = excludedCredentialIDs
    self.prf = prf
  }
}

public struct PasskeyRegistrationOutcome: Sendable, Equatable {

  /// Resource created on the server.
  public let resourceID: Resource.ID
  /// Raw credential ID returned to the relying party.
  public let credentialID: Data
  /// CBOR attestation object returned to the relying party.
  public let attestationObject: Data
  /// PRF extension result, none when the relying party did not ask for PRF.
  public let prf: PasskeyPRFRegistrationOutput?

  public init(
    resourceID: Resource.ID,
    credentialID: Data,
    attestationObject: Data,
    prf: PasskeyPRFRegistrationOutput? = .none
  ) {
    self.resourceID = resourceID
    self.credentialID = credentialID
    self.attestationObject = attestationObject
    self.prf = prf
  }
}

public struct PasskeyAssertionParameters: Sendable, Hashable {

  /// Relying party (domain) asking for the passkey.
  public let relyingPartyID: String
  /// Hash of the WebAuthn client data, signed together with the authenticator data.
  public let clientDataHash: Data
  /// Credential IDs allowed by the relying party, empty means any passkey for the relying party.
  public let allowedCredentialIDs: Array<Data>
  /// PRF extension input, none when the relying party did not ask for PRF.
  public let prf: PasskeyPRFAssertionInput?

  public init(
    relyingPartyID: String,
    clientDataHash: Data,
    allowedCredentialIDs: Array<Data>,
    prf: PasskeyPRFAssertionInput? = .none
  ) {
    self.relyingPartyID = relyingPartyID
    self.clientDataHash = clientDataHash
    self.allowedCredentialIDs = allowedCredentialIDs
    self.prf = prf
  }
}

public struct PasskeyAssertionOutcome: Sendable, Equatable {

  /// User handle stored at registration, returned unchanged.
  public let userHandle: Data
  /// Raw credential ID of the used passkey.
  public let credentialID: Data
  /// Authenticator data part of the signed bytes.
  public let authenticatorData: Data
  /// DER encoded ECDSA signature.
  public let signature: Data
  /// PRF extension result, none when the relying party did not ask for it, gave no salts for this passkey,
  /// or the passkey was stored without PRF secrets.
  public let prfOutput: PasskeyPRFOutput?

  public init(
    userHandle: Data,
    credentialID: Data,
    authenticatorData: Data,
    signature: Data,
    prfOutput: PasskeyPRFOutput? = .none
  ) {
    self.userHandle = userHandle
    self.credentialID = credentialID
    self.authenticatorData = authenticatorData
    self.signature = signature
    self.prfOutput = prfOutput
  }
}

/// Passkey ceremony failure shown to the user.
public struct PasskeyCredentialError: TheError {

  public enum Reason: Sendable, Equatable {

    case unavailable(PasskeyAvailability)
    case unsupportedAlgorithm
    case ownPassboltServer
    /// The vault already holds a passkey the relying party listed in `excludeCredentials`.
    case excludedCredential
    /// Passkey picked in the system sheet belongs to another account than the unlocked one.
    case otherAccount
    /// Passkey does not match the relying party or its allow list.
    case requestMismatch
    /// Passkey secret is missing or has an unsupported algorithm.
    case invalidSecret
  }

  public static func error(
    _ reason: Reason,
    file: StaticString = #fileID,
    line: UInt = #line
  ) -> Self {
    Self(
      reason: reason,
      context: .context(
        .message(
          "Passkey operation failed",
          file: file,
          line: line
        )
      ),
      displayableMessage: reason.displayable
    )
  }

  public let reason: Reason
  public var context: DiagnosticsContext
  public var displayableMessage: DisplayableString
}

extension PasskeyCredentialError.Reason {

  fileprivate var displayable: DisplayableString {
    switch self {
    case .unavailable(.disabledByAdministrator):
      return "error.passkey.disabled.by.administrator"

    case .unavailable(.unsupportedServer):
      return "error.passkey.server.unsupported"

    case .unavailable(.v5CreationNotAllowed):
      return "error.passkey.v5.creation.not.allowed"

    case .unavailable(.metadataKeyUnavailable):
      return "error.passkey.metadata.key.unavailable"

    case .unavailable(.available):
      return "error.passkey.unavailable"

    case .unsupportedAlgorithm:
      return "error.passkey.algorithm.unsupported"

    case .ownPassboltServer:
      return "error.passkey.own.server"

    case .excludedCredential:
      return "error.passkey.credential.excluded"

    case .otherAccount:
      return "error.passkey.other.account"

    case .requestMismatch:
      return "error.passkey.request.mismatch"

    case .invalidSecret:
      return "error.passkey.secret.invalid"
    }
  }
}
