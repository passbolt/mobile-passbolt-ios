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

/// `recordIdentifier` of system identity store entries: `<account local ID>:<resource ID>`.
public struct CredentialRecordIdentifier: Sendable, Equatable {

  /// Local ID of the account owning the resource on this device.
  public let accountID: Account.LocalID
  /// ID of the resource providing the credential.
  public let resourceID: Resource.ID

  /// Identifies a credential of the given resource stored for the given account.
  public init(
    accountID: Account.LocalID,
    resourceID: Resource.ID
  ) {
    self.accountID = accountID
    self.resourceID = resourceID
  }

  /// Parses the stored value, none for entries in any other format.
  public init?(
    rawValue: String
  ) {
    // account IDs are not expected to contain the separator, resource IDs never do
    guard let separator: String.Index = rawValue.lastIndex(of: ":")
    else { return nil }
    let accountPart: Substring = rawValue[..<separator]
    let resourcePart: Substring = rawValue[rawValue.index(after: separator)...]
    guard
      !accountPart.isEmpty,
      let resourceID: PassboltID = .init(uuidString: String(resourcePart))
    else { return nil }
    self.accountID = .init(rawValue: String(accountPart))
    self.resourceID = .init(rawValue: resourceID)
  }

  /// Value stored as the `recordIdentifier`, resource ID as a lowercased UUID.
  public var rawValue: String {
    "\(self.accountID.rawValue):\(self.resourceID.rawValue.rawValue.uuidString.lowercased())"
  }
}
