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
import Commons
import CryptoKit
import XCTest

@testable import Crypto

// swift-format-ignore: AlwaysUseLowerCamelCase
final class PasskeyAuthenticatorTests: XCTestCase {

  private let relyingPartyID: String = "webauthn.io"
  private let clientDataHash: Data = .init(SHA256.hash(data: Data("client data".utf8)))
  private var generator: SystemRandomNumberGenerator = .init()

  // MARK: - aaguid

  func test_aaguid_isPassboltAAGUID() throws {
    let uuid: UUID = try XCTUnwrap(UUID(uuidString: "cfaab5f6-fc83-4d1c-a1da-007c1c9f2c27"))
    let expected: Data = withUnsafeBytes(of: uuid.uuid) { (bytes: UnsafeRawBufferPointer) -> Data in
      Data(bytes)
    }
    XCTAssertEqual(PasskeyAuthenticator.aaguid, expected)
  }

  // MARK: - authenticatorData

  func test_authenticatorData_forAssertion_hasRelyingPartyHashFlagsAndZeroCounter() {
    let data: Data = PasskeyAuthenticator.authenticatorData(
      relyingPartyID: self.relyingPartyID,
      userVerified: true,
      attestedCredentialData: .none
    )

    XCTAssertEqual(data.count, 37)
    XCTAssertEqual(data.prefix(32), Data(SHA256.hash(data: Data(self.relyingPartyID.utf8))))
    XCTAssertEqual(data[32], 0x1D)  // UP | UV | BE | BS
    XCTAssertEqual(data.suffix(4), Data([0x00, 0x00, 0x00, 0x00]))
  }

  func test_authenticatorData_withoutUserVerification_doesNotSetUV() {
    let data: Data = PasskeyAuthenticator.authenticatorData(
      relyingPartyID: self.relyingPartyID,
      userVerified: false,
      attestedCredentialData: .none
    )

    XCTAssertEqual(data[32], 0x19)  // UP | BE | BS
  }

  // MARK: - Registration

  func test_supportsES256_acceptsMissingOrListedES256_only() {
    XCTAssertTrue(PasskeyAuthenticator.supportsES256([]))
    XCTAssertTrue(PasskeyAuthenticator.supportsES256([-257, -7]))
    XCTAssertFalse(PasskeyAuthenticator.supportsES256([-257, -8]))
  }

  func test_makeCredential_producesNoneAttestation_withAttestedCredentialData() {
    let registration: PasskeyAuthenticator.Registration = PasskeyAuthenticator.makeCredential(
      relyingPartyID: self.relyingPartyID,
      using: &self.generator
    )
    let attestation: Data = registration.attestationObject

    XCTAssertEqual(registration.credentialID.count, 32)

    // {"fmt": "none", "attStmt": {}, "authData": h'...'}
    var header: Data = .init([0xA3, 0x63])
    header.append(contentsOf: Array("fmt".utf8))
    header.append(0x64)
    header.append(contentsOf: Array("none".utf8))
    header.append(0x67)
    header.append(contentsOf: Array("attStmt".utf8))
    header.append(0xA0)
    header.append(0x68)
    header.append(contentsOf: Array("authData".utf8))
    XCTAssertEqual(attestation.prefix(header.count), header)

    // authData: 37 bytes + AAGUID (16) + length (2) + credential ID (32) + COSE key (77) = 164 = 0xA4
    let authDataHeaderIndex: Int = header.count
    XCTAssertEqual(attestation[authDataHeaderIndex], 0x58)
    XCTAssertEqual(attestation[authDataHeaderIndex + 1], 0xA4)
    let authData: Data = attestation.suffix(from: authDataHeaderIndex + 2)
    XCTAssertEqual(authData.count, 164)

    let bytes: Array<UInt8> = Array(authData)
    XCTAssertEqual(bytes[32], 0x5D)  // UP | UV | BE | BS | AT
    XCTAssertEqual(Data(bytes[37 ..< 53]), PasskeyAuthenticator.aaguid)
    XCTAssertEqual(Array(bytes[53 ..< 55]), [0x00, 0x20])
    XCTAssertEqual(Data(bytes[55 ..< 87]), registration.credentialID)
    // COSE_Key {1: 2, 3: -7, -1: 1, -2: x, -3: y}
    XCTAssertEqual(Array(bytes[87 ..< 97]), [0xA5, 0x01, 0x02, 0x03, 0x26, 0x20, 0x01, 0x21, 0x58, 0x20])
  }

  func test_makeCredential_storesPrivateKeyMatchingAttestedPublicKey() throws {
    let registration: PasskeyAuthenticator.Registration = PasskeyAuthenticator.makeCredential(
      relyingPartyID: self.relyingPartyID,
      using: &self.generator
    )
    let privateKey: P256.Signing.PrivateKey = try .init(derRepresentation: registration.privateKey)
    let coseKey: Data = PasskeyAuthenticator.coseKey(for: privateKey.publicKey)

    XCTAssertEqual(registration.attestationObject.suffix(coseKey.count), coseKey)
  }

  func test_makeCredential_storesPrivateKey_asPKCS8() {
    let registration: PasskeyAuthenticator.Registration = PasskeyAuthenticator.makeCredential(
      relyingPartyID: self.relyingPartyID,
      using: &self.generator
    )

    // the key format is shared with other clients, SEC1 DER would also be accepted by CryptoKit when reading
    XCTAssertEqual(registration.privateKey.count, 138)
    // SEQUENCE (135 bytes), INTEGER 0 (version), SEQUENCE (algorithm identifier)
    XCTAssertEqual(Array(registration.privateKey.prefix(8)), [0x30, 0x81, 0x87, 0x02, 0x01, 0x00, 0x30, 0x13])
  }

  func test_makeCredential_generatesUniqueCredentials() {
    let first: PasskeyAuthenticator.Registration = PasskeyAuthenticator.makeCredential(
      relyingPartyID: self.relyingPartyID,
      using: &self.generator
    )
    let second: PasskeyAuthenticator.Registration = PasskeyAuthenticator.makeCredential(
      relyingPartyID: self.relyingPartyID,
      using: &self.generator
    )

    XCTAssertNotEqual(first.credentialID, second.credentialID)
    XCTAssertNotEqual(first.privateKey, second.privateKey)
    XCTAssertNotEqual(first.hmacCredentials, second.hmacCredentials)
  }

  func test_makeCredential_generatesTwoDistinctHMACCredentials_of32Bytes() {
    let registration: PasskeyAuthenticator.Registration = PasskeyAuthenticator.makeCredential(
      relyingPartyID: self.relyingPartyID,
      using: &self.generator
    )

    XCTAssertEqual(registration.hmacCredentials.withUserVerification.count, 32)
    XCTAssertEqual(registration.hmacCredentials.withoutUserVerification.count, 32)
    XCTAssertNotEqual(
      registration.hmacCredentials.withUserVerification,
      registration.hmacCredentials.withoutUserVerification
    )
  }

  func test_makeCredential_takesCredentialIDAndHMACCredentials_fromGenerator() {
    var generator: SequenceGenerator = .init(
      values: [
        0x0807_0605_0403_0201, 0x100F_0E0D_0C0B_0A09, 0x1817_1615_1413_1211, 0x201F_1E1D_1C1B_1A19,
        0x2827_2625_2423_2221, 0x302F_2E2D_2C2B_2A29, 0x3837_3635_3433_3231, 0x403F_3E3D_3C3B_3A39,
        0x4847_4645_4443_4241, 0x504F_4E4D_4C4B_4A49, 0x5857_5655_5453_5251, 0x605F_5E5D_5C5B_5A59,
      ]
    )
    let registration: PasskeyAuthenticator.Registration = PasskeyAuthenticator.makeCredential(
      relyingPartyID: self.relyingPartyID,
      using: &generator
    )

    XCTAssertEqual(registration.credentialID, Data(0x01 ... 0x20))
    XCTAssertEqual(registration.hmacCredentials.withUserVerification, Data(0x21 ... 0x40))
    XCTAssertEqual(registration.hmacCredentials.withoutUserVerification, Data(0x41 ... 0x60))
  }

  // MARK: - Assertion

  func test_signAssertion_producesSignatureVerifiableWithRegisteredKey() throws {
    let registration: PasskeyAuthenticator.Registration = PasskeyAuthenticator.makeCredential(
      relyingPartyID: self.relyingPartyID,
      using: &self.generator
    )

    let assertion: PasskeyAuthenticator.Assertion = try PasskeyAuthenticator.signAssertion(
      relyingPartyID: self.relyingPartyID,
      clientDataHash: self.clientDataHash,
      privateKey: registration.privateKey
    )

    let publicKey: P256.Signing.PublicKey = try P256.Signing
      .PrivateKey(
        derRepresentation: registration.privateKey
      )
      .publicKey
    let signature: P256.Signing.ECDSASignature = try .init(derRepresentation: assertion.signature)
    var signedData: Data = assertion.authenticatorData
    signedData.append(self.clientDataHash)
    XCTAssertTrue(publicKey.isValidSignature(signature, for: signedData))
    // no attested credential data in assertions
    XCTAssertEqual(assertion.authenticatorData.count, 37)
    XCTAssertEqual(assertion.authenticatorData[32], 0x1D)  // UP | UV | BE | BS
  }

  func test_signAssertion_fails_withSEC1PrivateKey() {
    // SEC1 ECPrivateKey, a P-256 key CryptoKit reads but the stored format does not allow
    let rawKey: Data = P256.Signing.PrivateKey().rawRepresentation
    var sec1: Data = .init([
      0x30, 0x31,  // SEQUENCE, 49 bytes
      0x02, 0x01, 0x01,  // INTEGER, 1 byte: version 1
      0x04, 0x20,  // OCTET STRING, 32 bytes: the key
    ])
    sec1.append(rawKey)
    sec1.append(contentsOf: [
      0xA0, 0x0A,  // [0], 10 bytes: curve parameters
      0x06, 0x08, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07,  // OID 1.2.840.10045.3.1.7, prime256v1
    ])

    XCTAssertThrowsError(
      try PasskeyAuthenticator.signAssertion(
        relyingPartyID: self.relyingPartyID,
        clientDataHash: self.clientDataHash,
        privateKey: sec1
      )
    )
  }

  func test_signAssertion_fails_withInvalidPrivateKey() {
    XCTAssertThrowsError(
      try PasskeyAuthenticator.signAssertion(
        relyingPartyID: self.relyingPartyID,
        clientDataHash: self.clientDataHash,
        privateKey: Data([0x00, 0x01])
      )
    )
  }

  // MARK: - PRF

  // Reference values computed outside of Swift with Node.js crypto:
  // HMAC-SHA256(0x00…0x1F, SHA-256("WebAuthn PRF" ‖ 0x00 ‖ salt))
  private let prfHMACSecret: Data = .init(Array<UInt8>(0 ..< 32))

  func test_evaluatePRF_matchesCTAPHMACSecretMapping() {
    let output: PasskeyPRFOutput = PasskeyAuthenticator.evaluatePRF(
      hmacSecret: self.prfHMACSecret,
      salts: .init(first: Data("first".utf8), second: Data("second".utf8))
    )

    XCTAssertEqual(
      output.first,
      Data(hexString: "a3082ca05c746778aecc8f5ce1b29e40e9da55544268f42b34e6ec139574bf8b")
    )
    XCTAssertEqual(
      output.second,
      Data(hexString: "a45d509c25e587d9d3d7b474bf6d487f84b9667d4c966ef4de28f8f36401dbac")
    )
  }

  func test_evaluatePRF_withoutSecondSalt_returnsFirstOutputOnly() {
    let output: PasskeyPRFOutput = PasskeyAuthenticator.evaluatePRF(
      hmacSecret: self.prfHMACSecret,
      salts: .init(first: Data("first".utf8), second: .none)
    )

    XCTAssertEqual(output.first.count, 32)
    XCTAssertNil(output.second)
  }
}

private struct SequenceGenerator: RandomNumberGenerator {

  var values: Array<UInt64>

  mutating func next() -> UInt64 {
    self.values.removeFirst()
  }
}
