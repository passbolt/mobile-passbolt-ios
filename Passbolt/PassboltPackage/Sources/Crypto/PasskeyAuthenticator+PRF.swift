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
import CryptoKit

import struct Foundation.Data

extension PasskeyAuthenticator {

  /// Evaluates PRF the way a CTAP authenticator evaluates `hmac-secret`:
  /// `HMAC-SHA256(hmacSecret, SHA-256("WebAuthn PRF" ‖ 0x00 ‖ salt))` for each salt.
  /// The salt mapping is the WebAuthn client step, performed here as the system passes raw salts.
  public static func evaluatePRF(
    hmacSecret: Data,
    salts: PasskeyPRFSalts
  ) -> PasskeyPRFOutput {
    let key: SymmetricKey = .init(data: hmacSecret)

    func evaluate(
      _ salt: Data
    ) -> Data {
      var prefixedSalt: Data = .init("WebAuthn PRF".utf8)
      prefixedSalt.append(0x00)
      prefixedSalt.append(salt)
      let authenticatorSalt: Data = .init(SHA256.hash(data: prefixedSalt))
      return .init(CryptoKit.HMAC<SHA256>.authenticationCode(for: authenticatorSalt, using: key))
    }

    return .init(
      first: evaluate(salts.first),
      second: salts.second.map(evaluate(_:))
    )
  }
}
