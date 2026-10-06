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

/// Data of every account used by scenarios, provided through a single test runner environment variable
/// `PASSBOLT_TEST_KIT` holding a base64 encoded JSON document:
///
///     {
///       "version": 1,
///       "accounts": {
///         "automation": {
///           "user_id": "…",
///           "domain": "https://…",
///           "username": "…",
///           "first_name": "…",
///           "last_name": "…",
///           "passphrase": "…",
///           "fingerprint": "…",
///           "user_private_armored_key_base64": "…",
///           "avatar_url": "https://…"
///         },
///         "secondary": { … }
///       }
///     }
internal struct E2ETestKit: Decodable {

  internal let version: Int
  internal let accounts: Dictionary<String, Account>
}

extension E2ETestKit {

  internal struct Account: Decodable {

    internal let userID: String
    internal let domain: String
    internal let username: String
    internal let firstName: String
    internal let lastName: String
    internal let passphrase: String
    internal let fingerprint: String
    internal let armoredKeyBase64: String
    internal let avatarImageURL: String?

    private enum CodingKeys: String, CodingKey {

      case userID = "user_id"
      case domain
      case username
      case firstName = "first_name"
      case lastName = "last_name"
      case passphrase
      case fingerprint
      case armoredKeyBase64 = "user_private_armored_key_base64"
      case avatarImageURL = "avatar_url"
    }
  }
}

extension E2ETestKit {

  internal static let environmentKey: String = "PASSBOLT_TEST_KIT"
  private static let supportedVersion: Int = 1

  /// Kit decoded from the test runner environment, `nil` when `PASSBOLT_TEST_KIT` is not set.
  /// A kit which is set but can't be decoded stops the run instead of silently falling back
  /// to the separate environment variables.
  internal static let current: Self? = {
    guard
      let encoded: String = ProcessInfo.processInfo.environment[environmentKey],
      !encoded.isEmpty
    else { return .none }
    guard let data: Data = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters)
    else {
      preconditionFailure("\(environmentKey) is not base64 encoded.")
    }
    let kit: Self
    do {
      kit = try JSONDecoder().decode(Self.self, from: data)
    }
    catch {
      preconditionFailure("\(environmentKey) is not a valid E2E test kit: \(error)")
    }
    guard kit.version == supportedVersion
    else {
      preconditionFailure(
        "\(environmentKey) version \(kit.version) is not supported, expected version \(supportedVersion)."
      )
    }
    return kit
  }()
}
