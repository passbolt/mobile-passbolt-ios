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

import struct Foundation.Data

/// Software WebAuthn authenticator used by the passkey provider.
public enum PasskeyAuthenticator {

  /// COSE algorithm identifier of ES256 (ECDSA P-256 with SHA-256).
  public static let es256: Int = -7

  /// TODO: this is dummy placeholder AAGUID 7a5f0d3c-2b7e-4c1a-9e6d-0f1b2c3d4e5f
  /// Has to be replaced with the official Passbolt AAGUID before release.
  public static let aaguid: Data = .init([
    0x7A, 0x5F, 0x0D, 0x3C, 0x2B, 0x7E, 0x4C, 0x1A,
    0x9E, 0x6D, 0x0F, 0x1B, 0x2C, 0x3D, 0x4E, 0x5F,
  ])

  private static let credentialIDLength: Int = 32
  private static let hmacCredentialLength: Int = 32

  private enum Flag {

    static let userPresent: UInt8 = 0x01
    static let userVerified: UInt8 = 0x04
    static let backupEligible: UInt8 = 0x08
    static let backupState: UInt8 = 0x10
    static let attestedCredentialData: UInt8 = 0x40
  }

  /// Result of a passkey registration, stored in the vault and returned to the relying party.
  public struct Registration: Sendable {

    /// Raw 32 random bytes, encoded as base64url by the caller.
    public let credentialID: Data
    /// PKCS#8 DER of the generated P-256 key.
    public let privateKey: Data
    /// PRF secrets the extension outputs are derived from.
    /// Generated for every passkey, a passkey created without them can never answer PRF requests.
    public let hmacCredentials: HMACCredentials
    /// CBOR `none` attestation object with the attested credential data.
    public let attestationObject: Data
  }

  /// PRF secrets of a passkey, one per user verification state, raw 32 random bytes each,
  /// encoded as base64url by the caller.
  public struct HMACCredentials: Sendable, Equatable {

    /// Secret used when the user was verified.
    public let withUserVerification: Data
    /// Secret used when the user was not verified.
    public let withoutUserVerification: Data

    public init(
      withUserVerification: Data,
      withoutUserVerification: Data
    ) {
      self.withUserVerification = withUserVerification
      self.withoutUserVerification = withoutUserVerification
    }
  }

  /// Signed assertion returned to the relying party.
  public struct Assertion: Sendable {

    /// Authenticator data without attested credential data, part of the signed bytes.
    public let authenticatorData: Data
    /// DER encoded ECDSA signature over `authenticatorData ‖ clientDataHash`.
    public let signature: Data
  }
}

extension PasskeyAuthenticator {

  /// Checks if the relying party accepts ES256. An empty list means the relying party did not specify algorithms,
  /// WebAuthn defaults to ES256 and RS256 then.
  public static func supportsES256(
    _ supportedAlgorithms: Array<Int>
  ) -> Bool {
    supportedAlgorithms.isEmpty || supportedAlgorithms.contains(Self.es256)
  }

  /// Generates a new passkey and its `none` attestation object.
  /// User verification is always claimed as the extension reaches this point only after unlock.
  public static func makeCredential(
    relyingPartyID: String,
    using generator: inout some RandomNumberGenerator
  ) -> Registration {
    let privateKey: P256.Signing.PrivateKey = .init()
    let credentialID: Data = Self.randomBytes(count: Self.credentialIDLength, using: &generator)
    // both are stored, only the one with user verification is ever evaluated
    let hmacCredentials: HMACCredentials = .init(
      withUserVerification: Self.randomBytes(count: Self.hmacCredentialLength, using: &generator),
      withoutUserVerification: Self.randomBytes(count: Self.hmacCredentialLength, using: &generator)
    )

    var attestedCredentialData: Data = Self.aaguid
    attestedCredentialData.append(UInt8(truncatingIfNeeded: credentialID.count >> 8))
    attestedCredentialData.append(UInt8(truncatingIfNeeded: credentialID.count))
    attestedCredentialData.append(credentialID)
    attestedCredentialData.append(Self.coseKey(for: privateKey.publicKey))

    let authenticatorData: Data = Self.authenticatorData(
      relyingPartyID: relyingPartyID,
      userVerified: true,
      attestedCredentialData: attestedCredentialData
    )

    // keys in CTAP2 canonical order: fmt, attStmt, authData
    let attestationObject: CBORValue = .map([
      (key: .text("fmt"), value: .text("none")),
      (key: .text("attStmt"), value: .map([])),
      (key: .text("authData"), value: .bytes(authenticatorData)),
    ])

    return .init(
      credentialID: credentialID,
      privateKey: privateKey.derRepresentation,
      hmacCredentials: hmacCredentials,
      attestationObject: attestationObject.encoded
    )
  }

  /// Signs an assertion for the given client data hash with a stored passkey private key.
  /// User verification is always claimed as the extension reaches this point only after unlock.
  public static func signAssertion(
    relyingPartyID: String,
    clientDataHash: Data,
    privateKey privateKeyDER: Data
  ) throws -> Assertion {
    // CryptoKit also reads SEC1, the stored format is PKCS#8 only
    guard Self.isPKCS8P256PrivateKey(privateKeyDER)
    else {
      throw
        InvalidInputData
        .error(message: "Passkey private key is not PKCS#8 P-256")
    }
    let privateKey: P256.Signing.PrivateKey = try .init(derRepresentation: privateKeyDER)
    let authenticatorData: Data = Self.authenticatorData(
      relyingPartyID: relyingPartyID,
      userVerified: true,
      attestedCredentialData: .none
    )
    var signedData: Data = authenticatorData
    signedData.append(clientDataHash)
    let signature: P256.Signing.ECDSASignature = try privateKey.signature(for: signedData)
    return .init(
      authenticatorData: authenticatorData,
      signature: signature.derRepresentation
    )
  }

  /// `PrivateKeyInfo` after its SEQUENCE header: version 0, then the ecPublicKey and prime256v1 identifiers.
  private static let pkcs8P256PrivateKeyPrefix: Array<UInt8> = [
    0x02, 0x01, 0x00,  // INTEGER, 1 byte: version 0
    0x30, 0x13,  // SEQUENCE, 19 bytes: algorithm identifier
    0x06, 0x07, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01,  // OID 1.2.840.10045.2.1, ecPublicKey
    0x06, 0x08, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07,  // OID 1.2.840.10045.3.1.7, prime256v1
  ]

  private static func isPKCS8P256PrivateKey(
    _ der: Data
  ) -> Bool {
    let bytes: Array<UInt8> = Array(der)
    // 0x30: SEQUENCE
    guard bytes.count > 2, bytes[0] == 0x30
    else { return false }
    let headerLength: Int
    switch bytes[1] {
    case 0x00 ..< 0x80:  // length up to 127 in this byte
      headerLength = 2
    case 0x81:  // length in the next byte
      headerLength = 3
    case 0x82:  // length in the next two bytes
      headerLength = 4
    default:
      return false
    }
    return bytes.dropFirst(headerLength).starts(with: Self.pkcs8P256PrivateKeyPrefix)
  }

  /// `SHA256(rpId) ‖ flags ‖ signCount ‖ attestedCredentialData?`.
  /// The passkey is synced through the vault, so BE and BS are always set and the sign count is always 0.
  public static func authenticatorData(
    relyingPartyID: String,
    userVerified: Bool,
    attestedCredentialData: Data?
  ) -> Data {
    var flags: UInt8 = Flag.userPresent | Flag.backupEligible | Flag.backupState
    if userVerified {
      flags |= Flag.userVerified
    }  // else no UV
    if attestedCredentialData != nil {
      flags |= Flag.attestedCredentialData
    }  // else no AT

    var data: Data = .init(SHA256.hash(data: Data(relyingPartyID.utf8)))
    data.append(flags)
    data.append(contentsOf: Array<UInt8>(repeating: 0, count: 4))  // sign count, always 0
    if let attestedCredentialData: Data = attestedCredentialData {
      data.append(attestedCredentialData)
    }  // else assertion
    return data
  }

  /// COSE_Key `{1: 2, 3: -7, -1: 1, -2: x, -3: y}` (kty EC2, alg ES256, crv P-256).
  public static func coseKey(
    for publicKey: P256.Signing.PublicKey
  ) -> Data {
    // raw representation is x ‖ y, 32 bytes each
    let raw: Data = publicKey.rawRepresentation
    let x: Data = raw.prefix(32)
    let y: Data = raw.suffix(32)
    let key: CBORValue = .map([
      (key: .integer(1), value: .integer(2)),
      (key: .integer(3), value: .integer(Self.es256)),
      (key: .integer(-1), value: .integer(1)),
      (key: .integer(-2), value: .bytes(x)),
      (key: .integer(-3), value: .bytes(y)),
    ])
    return key.encoded
  }

  private static func randomBytes(
    count: Int,
    using generator: inout some RandomNumberGenerator
  ) -> Data {
    var bytes: Data = .init(capacity: count)
    while bytes.count < count {
      withUnsafeBytes(of: generator.next().littleEndian) { (value: UnsafeRawBufferPointer) in
        bytes.append(contentsOf: value)
      }
    }
    return bytes.prefix(count)
  }
}
