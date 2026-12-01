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
import Crypto

import struct Foundation.Data

/// Request to create a new passkey.
public struct PasskeyRegistrationRequest: Sendable, Equatable {

  /// Relying party (domain) the passkey is created for.
  public let relyingPartyID: String
  /// User name given by the relying party, shown to the user.
  public let userName: String
  /// User handle assigned by the relying party.
  public let userHandle: Data
  /// Hash of the WebAuthn client data, returned to the system with the registration.
  public let clientDataHash: Data
  /// COSE algorithm identifiers accepted by the relying party, empty when not provided.
  public let supportedAlgorithms: Array<Int>
  /// Raw credential IDs the relying party already holds for this account,
  /// empty when not provided or the system is older than iOS 18.
  public let excludedCredentialIDs: Array<Data>
  /// PRF extension input, none when the relying party did not ask for PRF or the system is older than iOS 18.
  public let prf: PasskeyPRFRegistrationInput?
  /// The relying party requires large blob support, which is not supported, the request is refused.
  public let requiresLargeBlob: Bool

  public init(
    relyingPartyID: String,
    userName: String,
    userHandle: Data,
    clientDataHash: Data,
    supportedAlgorithms: Array<Int>,
    excludedCredentialIDs: Array<Data> = .init(),
    prf: PasskeyPRFRegistrationInput? = .none,
    requiresLargeBlob: Bool = false
  ) {
    self.relyingPartyID = relyingPartyID
    self.userName = userName
    self.userHandle = userHandle
    self.clientDataHash = clientDataHash
    self.supportedAlgorithms = supportedAlgorithms
    self.excludedCredentialIDs = excludedCredentialIDs
    self.prf = prf
    self.requiresLargeBlob = requiresLargeBlob
  }

  /// ES256 is the only supported algorithm. An empty list means the relying party did not specify algorithms,
  /// WebAuthn defaults to ES256 and RS256 then.
  public var acceptsES256: Bool {
    PasskeyAuthenticator.supportsES256(self.supportedAlgorithms)
  }

  /// Values fit the limits of a stored passkey, checked before the vault is unlocked
  /// so an oversized request does not fail only after the key was generated.
  /// A long user name is cut when stored instead, the relying party ID only stored in lower case.
  public var isWithinLimits: Bool {
    PasskeyCredential.isValidRelyingPartyID(self.relyingPartyID.lowercased())
      && PasskeyCredential.userHandleLengthRange.contains(self.userHandle.count)
      && self.excludedCredentialIDs.allSatisfy { (credentialID: Data) -> Bool in
        PasskeyCredential.credentialIDLengthRange.contains(credentialID.count)
      }
  }
}
