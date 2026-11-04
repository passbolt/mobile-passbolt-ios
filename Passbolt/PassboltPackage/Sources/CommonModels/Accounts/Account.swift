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

import struct Foundation.URL

// Immutable part of account, used to identify account and associated server.
// WARNING: Do not add new or rename fields in this structure
// - it will cause data wipe on devices after update.
public struct Account {

  public typealias UserID = User.ID
  public typealias LocalID = Tagged<String, Self>

  public let localID: LocalID
  public let domain: URLString
  public let userID: UserID
  public let fingerprint: Fingerprint

  public init(
    localID: LocalID,
    domain: URLString,
    userID: UserID,
    fingerprint: Fingerprint
  ) {
    self.localID = localID
    self.domain = domain
    self.userID = userID
    self.fingerprint = fingerprint
  }
}

extension Account {

  /// The system gives autofill only the relying party ID, never the page URL,
  /// so the server is recognized by its host and not by the full account URL with its path.
  /// Account domains always carry a scheme, so the host is known.
  /// Instances sharing a host (organizations under one domain) cannot be told apart and all match.
  public func isServer(
    relyingPartyID: String
  ) -> Bool {
    URL(string: self.domain.rawValue)?.host?.lowercased() == relyingPartyID.lowercased()
  }
}

extension Account: Hashable {}

extension Account: Codable {}

extension Account: Sendable {}
