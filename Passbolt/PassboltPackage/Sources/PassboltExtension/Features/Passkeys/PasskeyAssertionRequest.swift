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

/// Request to sign in with a passkey.
public struct PasskeyAssertionRequest: Sendable, Equatable {

  /// Relying party (domain) asking for the passkey.
  public let relyingPartyID: String
  /// Hash of the WebAuthn client data, signed together with the authenticator data.
  public let clientDataHash: Data
  /// Credential IDs allowed by the relying party, empty means any passkey for the relying party.
  public let allowedCredentialIDs: Array<Data>
  /// Identity store record picked in the system sheet, none when the user picked Passbolt itself.
  public let recordIdentifier: CredentialRecordIdentifier?
  /// PRF extension input, none when the relying party did not ask for PRF or the system is older than iOS 18.
  public let prf: PasskeyPRFAssertionInput?

  public init(
    relyingPartyID: String,
    clientDataHash: Data,
    allowedCredentialIDs: Array<Data>,
    recordIdentifier: CredentialRecordIdentifier?,
    prf: PasskeyPRFAssertionInput? = .none
  ) {
    self.relyingPartyID = relyingPartyID
    self.clientDataHash = clientDataHash
    self.allowedCredentialIDs = allowedCredentialIDs
    self.recordIdentifier = recordIdentifier
    self.prf = prf
  }

  /// Values fit the limits of a stored passkey, checked before the vault is unlocked.
  public var isWithinLimits: Bool {
    let isValidCredentialID: (Data) -> Bool = { (credentialID: Data) -> Bool in
      PasskeyCredential.credentialIDLengthRange.contains(credentialID.count)
    }
    return PasskeyCredential.relyingPartyIDLengthRange.contains(self.relyingPartyID.utf8.count)
      && self.allowedCredentialIDs.allSatisfy(isValidCredentialID)
      && (self.prf?.perCredentialSalts.keys.allSatisfy(isValidCredentialID) ?? true)
  }
}
