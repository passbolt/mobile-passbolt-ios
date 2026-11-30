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

import struct Foundation.URLComponents

extension PasskeyCredential {

  /// URI stored with a passkey may be shown and opened: a URL without user info, with `https` (or `http` for
  /// `localhost`), whose host is the relying party ID or its subdomain.
  /// Port, path and query are not checked. Passkeys are never found by their URIs.
  public static func isAllowedURI(
    _ uri: String,
    relyingPartyID: String
  ) -> Bool {
    // user info hides the real host, e.g. `https://example.com@evil.com`
    guard
      let components: URLComponents = .init(string: uri),
      components.user == .none,
      components.password == .none,
      let scheme: String = components.scheme?.lowercased(),
      let host: String = components.host?.lowercased()
    else { return false }

    if host == "localhost" {
      return (scheme == "https" || scheme == "http") && relyingPartyID == host
    }  // else public host

    guard
      scheme == "https",
      // A-labels only, IP addresses are refused
      Self.isValidRelyingPartyID(host)
    else { return false }
    return host == relyingPartyID || host.hasSuffix("." + relyingPartyID)
  }
}
