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

import Commons
import struct Foundation.Data

extension Resource {

  /// Resource of the passkey type.
  public var isPasskey: Bool {
    self.type.specification.slug == .v5Passkey
  }

  /// Relying party named in passkey warnings: nil for other resource types, empty when the passkey has no
  /// relying party - the warning is still due then, worded without the name.
  public var passkeyWarningRelyingPartyID: String? {
    guard self.isPasskey
    else { return .none }
    return self.meta.passkey.rp_id.stringValue ?? ""
  }

  /// Passkey attributes read from metadata, nil if this is not a valid passkey resource.
  /// Missing required fields are initialized as empty strings, so empty values are rejected too.
  public var passkey: PasskeyCredential? {
    guard
      self.isPasskey,
      let relyingPartyID: String = self.meta.passkey.rp_id.stringValue,
      !relyingPartyID.isEmpty,
      let credentialIDString: String = self.meta.passkey.credential_id.stringValue,
      let credentialID: Data = .init(base64URLEncoded: credentialIDString),
      !credentialID.isEmpty,
      let userHandleString: String = self.meta.passkey.user_handle.stringValue,
      let userHandle: Data = .init(base64URLEncoded: userHandleString),
      !userHandle.isEmpty
    else { return nil }
    return .init(
      relyingPartyID: relyingPartyID,
      credentialID: credentialID,
      userHandle: userHandle,
      userName: self.meta.username.stringValue ?? ""
    )
  }

  /// Main URI may be shown and opened, a passkey limits it to the domain of its relying party.
  public var isMainURIAllowed: Bool {
    guard self.isPasskey
    else { return true }
    guard
      let uri: String = self[keyPath: \.meta.uris.0].stringValue,
      let relyingPartyID: String = self.meta.passkey.rp_id.stringValue
    else { return false }
    return PasskeyCredential.isAllowedURI(uri, relyingPartyID: relyingPartyID)
  }

  /// Passkey can answer PRF requests, read from metadata.
  public var passkeySupportsPRF: Bool {
    self.isPasskey && self.meta.passkey.prf_support == .bool(true)
  }

  /// PKCS#8 DER of the ES256 private key, nil if the secret is not fetched or is invalid.
  public var passkeyPrivateKey: Data? {
    // JSON integer only, a numeric string or a float is not a valid algorithm
    guard
      self.isPasskey,
      case .integer(let algorithmIdentifier) = self.secret.passkey.algorithm,
      PasskeyCredential.Algorithm(rawValue: algorithmIdentifier) == .es256,
      let privateKeyString: String = self.secret.passkey.private_key.stringValue
    else { return nil }
    return .init(base64URLEncoded: privateKeyString)
  }

  /// PRF secret used when the user was verified (32 bytes),
  /// nil if the secret is not fetched or the passkey was stored without PRF secrets.
  public var passkeyHMACCredentialWithUserVerification: Data? {
    guard
      self.isPasskey,
      let algorithmName: String = self.secret.passkey.hmac_credentials.algorithm.stringValue,
      PasskeyCredential.HMACAlgorithm(rawValue: algorithmName) == .hmacSHA256,
      let credentialString: String = self.secret.passkey.hmac_credentials.cred_with_uv.stringValue,
      let credential: Data = .init(base64URLEncoded: credentialString),
      credential.count == 32
    else { return nil }
    return credential
  }
}
