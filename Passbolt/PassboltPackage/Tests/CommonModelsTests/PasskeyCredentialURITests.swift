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
import XCTest

@testable import CommonModels

// swift-format-ignore: AlwaysUseLowerCamelCase
final class PasskeyCredentialURITests: XCTestCase {

  func test_isAllowedURI_acceptsHttpsURI_ofRelyingPartyOrItsSubdomain() {
    let uris: Array<String> = [
      "https://example.com",
      "https://example.com:8443/sign-in?next=1",
      "https://login.example.com",
      "HTTPS://Login.Example.com",
    ]
    for uri: String in uris {
      XCTAssertTrue(
        PasskeyCredential.isAllowedURI(uri, relyingPartyID: "example.com"),
        "Expected \(uri) to be allowed"
      )
    }
  }

  func test_isAllowedURI_refusesURI_outsideRelyingParty() {
    let uris: Array<String> = [
      "https://evilexample.com",
      "https://example.com.evil.com",
      "https://example.co.uk",
      "https://com",
      "https://example.com@evil.com",
      "https://user:password@example.com",
      "http://example.com",
      "ftp://example.com",
      "https://192.168.0.1",
      "example.com",
      "not a url",
    ]
    for uri: String in uris {
      XCTAssertFalse(
        PasskeyCredential.isAllowedURI(uri, relyingPartyID: "example.com"),
        "Expected \(uri) to be refused"
      )
    }
  }

  func test_isAllowedURI_refusesSiblingAndParentOfRelyingParty() {
    XCTAssertFalse(PasskeyCredential.isAllowedURI("https://login.example.com", relyingPartyID: "idm.example.com"))
    XCTAssertFalse(PasskeyCredential.isAllowedURI("https://example.com", relyingPartyID: "idm.example.com"))
  }

  func test_isAllowedURI_allowsHttp_forLocalhostOnly() {
    XCTAssertTrue(PasskeyCredential.isAllowedURI("http://localhost:3000", relyingPartyID: "localhost"))
    XCTAssertTrue(PasskeyCredential.isAllowedURI("https://localhost", relyingPartyID: "localhost"))
    XCTAssertFalse(PasskeyCredential.isAllowedURI("http://localhost", relyingPartyID: "example.com"))
  }

  func test_isMainURIAllowed_limitsPasskeysOnly() {
    var passkey: Resource = .init(type: .init(id: .init(), slug: .v5Passkey))
    passkey.meta.passkey.rp_id = .string("webauthn.io")
    passkey[keyPath: \.meta.uris] = .array([.string("https://webauthn.io")])
    XCTAssertTrue(passkey.isMainURIAllowed)

    passkey[keyPath: \.meta.uris] = .array([.string("https://evil.example")])
    XCTAssertFalse(passkey.isMainURIAllowed)

    var password: Resource = .init(type: .init(id: .init(), slug: .v5Default))
    password[keyPath: \.meta.uris] = .array([.string("https://evil.example")])
    XCTAssertTrue(password.isMainURIAllowed)
  }
}
