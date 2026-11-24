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

import struct Foundation.Data

/// Salts of one WebAuthn PRF evaluation, as given by the relying party.
public struct PasskeyPRFSalts: Sendable, Hashable {

  public let first: Data
  public let second: Data?

  public init(
    first: Data,
    second: Data?
  ) {
    self.first = first
    self.second = second
  }
}

/// WebAuthn PRF evaluation result, 32 bytes for each salt.
public struct PasskeyPRFOutput: Sendable, Equatable {

  public let first: Data
  public let second: Data?

  public init(
    first: Data,
    second: Data?
  ) {
    self.first = first
    self.second = second
  }
}

/// PRF input of a registration, its presence means the relying party asked for the extension.
public struct PasskeyPRFRegistrationInput: Sendable, Equatable {

  /// Salts to evaluate right away, none when the relying party only checks for support.
  public let salts: PasskeyPRFSalts?

  public init(
    salts: PasskeyPRFSalts?
  ) {
    self.salts = salts
  }
}

/// PRF result of a registration. Passbolt passkeys always support PRF.
public struct PasskeyPRFRegistrationOutput: Sendable, Equatable {

  /// Evaluation of the requested salts, none when no salts were given.
  public let output: PasskeyPRFOutput?

  public init(
    output: PasskeyPRFOutput?
  ) {
    self.output = output
  }
}

/// PRF input of an assertion, its presence means the relying party asked for the extension.
public struct PasskeyPRFAssertionInput: Sendable, Hashable {

  /// Salts used for any credential without its own entry.
  public let salts: PasskeyPRFSalts?
  /// Salts per raw credential ID (`evalByCredential`), they take precedence over `salts`.
  public let perCredentialSalts: Dictionary<Data, PasskeyPRFSalts>

  public init(
    salts: PasskeyPRFSalts?,
    perCredentialSalts: Dictionary<Data, PasskeyPRFSalts>
  ) {
    self.salts = salts
    self.perCredentialSalts = perCredentialSalts
  }

  /// Salts to evaluate for the given credential, none when the relying party gave none for it.
  public func salts(
    for credentialID: Data
  ) -> PasskeyPRFSalts? {
    self.perCredentialSalts[credentialID] ?? self.salts
  }
}
