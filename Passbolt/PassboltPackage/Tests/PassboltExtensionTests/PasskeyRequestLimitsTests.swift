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

import TestExtensions

@testable import PassboltExtension

// swift-format-ignore: AlwaysUseLowerCamelCase
final class PasskeyRequestLimitsTests: XCTestCase {

  // MARK: - Registration

  func test_registration_isWithinLimits_atTheLimits() {
    // four labels: 63 + 1 + 63 + 1 + 63 + 1 + 61 = 253 characters
    let label: String = String(repeating: "a", count: 63)
    XCTAssertTrue(
      registration(
        relyingPartyID: [label, label, label, String(repeating: "a", count: 61)].joined(separator: "."),
        userName: String(repeating: "a", count: 255),
        userHandle: Data(repeating: 0x01, count: 64),
        excludedCredentialIDs: [Data(repeating: 0x01, count: 1023)]
      )
      .isWithinLimits
    )
  }

  func test_registration_isNotWithinLimits_withOversizedValue() {
    let label: String = String(repeating: "a", count: 63)
    let oversizedRelyingPartyID: String = [label, label, label, String(repeating: "a", count: 62)]
      .joined(separator: ".")
    XCTAssertFalse(registration(relyingPartyID: oversizedRelyingPartyID).isWithinLimits)
    XCTAssertFalse(registration(userHandle: Data(repeating: 0x01, count: 65)).isWithinLimits)
    XCTAssertFalse(registration(excludedCredentialIDs: [Data(repeating: 0x01, count: 1024)]).isWithinLimits)
  }

  func test_registration_isNotWithinLimits_withRelyingPartyIDWhichIsNotHost() {
    let relyingPartyIDs: Array<String> = [
      "webauthn.io:443",
      "192.168.0.1",
      "webauthn.io.",
      "web authn.io",
      "bücher.example",
    ]
    for relyingPartyID: String in relyingPartyIDs {
      XCTAssertFalse(registration(relyingPartyID: relyingPartyID).isWithinLimits, "Expected \(relyingPartyID) refused")
    }
  }

  func test_registration_isWithinLimits_withRelyingPartyIDInUpperCase() {
    // stored in lower case
    XCTAssertTrue(registration(relyingPartyID: "WebAuthn.IO").isWithinLimits)
  }

  func test_registration_isNotWithinLimits_withEmptyIdentifiers() {
    XCTAssertFalse(registration(relyingPartyID: "").isWithinLimits)
    XCTAssertFalse(registration(userHandle: Data()).isWithinLimits)
    XCTAssertFalse(registration(excludedCredentialIDs: [Data()]).isWithinLimits)
  }

  func test_registration_isWithinLimits_withEmptyUserName() {
    XCTAssertTrue(registration(userName: "").isWithinLimits)
  }

  func test_registration_isWithinLimits_withLongUserName() {
    XCTAssertTrue(registration(userName: String(repeating: "a", count: 256)).isWithinLimits)
  }

  // MARK: - Assertion

  func test_assertion_isWithinLimits_atTheLimits() {
    let credentialID: Data = .init(repeating: 0x01, count: 1023)

    XCTAssertTrue(
      assertion(
        relyingPartyID: String(repeating: "a", count: 253),
        allowedCredentialIDs: [credentialID],
        perCredentialSalts: [credentialID: .init(first: Data([0x01]), second: .none)]
      )
      .isWithinLimits
    )
  }

  func test_assertion_isNotWithinLimits_withOversizedValue() {
    let oversizedID: Data = .init(repeating: 0x01, count: 1024)

    XCTAssertFalse(assertion(relyingPartyID: String(repeating: "a", count: 254)).isWithinLimits)
    XCTAssertFalse(assertion(allowedCredentialIDs: [oversizedID]).isWithinLimits)
    XCTAssertFalse(
      assertion(perCredentialSalts: [oversizedID: .init(first: Data([0x01]), second: .none)]).isWithinLimits
    )
  }

  func test_assertion_isWithinLimits_withoutAllowedCredentials() {
    XCTAssertTrue(assertion(allowedCredentialIDs: .init()).isWithinLimits)
  }
}

private func registration(
  relyingPartyID: String = "webauthn.io",
  userName: String = "alice",
  userHandle: Data = Data([0xFB, 0xFF]),
  excludedCredentialIDs: Array<Data> = .init()
) -> PasskeyRegistrationRequest {
  .init(
    relyingPartyID: relyingPartyID,
    userName: userName,
    userHandle: userHandle,
    clientDataHash: Data(repeating: 0xCD, count: 32),
    supportedAlgorithms: [-7],
    excludedCredentialIDs: excludedCredentialIDs
  )
}

private func assertion(
  relyingPartyID: String = "webauthn.io",
  allowedCredentialIDs: Array<Data> = [Data([0x01])],
  perCredentialSalts: Dictionary<Data, PasskeyPRFSalts>? = .none
) -> PasskeyAssertionRequest {
  .init(
    relyingPartyID: relyingPartyID,
    clientDataHash: Data(repeating: 0xCD, count: 32),
    allowedCredentialIDs: allowedCredentialIDs,
    recordIdentifier: .none,
    prf: perCredentialSalts.map { (salts: Dictionary<Data, PasskeyPRFSalts>) -> PasskeyPRFAssertionInput in
      .init(salts: .none, perCredentialSalts: salts)
    }
  )
}
