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

import struct Foundation.Data

/// Signed passkey assertion returned to the relying party.
public struct PasskeyAssertionResult: Sendable, Equatable {

  /// Relying party (domain) asking for the passkey.
  public let relyingPartyID: String
  /// User handle stored at registration.
  public let userHandle: Data
  /// Hash of the WebAuthn client data from the request.
  public let clientDataHash: Data
  /// Raw credential ID of the used passkey.
  public let credentialID: Data
  /// Authenticator data part of the signed bytes.
  public let authenticatorData: Data
  /// DER encoded ECDSA signature.
  public let signature: Data
  /// PRF extension result, none when not requested or not available for the used passkey.
  public let prfOutput: PasskeyPRFOutput?

  public init(
    relyingPartyID: String,
    userHandle: Data,
    clientDataHash: Data,
    credentialID: Data,
    authenticatorData: Data,
    signature: Data,
    prfOutput: PasskeyPRFOutput? = .none
  ) {
    self.relyingPartyID = relyingPartyID
    self.userHandle = userHandle
    self.clientDataHash = clientDataHash
    self.credentialID = credentialID
    self.authenticatorData = authenticatorData
    self.signature = signature
    self.prfOutput = prfOutput
  }
}
