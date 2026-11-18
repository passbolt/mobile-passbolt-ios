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
import XCTest

@testable import PassboltMetadata
// swift-format-ignore: AlwaysUseLowerCamelCase
final class MetadataKeysServiceTests: LoadableFeatureTestCase<MetadataKeysService>, @unchecked Sendable {

  override class var testedImplementationScope: any FeaturesScope.Type {
    SessionScope.self
  }

  override class func testedImplementationRegister(
    _ registry: inout FeaturesRegistry
  ) {
    registry.usePassboltMetadataKeysService()
  }

  override func prepare() throws {
    self.set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1
      )
    )
    // pass-through implementations
    patch(
      \SessionCryptography.decryptMessage,
      with: { input, _ in .init(input) }
    )
    patch(
      \PGP.decrypt,
      with: { input, _, _ in .success(input) }
    )
    patch(
      \MetadataSessionKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \SessionCryptography.decryptAndVerifyMessage,
      with: { (input, _) async throws -> PGP.VerifiedMessage in
        .init(
          content: input.rawValue,
          signature: .init(
            signature: "",
            createdAt: .now,
            fingerprint: .empty,
            primaryFingerprint: .empty,
            keyID: .empty
          )
        )
      }
    )
    patch(
      \SessionCryptography.sessionDecryptor,
      with: {
        .init(
          decrypt: { ($0, .mock_1) },
          deinitialize: {}
        )
      }
    )
    patch(
      \PGP.decryptAndVerify,
      with: always(
        .failure(PGPIssue.error(underlyingError: MockError().asTheError()))
      )
    )
    patch(
      \PGP.configuredDecryptor,
      with: { _, _ in
        .init(decrypt: { ($0, nil) }, deinitialize: {})
      }
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([])
    )
    // Mocked keys all carry the fingerprint the DTO mock declares.
    patch(
      \PGP.extractFingerprint,
      with: always(.success("fingerprint"))
    )
    patch(
      \PGP.extractPublicKey,
      with: { _, _ in .success(.mock_ada) }
    )
    patch(
      \PGP.verifyPublicKeyFingerprint,
      with: { _, _ in .success(true) }
    )
  }

  func testGivenValidKey_MessageShouldBeDecrypted() async throws {
    let metadataKey = MetadataKeyDTO.mock
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([metadataKey])
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    let decrypted: Data? = try await testedInstance.decrypt(
      message: "TestMessage",
      resourceId: .mock_1,
      withSharedKeyId: metadataKey.id
    )
    XCTAssertNotNil(decrypted)
  }

  func testGivenInvalidKey_MessageShouldNotBeDecrypted() async throws {
    let metadataKey = MetadataKeyDTO.mock
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    let decrypted: Data? = try await testedInstance.decrypt(
      message: "TestMessage",
      resourceId: .mock_1,
      withSharedKeyId: metadataKey.id
    )
    XCTAssertNil(decrypted)
  }

  func testMessageEncryptedWithUserKey_shouldBeDecrypted() async throws {
    let testedInstance: MetadataKeysService = try self.testedInstance()
    let decrypted: Data? = try await testedInstance.decrypt(
      "TestMessage",
      .resource(.mock_1),
      .userKey
    )
    XCTAssertNotNil(decrypted)
  }

  func testTooLongPublicKey_shouldThrowError() throws {
    let metadataKey: MetadataKeyDTO = .mock(
      armoredKey: .init(stringLiteral: String(repeating: "a", count: 100001))
    )
    verifyIfTriggersValidationError(
      try metadataKey.validate(withPrivateKeys: []),
      validationRule: MetadataKeyDTO.ValidationRule.publicKeyTooLong
    )
  }

  func testTooLongPrivateKey_shouldThrowError() throws {
    let privateKey: MetadataDecryptedPrivateKey = .mock(
      armoredKey: .init(stringLiteral: String(repeating: "a", count: 100001))
    )
    let metadataKey: MetadataKeyDTO = .mock()
    verifyIfTriggersValidationError(
      try metadataKey.validate(withPrivateKeys: [privateKey]),
      validationRule: MetadataKeyDTO.ValidationRule.privateKeyTooLong
    )
  }

  func testMismatchingFingerPrint_shouldThrowError() throws {
    let privateKey: MetadataDecryptedPrivateKey = .mock(
      fingerPrint: "different"
    )
    let metadataKey: MetadataKeyDTO = .mock()
    verifyIfTriggersValidationError(
      try metadataKey.validate(withPrivateKeys: [privateKey]),
      validationRule: MetadataKeyDTO.ValidationRule.fingerprintsMismatch
    )
  }

  func testMismatchingObjectType_shouldThrowError() throws {
    let privateKey: MetadataDecryptedPrivateKey = .mock(
      objectType: .resourceMetadata
    )
    let metadataKey: MetadataKeyDTO = .mock(fingerPrint: "fingerprint")
    verifyIfTriggersValidationError(
      try metadataKey.validate(withPrivateKeys: [privateKey]),
      validationRule: MetadataKeyDTO.ValidationRule.invalidObjectType
    )
  }

  func testIfSessionKeyExists_shouldBeUsedToDecryptMessage() async throws {
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataSessionKeysFetchNetworkOperation.execute,
      with: always([.mock_1])
    )

    let usedSessionKeyExpectation: XCTestExpectation = .init(
      description: "Session key should be used to decrypt message."
    )

    patch(
      \PGP.decryptWithSessionKey,
      with: { input, sessionKey in
        usedSessionKeyExpectation.fulfill()
        return input
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    let result: Data? = try await testedInstance.decrypt(
      "message",
      .resource(.mock_1),
      .userKey
    )
    await fulfillment(of: [usedSessionKeyExpectation], timeout: 1.0)
    XCTAssertEqual(
      String(data: result!, encoding: .utf8),
      "message",
      "Message should be decrypted."
    )
  }

  func testInvalidSessionKey_shouldFallbackToStandardDecryptionMethods() async throws {
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    let decryptedUsingUserKeyExpectation: XCTestExpectation = .init(
      description: "Message should be decrypted using user key."
    )
    let attempetedToDecryptUsingSessionKeyExpectation: XCTestExpectation =
      .init(
        description: "Message should be attempted to decrypt using session key."
      )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataSessionKeysFetchNetworkOperation.execute,
      with: always([.mock_1])
    )
    patch(
      \PGP.decryptWithSessionKey,
      with: { _, _ in
        attempetedToDecryptUsingSessionKeyExpectation.fulfill()
        throw MockError()
      }
    )

    patch(
      \SessionCryptography.decryptMessage,
      with: { input, _ in
        decryptedUsingUserKeyExpectation.fulfill()
        return .init(input)
      }
    )
    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    let result: Data? = try await testedInstance.decrypt(
      "message",
      .resource(.mock_1),
      .userKey
    )
    XCTAssertEqual(
      String(data: result!, encoding: .utf8),
      "message",
      "Message should be decrypted."
    )

    await fulfillment(
      of: [
        decryptedUsingUserKeyExpectation,
        attempetedToDecryptUsingSessionKeyExpectation,
      ],
      timeout: 1.0
    )
  }

  func testMissingKeys_shouldBeSavedAfterBeingDecrypted() async throws {
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    let savedSessionKeysExpectation: XCTestExpectation = .init(
      description: "Session keys should be saved."
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataSessionKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \SessionCryptography.decryptMessage,
      with: always(
        """
        {
          "object_type": "PASSBOLT_SESSION_KEYS",
          "session_keys": []
        }
        """
      )
    )

    patch(
      \UsersPGPMessages.encryptMessageForUsers,
      with: always([
        .mock_1
      ])
    )

    patch(
      \MetadataSessionKeysUpdateNetworkOperation.execute,
      with: { input async throws -> EncryptedSessionKeysCache in
        savedSessionKeysExpectation.fulfill()
        XCTAssert(input.data.isEmpty == false, "Session key should be saved.")
        return .mock_1
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    _ = try await testedInstance.decrypt(
      "message",
      .resource(.mock_1),
      .userKey
    )
    try await testedInstance.sendSessionKeys()
    await fulfillment(of: [savedSessionKeysExpectation], timeout: 1.0)
  }

  func testGivenMessage_whenSharingRequested_shouldBeEncryptedWithValidKey() async throws {
    let message: String = "message"
    let encryptedMessage: ArmoredPGPMessage = .init(
      rawValue: "encryptedMessage"
    )
    let metadataKey = MetadataKeyDTO.mock
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([metadataKey])
    )

    patch(
      \PGP.encrypt,
      with: { _, _ in .success(encryptedMessage.rawValue) }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    let result: (ArmoredPGPMessage, MetadataKeyDTO.ID)? =
      try await testedInstance.encryptForSharing(message)
    XCTAssertEqual(result?.0, encryptedMessage)
    XCTAssertEqual(result?.1, metadataKey.id)
  }

  func testEncryptingForSharing_withSeveralActiveKeys_usesNewestKey() async throws {
    let newestKey: MetadataKeyDTO = .mock(id: .init(), fingerPrint: "fingerprint", modified: .now)
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([newestKey] + Array<MetadataKeyDTO>.olderActiveKeys)
    )
    patch(
      \PGP.encrypt,
      with: { _, _ in .success("encryptedMessage") }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    let result: (ArmoredPGPMessage, MetadataKeyDTO.ID)? = try await testedInstance.encryptForSharing("message")

    XCTAssertEqual(result?.1, newestKey.id, "Only the key checked by validation may be used for encryption.")
  }

  func testDeterminingKeyType_withSeveralActiveKeys_usesNewestKey() async throws {
    let newestKey: MetadataKeyDTO = .mock(id: .init(), fingerPrint: "fingerprint", modified: .now)
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([newestKey] + Array<MetadataKeyDTO>.olderActiveKeys)
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: false,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    XCTAssertEqual(
      testedInstance.determineKeyType(true),
      .sharedKey(newestKey.id),
      "Only the key checked by validation may be used for encryption."
    )
  }

  func testDeterminingKeyType_withActiveKeysModifiedAtSameTime_picksByLowestID() async throws {
    let modified: Date = .now
    let keys: Array<MetadataKeyDTO> = [
      .mock(id: .init(), fingerPrint: "fingerprint", modified: modified),
      .mock(id: .init(), fingerPrint: "fingerprint", modified: modified),
    ]
    let expectedID: MetadataKeyDTO.ID? =
      keys
      .map(\.id)
      .min(by: { (lhs: MetadataKeyDTO.ID, rhs: MetadataKeyDTO.ID) -> Bool in
        lhs.rawValue.rawValue.uuidString < rhs.rawValue.rawValue.uuidString
      })
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always(keys)
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: false,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    XCTAssertEqual(testedInstance.determineKeyType(true), expectedID.map(MetadataKeysService.EncryptionType.sharedKey))
  }

  func testDeterminingKeyType_whenNewestKeyHasNoPrivateCopy_shouldNotFallBackToOlderKey() async throws {
    let newestKey: MetadataKeyDTO = .mock(id: .init(), fingerPrint: "fingerprint", modified: .now, privateKeys: [])
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([newestKey] + Array<MetadataKeyDTO>.olderActiveKeys)
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: false,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    XCTAssertNil(testedInstance.determineKeyType(true))
  }

  func testGivenMessage_whenSharingRequestedAndNoKeysAreExpired_shouldReturnNil() async throws {
    let metadataKey: MetadataKeyDTO = .mock(expired: .now)
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([metadataKey])
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    let result: (ArmoredPGPMessage, MetadataKeyDTO.ID)? = try await testedInstance.encryptForSharing("message")
    XCTAssertNil(result)
  }

  func testSendingSessionKeys_whenReceivingHTTPConflictStatus_shouldRefreshKeysAndRetry() async throws {
    let sendSessionKeysExpectation: XCTestExpectation = .init(
      description: "Session keys should be sent."
    )
    let refreshKeysExpectation: XCTestExpectation = .init(
      description: "Keys should be refreshed."
    )
    sendSessionKeysExpectation.expectedFulfillmentCount = 2
    patch(
      \MetadataSessionKeysFetchNetworkOperation.execute,
      with: { () async throws -> [EncryptedSessionKeyBundle] in
        refreshKeysExpectation.fulfill()
        return []
      }
    )
    patch(
      \MetadataSessionKeysUpdateNetworkOperation.execute,
      with: {
        input async throws -> EncryptedSessionKeysCache in
        sendSessionKeysExpectation.fulfill()
        throw HTTPConflict.error(
          request: .init(),
          response: .init(
            url: .test,
            statusCode: 409,
            headers: [:],
            body: Data()
          )
        )
      }
    )
    patch(
      \UsersPGPMessages.encryptMessageForUsers,
      with: always([.mock_1])
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    asyncTestThrows(
      HTTPConflict.self,
      test: {
        // force decryption, so that there are keys to send
        _ = try await testedInstance.decrypt(
          "message",
          .resource(.mock_1),
          .userKey
        )
        try await testedInstance.sendSessionKeys()
      }
    )

    await fulfillment(
      of: [sendSessionKeysExpectation, refreshKeysExpectation],
      timeout: 1.0
    )
  }

  func testSessionKeysSubmission_whenNoNewKeyIsDecrypted_shouldBeSkipped() async throws {
    let sendSessionKeysExpectation: XCTestExpectation = expectation(description: "Session keys should not be sent.")
    sendSessionKeysExpectation.isInverted = true
    patch(
      \MetadataSessionKeysUpdateNetworkOperation.execute,
      with: { _ async throws -> EncryptedSessionKeysCache in
        sendSessionKeysExpectation.fulfill()
        return .mock_1
      }
    )
    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.sendSessionKeys()
    await fulfillment(of: [sendSessionKeysExpectation], timeout: 1.0)
  }

  // MARK: Session keys bundle signature

  func testSessionKeysBundle_isVerifiedWithOwnPublicKey_whenFetched() async throws {
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataSessionKeysFetchNetworkOperation.execute,
      with: always([.mock_1])
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "own public key")])
    )
    let verificationKeys: CriticalState<Array<ArmoredPGPPublicKey?>> = .init(.init())
    patch(
      \SessionCryptography.decryptMessage,
      with: { (input: ArmoredPGPMessage, publicKey: ArmoredPGPPublicKey?) async throws -> String in
        verificationKeys.access { $0.append(publicKey) }
        return input.rawValue
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    XCTAssertEqual(verificationKeys.get(), ["own public key"])
  }

  func testSessionKeysBundle_isNotUsed_whenSignatureVerificationFails() async throws {
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataSessionKeysFetchNetworkOperation.execute,
      with: always([.mock_1])
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "own public key")])
    )
    // decrypts, but the signature does not verify against the given key
    patch(
      \SessionCryptography.decryptMessage,
      with: { (input: ArmoredPGPMessage, publicKey: ArmoredPGPPublicKey?) async throws -> String in
        guard publicKey == .none
        else { throw MockIssue.error() }
        return input.rawValue
      }
    )
    let usedSessionKey: CriticalState<Bool> = .init(false)
    patch(
      \PGP.decryptWithSessionKey,
      with: { (input: String, _: SessionKey) throws -> String? in
        usedSessionKey.set(true)
        return input
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    _ = try await testedInstance.decrypt(
      "message",
      .resource(.mock_1),
      .userKey
    )

    XCTAssertFalse(usedSessionKey.get())
  }

  func testSessionKeysUpdateResponse_isVerifiedWithOwnPublicKey() async throws {
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "own public key")])
    )
    patch(
      \UsersPGPMessages.encryptMessageForUsers,
      with: always([.mock_1])
    )
    patch(
      \MetadataSessionKeysUpdateNetworkOperation.execute,
      with: always(.mock_1)
    )
    let responseVerificationKeys: CriticalState<Array<ArmoredPGPPublicKey?>> = .init(.init())
    patch(
      \SessionCryptography.decryptMessage,
      with: { (input: ArmoredPGPMessage, publicKey: ArmoredPGPPublicKey?) async throws -> String in
        if input == EncryptedSessionKeysCache.mock_1.data {
          responseVerificationKeys.access { $0.append(publicKey) }
        }
        return input.rawValue
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    // force decryption, so that there are keys to send
    _ = try await testedInstance.decrypt(
      "message",
      .resource(.mock_1),
      .userKey
    )
    try await testedInstance.sendSessionKeys()

    XCTAssertEqual(responseVerificationKeys.get(), ["own public key"])
  }

  func testSessionKeysUpdateResponse_isNotCached_andIsResent_whenSignatureVerificationFails() async throws {
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "own public key")])
    )
    patch(
      \UsersPGPMessages.encryptMessageForUsers,
      with: always([.mock_1])
    )
    let updateCalls: CriticalState<Int> = .init(0)
    patch(
      \MetadataSessionKeysUpdateNetworkOperation.execute,
      with: { (_: EncryptedSessionKeysCache) async throws -> EncryptedSessionKeysCache in
        updateCalls.access { $0 += 1 }
        return .mock_1
      }
    )
    patch(
      \SessionCryptography.decryptMessage,
      with: { (input: ArmoredPGPMessage, _: ArmoredPGPPublicKey?) async throws -> String in
        guard input != EncryptedSessionKeysCache.mock_1.data
        else { throw MockIssue.error() }
        return input.rawValue
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    // force decryption, so that there are keys to send
    _ = try await testedInstance.decrypt(
      "message",
      .resource(.mock_1),
      .userKey
    )
    for _ in 0 ..< 2 {
      do {
        try await testedInstance.sendSessionKeys()
        XCTFail("Response with an unverified signature should not be accepted.")
      }
      catch {
        XCTAssertTrue(error is MockIssue)
      }
    }
    // local keys are kept as new, so they are sent again

    XCTAssertEqual(updateCalls.get(), 2)
  }

  func testMetadataPinnedKeyValidation_whenThereIsNoKeyOnServer_andNoKeyInLocalStorage_shouldPass() async throws {
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(nil)
    )
    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    await assertValid(
      try await testedInstance.validatePinnedKey(),
      "Validation should pass when there is no key on server and no key in local storage."
    )
  }

  func testMetadataPinnedKeyValidation_whenThereIsNoKeyOnServer_andKeyInLocalStorageExists_shouldFail() async throws {
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(MetadataPinnedKeyMock.mock.data)
    )
    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .deleted,
      "Validation should fail when there is no key on server and key in local storage exists."
    )
  }

  func testMetadataPinnedKeyValidation_whenServerKeyIsReplacedAndFingerprintIsEchoed_shouldFail() async throws {
    let pinnedFingerprint: Fingerprint = "PINNED_FINGERPRINT"
    let replacedKeyFingerprint: Fingerprint = "REPLACED_KEY_FINGERPRINT"
    let modificationDate: Date = .now
    // Server serves a different armored key while echoing the pinned fingerprint and modification date.
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: pinnedFingerprint,
      armoredKey: "replaced armored public key",
      modified: modificationDate,
      modifiedBy: .mock_admin
    )
    let localKey: MetadataPinnedKeyMock = .init(
      fingerPrint: pinnedFingerprint,
      modified: modificationDate
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(localKey.data)
    )
    // The armored key does not carry the fingerprint the server declares for it.
    patch(
      \PGP.extractFingerprint,
      with: always(.success(replacedKeyFingerprint))
    )
    patch(
      \UserDetailsFetchDatabaseOperation.execute,
      with: always(.mock_1)
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    let result: MetadataKeysService.KeyValidationResult = try await testedInstance.validatePinnedKey()
    // Asserting only that the key is rejected - the reported failure reason depends on how the fix
    // surfaces it, and pinning that here would over constrain the implementation.
    XCTAssertNotEqual(
      result,
      .valid,
      """
      Validation should fail when the server replaces the metadata key while echoing the pinned
      fingerprint and modification date. The fingerprint has to be computed from the armored key
      instead of being taken from the server provided field.
      """
    )
  }

  func testMetadataPinnedKeyValidation_whenThereIsNoPinnedKey_andDeclaredFingerprintDiffers_shouldFail()
    async throws
  {
    let declaredFingerprint: Fingerprint = "DECLARED_FINGERPRINT"
    let actualFingerprint: Fingerprint = "ACTUAL_KEY_FINGERPRINT"
    // Fresh install - no pinned key to compare against.
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: declaredFingerprint,
      modified: .now,
      modifiedBy: .mock_admin
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(nil)
    )
    patch(
      \PGP.extractFingerprint,
      with: always(.success(actualFingerprint))
    )
    patch(
      \UserDetailsFetchDatabaseOperation.execute,
      with: always(.mock_1)
    )
    patch(
      \MetadataKeyDataStore.storePinnedMetadataKey,
      with: { _, _ throws -> Void in
        XCTFail("A key the server misdeclared must never be pinned.")
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .changed("mock 1", actualFingerprint),
      """
      Validation should fail when the server declares a fingerprint that the served key does not
      carry, also without a pinned key - it is the only signal available on a fresh install.
      """
    )
  }

  func testPinnedKeyValidation_whenServerKeyIsSignedByCurrentUserAndNoKeyInLocalStorage_shouldPass() async throws {
    let currentUserFingerprint: Fingerprint = "CURRENT_USER_FINGERPRINT"
    let modificationDate: Date = .now
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: modificationDate,
      modifiedBy: .mock_1
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(nil)
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private key")
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success(currentUserFingerprint)
          : .success("fingerprint")
      }
    )
    patch(
      \SessionCryptography.encryptAndSignMessage,
      with: always(.init(rawValue: "signed message"))
    )
    patch(
      \MetadataUpdatePrivateKeyNetworkOperation.execute,
      with: always(
        .init(userId: .mock_1, data: "", createdBy: nil, modifiedBy: nil)
      )
    )
    patch(
      \PGP.decryptAndVerify,
      with: always(
        .success(
          .init(
            content: MetadataKeyDTO.MetadataPrivateKey
              .encryptedData(
                fingerprint: "fingerprint",
                armoredKey: "armored_key"
              )
              .stringValue!,
            // Signature fingerprint matches current user's fingerprint
            signature: .init(
              signature: "signature",
              createdAt: .now,
              fingerprint: currentUserFingerprint,
              primaryFingerprint: currentUserFingerprint,
              keyID: "signature key id"
            )
          )
        )
      )
    )

    let savedPinnedKeyExpectation: XCTestExpectation = .init(
      description: "Pinned key should be saved."
    )
    patch(
      \MetadataKeyDataStore.storePinnedMetadataKey,
      with: { _, _ throws -> Void in
        savedPinnedKeyExpectation.fulfill()
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    await assertValid(
      try await testedInstance.validatePinnedKey(),
      """
      Validation should pass when there is key on server
      and key in local storage does not exist and key is signed by current user.
      """
    )

    await fulfillment(of: [savedPinnedKeyExpectation], timeout: 1.0)
  }

  func
    testPinnedKeyValidation_whenKeyOnServerAndLocalStorageExists_andKeyFingerPrintAndModificationDateMatches()
    async throws
  {
    let modificationDate: Date = .now
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: modificationDate,
      modifiedBy: .mock_admin
    )
    let localKey: MetadataPinnedKeyMock = .init(
      fingerPrint: Fingerprint("fingerprint"),
      modified: modificationDate
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(localKey.data)
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    await assertValid(
      try await testedInstance.validatePinnedKey(),
      """
      Validation should pass when there is key on server 
      and key in local storage exists and key fingerprint and modification date matches.
      """
    )
  }

  func testMetadataPinnedKeyValidation_whenKeyDataMismatches_andItIsNotSignedByUser_shouldFail() async throws {
    let modificationDate: Date = .now
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: modificationDate,
      modifiedBy: .mock_admin
    )
    let localKey: MetadataPinnedKeyMock = .init(
      fingerPrint: Fingerprint("fingerprint"),
      modified: modificationDate.addingTimeInterval(-120)
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(localKey.data)
    )
    patch(
      \UserDetailsFetchDatabaseOperation.execute,
      with: always(.mock_1)
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .changed("mock 1", "fingerprint"),
      """
      Validation should fail if keys fingerprint or modification date mismatches
      and key is not signed by user.
      """
    )
  }

  func
    testMetadataPinnedKeyValidation_whenKeyDataMismatches_andItIsSignedByDifferentUser_shouldFail()
    async throws
  {
    let currentUserFingerprint: Fingerprint = "CURRENT_USER_FINGERPRINT"
    let attackerFingerprint: Fingerprint = "ATTACKER_FINGERPRINT"
    let modificationDate: Date = .now
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: modificationDate,
      modifiedBy: .mock_admin
    )
    let localKey: MetadataPinnedKeyMock = .init(
      fingerPrint: Fingerprint("fingerprint"),
      modified: modificationDate.addingTimeInterval(-120)  // Server key is newer
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(localKey.data)
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private key")
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success(currentUserFingerprint)
          : .success("fingerprint")
      }
    )
    patch(
      \PGP.decryptAndVerify,
      with: always(
        .success(
          .init(
            content: MetadataKeyDTO.MetadataPrivateKey
              .encryptedData(
                fingerprint: "fingerprint",
                armoredKey: "armored_key"
              )
              .stringValue!,
            signature: .init(
              signature: "signature",
              createdAt: .now,
              fingerprint: attackerFingerprint,
              primaryFingerprint: attackerFingerprint,
              keyID: "attacker key id"
            )
          )
        )
      )
    )
    patch(
      \UserDetailsFetchDatabaseOperation.execute,
      with: always(.mock_1)
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .changed("mock 1", "fingerprint"),
      """
      Validation should fail when the key is signed by a different user,
      even if the signature is valid. Only signatures from the current user should be trusted.
      """
    )
  }

  func
    testMetadataPinnedKeyValidation_whenKeyDataMismatches_andItIsSignedByUserButItIsOlder_shouldFail()
    async throws
  {
    let currentUserFingerprint: Fingerprint = "CURRENT_USER_FINGERPRINT"
    let modificationDate: Date = .now
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: modificationDate,
      modifiedBy: .mock_admin
    )
    let localKey: MetadataPinnedKeyMock = .init(
      fingerPrint: Fingerprint("fingerprint"),
      modified: modificationDate.addingTimeInterval(120)
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(localKey.data)
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private key")
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success(currentUserFingerprint)
          : .success("fingerprint")
      }
    )
    patch(
      \PGP.decryptAndVerify,
      with: always(
        .success(
          .init(
            content: MetadataKeyDTO.MetadataPrivateKey
              .encryptedData(
                fingerprint: "fingerprint",
                armoredKey: "armored_key"
              )
              .stringValue!,
            signature: .init(
              signature: "signature",
              createdAt: .now,
              fingerprint: currentUserFingerprint,
              primaryFingerprint: currentUserFingerprint,
              keyID: "signature key id"
            )
          )
        )
      )
    )

    patch(
      \UserDetailsFetchDatabaseOperation.execute,
      with: always(.mock_1)
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .changed("mock 1", "fingerprint"),
      """
      Validation should fail if keys fingerprint or modification date mismatches,
      key is signed by user but server side key is older.
      """
    )
  }

  func
    testMetadataPinnedKeyValidation_whenKeyDataMismatches_andItIsSignedByUserButItIsNewer_shouldPassAndStoreNewKey()
    async throws
  {
    let currentUserFingerprint: Fingerprint = "CURRENT_USER_FINGERPRINT"
    let modificationDate: Date = .now
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: modificationDate,
      modifiedBy: .mock_admin
    )
    let localKey: MetadataPinnedKeyMock = .init(
      fingerPrint: Fingerprint("fingerprint"),
      modified: modificationDate.addingTimeInterval(-120)
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(localKey.data)
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private key")
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success(currentUserFingerprint)
          : .success("fingerprint")
      }
    )
    patch(
      \SessionCryptography.decryptAndVerifyMessage,
      with: { (input, _) async throws -> PGP.VerifiedMessage in
        .init(
          content: MetadataKeyDTO.MetadataPrivateKey
            .encryptedData(
              fingerprint: "fingerprint",
              armoredKey: "armored_key"
            )
            .stringValue!,
          signature: .init(
            signature: "signature",
            createdAt: .now,
            fingerprint: currentUserFingerprint,
            primaryFingerprint: currentUserFingerprint,
            keyID: "signature key id"
          )
        )
      }
    )

    let savedPinnedKeyExpectation: XCTestExpectation = .init(
      description: "Pinned key should be saved."
    )
    patch(
      \MetadataKeyDataStore.storePinnedMetadataKey,
      with: { _, _ throws -> Void in
        savedPinnedKeyExpectation.fulfill()
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    await assertValid(
      try await testedInstance.validatePinnedKey(),
      """
      Validation should pass if keys fingerprint or modification date mismatches,
      key is signed by current user and server side key is newer.
      """
    )
    await fulfillment(of: [savedPinnedKeyExpectation], timeout: 1.0)
  }

  func testMetadataPinnedKeyValidation_whenSignatureVerificationFails_shouldNotCountAsSigned() async throws {
    let currentUserFingerprint: Fingerprint = "CURRENT_USER_FINGERPRINT"
    let modificationDate: Date = .now
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: modificationDate,
      modifiedBy: .mock_admin
    )
    let localKey: MetadataPinnedKeyMock = .init(
      fingerPrint: Fingerprint("fingerprint"),
      modified: modificationDate.addingTimeInterval(-120)  // Server key is newer
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: always(localKey.data)
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success(currentUserFingerprint)
          : .success("fingerprint")
      }
    )
    // Verification fails - the copy falls back to plain decryption and carries no signature.
    patch(
      \SessionCryptography.decryptAndVerifyMessage,
      with: alwaysThrow(PGPIssue.error(underlyingError: MockError().asTheError()))
    )
    patch(
      \UserDetailsFetchDatabaseOperation.execute,
      with: always(.mock_1)
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .changed("mock 1", "fingerprint"),
      """
      A metadata private key copy whose signature does not verify must not count as signed by the
      current user, even when the server side key is newer than the pinned one.
      """
    )
  }

  func testTrustingKey_withoutActiveKey_shouldDoNothig() async throws {
    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.trustKey("fingerprint")
    // no error should be thrown, no mock should be needed
  }

  func testTrustingKey_shouldStore_signKey_andSendToServer() async throws {
    let currentUserFingerprint: Fingerprint = "CURRENT_USER_FINGERPRINT"
    let differentFingerprint: Fingerprint = "DIFFERENT_FINGERPRINT"
    let fetchKeyExpectation: XCTestExpectation = .init(
      description: "Key should be fetched."
    )
    fetchKeyExpectation.expectedFulfillmentCount = 2  // should be fetched on initialization and after success
    let modificationDate: Date = .now
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: modificationDate,
      modifiedBy: .mock_admin
    )

    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: { input async throws -> [MetadataKeyDTO] in
        fetchKeyExpectation.fulfill()
        return [serverKey]
      }
    )
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private key")
    )

    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success(currentUserFingerprint)
          : .success("fingerprint")
      }
    )

    patch(
      \SessionCryptography.decryptAndVerifyMessage,
      with: { (input, _) async throws -> PGP.VerifiedMessage in
        .init(
          content: input.rawValue,
          signature: .init(
            signature: "different_signature",
            createdAt: .now,
            fingerprint: differentFingerprint,
            primaryFingerprint: differentFingerprint,
            keyID: "different_key_id"
          )
        )
      }
    )
    patch(
      \SessionCryptography.encryptAndSignMessage,
      with: always(.init(rawValue: "signed message"))
    )
    patch(
      \PGP.encryptAndSign,
      with: always(.success("signed message"))
    )
    patch(
      \MetadataUpdatePrivateKeyNetworkOperation.execute,
      with: always(
        .init(userId: .mock_1, data: "", createdBy: nil, modifiedBy: nil)
      )
    )

    let storeKeyExpectation: XCTestExpectation = .init(
      description: "Key should be stored."
    )
    patch(
      \MetadataKeyDataStore.storePinnedMetadataKey,
      with: { _, _ throws -> Void in
        storeKeyExpectation.fulfill()
      }
    )
    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    try await testedInstance.trustKey("fingerprint")

    await fulfillment(
      of: [storeKeyExpectation, fetchKeyExpectation],
      timeout: 1.0
    )
  }

  func testTrustingKey_whenUpdateReturnsHTTPConflict_shouldStillPinLocally() async throws {
    let currentUserFingerprint: Fingerprint = "CURRENT_USER_FINGERPRINT"
    let differentFingerprint: Fingerprint = "DIFFERENT_FINGERPRINT"
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: .now,
      modifiedBy: .mock_admin
    )

    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private key")
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success(currentUserFingerprint)
          : .success("fingerprint")
      }
    )
    patch(
      \SessionCryptography.decryptAndVerifyMessage,
      with: { (input, _) async throws -> PGP.VerifiedMessage in
        .init(
          content: input.rawValue,
          signature: .init(
            signature: "different_signature",
            createdAt: .now,
            fingerprint: differentFingerprint,
            primaryFingerprint: differentFingerprint,
            keyID: "different_key_id"
          )
        )
      }
    )
    patch(
      \SessionCryptography.encryptAndSignMessage,
      with: always(.init(rawValue: "signed message"))
    )
    patch(
      \PGP.encryptAndSign,
      with: always(.success("signed message"))
    )
    // Server reports the current user has already edited this private key (409).
    patch(
      \MetadataUpdatePrivateKeyNetworkOperation.execute,
      with: { _ async throws -> MetadataUpdatePrivateKeyNetworkOperationDescription.Output in
        // 400 envelope returned when the key was already edited by this user.
        throw NetworkRequestValidationFailure.error(
          validationViolations: [
            "header": [
              "message": "The metadata private key was already edited by the user.",
              "code": 400,
            ] as Dictionary<String, Sendable>,
            "body": "",
          ]
        )
      }
    )

    let storeKeyExpectation: XCTestExpectation = .init(
      description: "Key should be pinned locally despite the update conflict."
    )
    patch(
      \MetadataKeyDataStore.storePinnedMetadataKey,
      with: { _, _ throws -> Void in
        storeKeyExpectation.fulfill()
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    // Must not rethrow - signature already exists server-side.
    try await testedInstance.trustKey("fingerprint")

    await fulfillment(of: [storeKeyExpectation], timeout: 1.0)
  }

  func testTrustingKey_whenUpdateReturnsUnrelatedValidationFailure_shouldRethrow() async throws {
    let currentUserFingerprint: Fingerprint = "CURRENT_USER_FINGERPRINT"
    let differentFingerprint: Fingerprint = "DIFFERENT_FINGERPRINT"
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: .now,
      modifiedBy: .mock_admin
    )

    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private key")
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success(currentUserFingerprint)
          : .success("fingerprint")
      }
    )
    patch(
      \SessionCryptography.decryptAndVerifyMessage,
      with: { (input, _) async throws -> PGP.VerifiedMessage in
        .init(
          content: input.rawValue,
          signature: .init(
            signature: "different_signature",
            createdAt: .now,
            fingerprint: differentFingerprint,
            primaryFingerprint: differentFingerprint,
            keyID: "different_key_id"
          )
        )
      }
    )
    patch(
      \SessionCryptography.encryptAndSignMessage,
      with: always(.init(rawValue: "signed message"))
    )
    patch(
      \PGP.encryptAndSign,
      with: always(.success("signed message"))
    )
    patch(
      \MetadataUpdatePrivateKeyNetworkOperation.execute,
      with: { _ async throws -> MetadataUpdatePrivateKeyNetworkOperationDescription.Output in
        // A different 400 that must NOT be swallowed.
        throw NetworkRequestValidationFailure.error(
          validationViolations: [
            "header": [
              "message": "The data is not valid.",
              "code": 400,
            ] as Dictionary<String, Sendable>,
            "body": "",
          ]
        )
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    asyncTestThrows(
      NetworkRequestValidationFailure.self,
      test: {
        try await testedInstance.trustKey("fingerprint")
      }
    )
  }

  func testTrustingKey_ifAlreadySignedByCurrentUser_shouldNotSignAndSendToServer()
    async throws
  {
    let currentUserFingerprint: Fingerprint = "CURRENT_USER_FINGERPRINT"
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: .now,
      modifiedBy: .mock_admin
    )

    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \AccountPassphraseStorage.loadAccountPassphrase,
      with: always("passphrase")
    )
    patch(
      \AccountPrivateKeyStorage.loadAccountPrivateKey,
      with: always("private key")
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success(currentUserFingerprint)
          : .success("fingerprint")
      }
    )
    patch(
      \SessionCryptography.encryptAndSignMessage,
      with: always(.init(rawValue: "signed message"))
    )
    patch(
      \PGP.decryptAndVerify,
      with: always(
        .success(
          .init(
            content:
              """
              {
                "fingerprint": "fingerprint",
                "armored_key": "",
                "object_type": "\(MetadataObjectType.privateKeyMetadata.rawValue)"
              }
              """,
            signature: .init(
              signature: "",
              createdAt: .now,
              fingerprint: currentUserFingerprint,
              primaryFingerprint: currentUserFingerprint,
              keyID: "key id"
            )
          )
        )
      )
    )
    patch(
      \MetadataUpdatePrivateKeyNetworkOperation.execute,
      with: always(
        .init(userId: .mock_1, data: "", createdBy: nil, modifiedBy: nil)
      )
    )
    let storeKeyExpectation: XCTestExpectation = .init(
      description: "Key should be stored."
    )
    patch(
      \MetadataKeyDataStore.storePinnedMetadataKey,
      with: { _, _ throws -> Void in
        storeKeyExpectation.fulfill()
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    try await testedInstance.trustKey("fingerprint")
    await fulfillment(of: [storeKeyExpectation], timeout: 1.0)
  }

  func testTrustingKey_whenDeclaredFingerprintDiffers_shouldThrowAndNotStore() async throws {
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "DECLARED_FINGERPRINT",
      modified: .now,
      modifiedBy: .mock_admin
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \PGP.extractFingerprint,
      with: always(.success("ACTUAL_KEY_FINGERPRINT"))
    )
    patch(
      \MetadataKeyDataStore.storePinnedMetadataKey,
      with: { _, _ throws -> Void in
        XCTFail("Nothing should be pinned.")
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    do {
      try await testedInstance.trustKey("ACTUAL_KEY_FINGERPRINT")
      XCTFail("Trusting a key the server misdeclared should fail.")
    }
    catch is PGPFingerprintMismatch {
      // expected
    }
  }

  func testTrustingKey_whenCurrentUserPublicKeyDoesNotMatchAccount_shouldNotSignNorStore() async throws {
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: .now,
      modifiedBy: .mock_admin
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "server provided key")])
    )
    // Stored key for the current user is not the one the account was created with.
    patch(
      \PGP.verifyPublicKeyFingerprint,
      with: { _, _ in .success(false) }
    )
    patch(
      \MetadataKeyDataStore.storePinnedMetadataKey,
      with: { _, _ throws -> Void in
        XCTFail("Nothing should be pinned.")
      }
    )
    // Signing and the update operation are left unpatched - reaching either trips the placeholder.

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    do {
      try await testedInstance.trustKey("fingerprint")
      XCTFail(
        """
        Trusting the metadata key should fail when the public key stored for the current user does
        not match the account fingerprint.
        """
      )
    }
    catch {
      // expected
    }
  }

  func testMetadataKeys_whenPrivateKeyBelongsToDifferentPair_shouldNotBeCached() async throws {
    let serverKey: MetadataKeyDTO = .mock(
      fingerPrint: "fingerprint",
      modified: .now,
      modifiedBy: .mock_admin
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([serverKey])
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: true,
          zeroKnowledgeKeyShare: false
        )
      )
    )
    // The private key copy derives to a public key of a different pair.
    patch(
      \PGP.extractPublicKey,
      with: { _, _ in .success("other pair public key") }
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "other pair public key"
          ? .success("OTHER_PAIR_FINGERPRINT")
          : .success("fingerprint")
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    XCTAssertNil(
      testedInstance.determineKeyType(true),
      "A metadata key whose private key belongs to a different pair must not be cached."
    )
  }

  func testDeterminingKeyToUse_whenResourceIsShared_shouldUseSharedKey()
    async throws
  {

    let metadataKey = MetadataKeyDTO.mock
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([metadataKey])
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: true,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    let keyType: MetadataKeysService.EncryptionType? =
      testedInstance.determineKeyType(true)
    XCTAssertNotNil(keyType, "Key type should not be nil.")
    XCTAssertEqual(
      keyType,
      .sharedKey(metadataKey.id),
      "Key type should be shared key."
    )
  }

  func
    testDeterminingKeyToUse_whenResourceIsNotSharedAndUsageOfPersonalKeysIsAllowed_shouldUseUserKey()
  {
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: true,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    let testedInstance: MetadataKeysService = try! self.testedInstance()

    let keyType: MetadataKeysService.EncryptionType? =
      testedInstance.determineKeyType(false)
    XCTAssertNotNil(keyType, "Key type should not be nil.")
    XCTAssertEqual(
      keyType,
      .userKey,
      "Key type should be user key."
    )
  }

  func
    testDeterminingKeyToUse_whenResourceIsSharedAndUsageOfPersonalKeyIsNotAllowed_shouldUseSharedKey()
    async throws
  {
    let metadataKey = MetadataKeyDTO.mock
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([metadataKey])
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: false,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    let testedInstance: MetadataKeysService = try! self.testedInstance()
    try await testedInstance.initialize()
    let keyType: MetadataKeysService.EncryptionType? =
      testedInstance.determineKeyType(false)
    XCTAssertNotNil(keyType, "Key type should not be nil.")
    XCTAssertEqual(
      keyType,
      .sharedKey(metadataKey.id),
      "Key type should be shared key."
    )
  }

  func
    testDeterminingKeyToUse_whenSharedKeyShouldBeUsed_AndThereAreNoSharedKeys_shouldReturnNil()
    async throws
  {
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: false,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    let testedInstance: MetadataKeysService = try! self.testedInstance()
    try await testedInstance.initialize()
    let keyType: MetadataKeysService.EncryptionType? =
      testedInstance.determineKeyType(true)
    XCTAssertNil(keyType, "Key should be nil")
  }

  // MARK: - ensureCanEncrypt Tests

  func testEnsureCanEncrypt_whenMetadataDisabled_shouldNotThrow() async throws {
    // Setup: SessionConfiguration with metadata.enabled = false (default mock_1), v5 resource
    // The default test setup uses mock_1 which has metadata.enabled = false
    let resource: Resource = .init(
      id: .mock_1,
      type: .mock_v5_default,
      permission: .owner,
      permissions: [.user(id: .mock_ada, permission: .owner, permissionID: .init())]
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()

    // Should not throw because metadata is disabled - early return
    try await testedInstance.ensureCanEncrypt(resource: resource)
  }

  func testEnsureCanEncrypt_whenResourceIsV4Type_shouldNotThrow() async throws {
    // Setup: SessionConfiguration with metadata.enabled = true, v4 resource
    self.set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1.with(metadataEnabled: true)
      )
    )

    let resource: Resource = .init(
      id: .mock_1,
      type: .mock_default,  // .passwordWithDescription is a v4 type
      permission: .owner,
      permissions: [.user(id: .mock_ada, permission: .owner, permissionID: .init())]
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()

    // Should not throw because resource is v4 type - early return
    try await testedInstance.ensureCanEncrypt(resource: resource)
  }

  func testEnsureCanEncrypt_whenResourceIsTOTPType_shouldNotThrow() async throws {
    // Setup: SessionConfiguration with metadata.enabled = true, totp resource (v4 type)
    self.set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1.with(metadataEnabled: true)
      )
    )

    let resource: Resource = .init(
      id: .mock_1,
      type: .mock_totp,  // .totp is a v4 type
      permission: .owner,
      permissions: [.user(id: .mock_ada, permission: .owner, permissionID: .init())]
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()

    // Should not throw because resource is v4 type - early return
    try await testedInstance.ensureCanEncrypt(resource: resource)
  }

  func testEnsureCanEncrypt_whenV5ResourceAndMetadataEnabled_andNoSharedKey_shouldThrow() async throws {
    // Setup: SessionConfiguration with metadata.enabled = true, v5 resource, no shared keys
    self.set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1.with(metadataEnabled: true)
      )
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: false,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    // Shared resource (non-owner permission)
    let resource: Resource = .init(
      id: .mock_1,
      type: .mock_v5_default,
      permission: .read,
      permissions: [
        .user(id: .mock_ada, permission: .read, permissionID: .init()),
        .user(id: .mock_1, permission: .owner, permissionID: .init()),
      ]
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    // Should throw MetadataEncryptionKeyUnavailableError
    asyncTestThrows(
      MetadataEncryptionKeyUnavailableError.self,
      test: {
        try await testedInstance.ensureCanEncrypt(resource: resource)
      }
    )
  }

  func testEnsureCanEncrypt_whenV5ResourceAndMetadataEnabled_andSharedKeyAvailable_shouldNotThrow() async throws {
    // Setup: SessionConfiguration with metadata.enabled = true, v5 resource, shared key available
    self.set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1.with(metadataEnabled: true)
      )
    )
    let metadataKey = MetadataKeyDTO.mock
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([metadataKey])
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: false,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    // Shared resource
    let resource: Resource = .init(
      id: .mock_1,
      type: .mock_v5_default,
      permission: .read,
      permissions: [
        .user(id: .mock_ada, permission: .read, permissionID: .init()),
        .user(id: .mock_1, permission: .owner, permissionID: .init()),
      ]
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    // Should not throw because shared key is available
    try await testedInstance.ensureCanEncrypt(resource: resource)
  }

  func testEnsureCanEncrypt_whenV5ResourceIsShared_andNoSharedKey_shouldThrow() async throws {
    // Setup: v5 shared resource, no shared keys, metadata enabled
    self.set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1.with(metadataEnabled: true)
      )
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: true,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    // Owner resource but with multiple permissions (shared)
    let resource: Resource = .init(
      id: .mock_1,
      type: .mock_v5_default,
      permission: .owner,
      permissions: [
        .user(id: .mock_ada, permission: .owner, permissionID: .init()),
        .user(id: .mock_1, permission: .read, permissionID: .init()),
      ]
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    // Should throw because resource is shared and no shared key is available
    asyncTestThrows(
      MetadataEncryptionKeyUnavailableError.self,
      test: {
        try await testedInstance.ensureCanEncrypt(resource: resource)
      }
    )
  }

  func testEnsureCanEncrypt_whenPersonalKeysAllowed_andResourceNotShared_shouldNotThrow() async throws {
    // Setup: v5 non-shared resource, personal keys allowed, metadata enabled
    self.set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1.with(metadataEnabled: true)
      )
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: true,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    // Non-shared resource (owner with single permission)
    let resource: Resource = .init(
      id: .mock_1,
      type: .mock_v5_default,
      permission: .owner,
      permissions: [.user(id: .mock_ada, permission: .owner, permissionID: .init())]
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    // Should not throw because personal keys are allowed and resource is not shared
    try await testedInstance.ensureCanEncrypt(resource: resource)
  }

  func testEnsureCanEncrypt_whenResourceInSharedFolder_andNoSharedKey_shouldThrow() async throws {
    // Setup: v5 resource in shared folder, no shared keys, metadata enabled
    self.set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1.with(metadataEnabled: true)
      )
    )
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \MetadataSettingsService.keysSettings,
      with: always(
        .init(
          allowUsageOfPersonalKeys: true,
          zeroKnowledgeKeyShare: false
        )
      )
    )

    // Resource in shared folder
    let resource: Resource = .init(
      id: .mock_1,
      path: [.init(id: .mock_1, name: "Shared Folder", shared: true)],
      type: .mock_v5_default,
      permission: .owner,
      permissions: [.user(id: .mock_ada, permission: .owner, permissionID: .init())]
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()

    // Should throw because folder is shared and no shared key is available
    asyncTestThrows(
      MetadataEncryptionKeyUnavailableError.self,
      test: {
        try await testedInstance.ensureCanEncrypt(resource: resource)
      }
    )
  }
}

private struct MetadataPinnedKeyMock {
  let fingerPrint: Fingerprint
  let modified: Date

  var data: JSON {
    [
      "fingerprint": .string(fingerPrint.rawValue),
      "modified": .float(modified.timeIntervalSince1970),
    ]
  }

  init(fingerPrint: Fingerprint, modified: Date) {
    self.fingerPrint = fingerPrint
    self.modified = modified
  }

  static var mock: Self {
    .init(
      fingerPrint: Fingerprint("fingerprint"),
      modified: .now
    )
  }

}

extension MetadataKeyDTO {
  fileprivate static var mock: Self {
    let metadataKeyId: MetadataKeyDTO.ID = .init()
    let privateKeyData: JSON = [
      "fingerprint": .string("fingerprint"),
      "armored_key": "",
      "object_type": .string(MetadataObjectType.privateKeyMetadata.rawValue),
    ]

    let privateKey: MetadataPrivateKey = .mock(
      id: .init(),
      metadataKeyId: metadataKeyId,
      userId: .init(),
      encryptedData: privateKeyData
    )
    return .mock(
      id: metadataKeyId,
      fingerPrint: "fingerprint",
      armoredKey: .mock_ada,
      privateKeys: [privateKey]
    )
  }

  fileprivate static func mock(
    id: MetadataKeyDTO.ID = .init(),
    fingerPrint: Fingerprint = "",
    armoredKey: ArmoredPGPPublicKey = .mock_ada,
    expired: Date? = nil,
    deleted: Date? = nil,
    modified: Date? = nil,
    modifiedBy: User.ID? = nil,
    privateKeys: [MetadataKeyDTO.MetadataPrivateKey]? = nil
  ) -> Self {
    .init(
      id: id,
      fingerprint: fingerPrint,
      created: .now,
      modified: modified ?? .now,
      modifiedBy: modifiedBy,
      deleted: deleted,
      expired: expired,
      armoredKey: armoredKey,
      privateKeys: privateKeys ?? [
        .init(
          id: .init(),
          metadataKeyId: id,
          userId: .init(),
          encryptedData:
            MetadataPrivateKey.encryptedData(
              fingerprint: fingerPrint,
              armoredKey: ""
            )
            .stringValue!
        )
      ]
    )
  }
}

extension MetadataDecryptedPrivateKey {
  fileprivate static func mock(
    fingerPrint: String = "fingerprint",
    armoredKey: ArmoredPGPPrivateKey = "",
    objectType: MetadataObjectType = .privateKeyMetadata
  ) -> Self {
    .init(
      fingerprint: fingerPrint,
      armoredKey: armoredKey,
      objectType: objectType
    )
  }
}

extension MetadataKeyDTO.MetadataPrivateKey {
  fileprivate static func mock(
    id: MetadataKeyDTO.MetadataPrivateKey.ID = .init(),
    metadataKeyId: MetadataKeyDTO.ID = .init(),
    userId: User.ID = .init(),
    encryptedData: JSON = .null
  ) -> Self {
    .init(id: id, metadataKeyId: metadataKeyId, userId: userId, encryptedData: encryptedData.stringValue!)
  }

  fileprivate static func encryptedData(
    fingerprint: Fingerprint,
    armoredKey: String
  ) -> JSON {
    [
      "fingerprint": .string(fingerprint.rawValue),
      "armored_key": .string(armoredKey),
      "object_type": .string(MetadataObjectType.privateKeyMetadata.rawValue),
    ]
  }
}

private struct MockError: Error {}

extension Array where Element == MetadataKeyDTO {

  /// Many keys, so picking by dictionary order rarely lands on the newest one.
  fileprivate static var olderActiveKeys: Self {
    (1 ... 15)
      .map { (offset: Int) -> MetadataKeyDTO in
        .mock(id: .init(), fingerPrint: "fingerprint", modified: Date.now.addingTimeInterval(-3600 * Double(offset)))
      }
  }
}

extension MetadataKeysServiceTests {

  fileprivate typealias KeyValidationResult = MetadataKeysService
    .KeyValidationResult

  fileprivate func assertValid(
    _ expression: @autoclosure () async throws -> KeyValidationResult,
    _ message: @autoclosure () -> String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) async {
    do {
      let result: KeyValidationResult = try await expression()
      XCTAssertTrue(result == .valid, message(), file: file, line: line)
    }
    catch {
      XCTFail(
        "Unexpected error: \(error)",
        file: file,
        line: line
      )
    }
  }

  fileprivate func assertInvalid(
    _ expression: @autoclosure () async throws -> KeyValidationResult,
    expectedFailure: KeyValidationResult.FailureReason,
    _ message: @autoclosure () -> String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) async {
    do {
      let result: KeyValidationResult = try await expression()
      XCTAssertTrue(
        result == .invalid(expectedFailure),
        message(),
        file: file,
        line: line
      )
    }
    catch {
      XCTFail(
        "Unexpected error: \(error)",
        file: file,
        line: line
      )
    }
  }
}

// MARK: - Acknowledging a deleted key

/// Whole seconds, so the date survives the pin's JSON round trip and compares equal.
private let deletedKeyModified: Date = .init(timeIntervalSince1970: 1_700_000_000)

// swift-format-ignore: AlwaysUseLowerCamelCase
extension MetadataKeysServiceTests {

  func testPinnedKeyValidation_afterAcknowledgingDeletedKey_newKeyRequiresApproval() async throws {
    let serverKeys: CriticalState<Array<MetadataKeyDTO>> = .init(.init())
    let pinnedKey: CriticalState<JSON?> = .init(
      MetadataPinnedKeyMock(fingerPrint: "OLD_FINGERPRINT", modified: .now.addingTimeInterval(-3600)).data
    )
    let privateKeyUpdates: CriticalState<Int> = .init(0)
    self.prepareStatefulPinnedKey(serverKeys: serverKeys, pinnedKey: pinnedKey, privateKeyUpdates: privateKeyUpdates)

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .deleted,
      "The pinned key is gone from the server."
    )
    try await testedInstance.acknowledgeDeletedKey()

    serverKeys.set([.mock(fingerPrint: "fingerprint", modified: .now, modifiedBy: .mock_admin)])
    try await testedInstance.initialize()

    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .changed("mock 1", "fingerprint"),
      "A new key after an acknowledged deletion has to be approved, not pinned silently."
    )
    XCTAssertEqual(privateKeyUpdates.get(), 0, "The new key must not be signed without approval.")
  }

  func testPinnedKeyValidation_afterAcknowledgingDeletedKey_withoutNewKey_shouldPass() async throws {
    let serverKeys: CriticalState<Array<MetadataKeyDTO>> = .init(.init())
    let pinnedKey: CriticalState<JSON?> = .init(
      MetadataPinnedKeyMock(fingerPrint: "OLD_FINGERPRINT", modified: .now.addingTimeInterval(-3600)).data
    )
    let privateKeyUpdates: CriticalState<Int> = .init(0)
    self.prepareStatefulPinnedKey(serverKeys: serverKeys, pinnedKey: pinnedKey, privateKeyUpdates: privateKeyUpdates)

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    try await testedInstance.acknowledgeDeletedKey()

    await assertValid(
      try await testedInstance.validatePinnedKey(),
      "An acknowledged deletion is not reported again."
    )
  }

  func testPinnedKeyValidation_afterAcknowledgingDeletedKey_trustingNewKeyPinsIt() async throws {
    let serverKeys: CriticalState<Array<MetadataKeyDTO>> = .init(.init())
    let pinnedKey: CriticalState<JSON?> = .init(
      MetadataPinnedKeyMock(fingerPrint: "OLD_FINGERPRINT", modified: .now.addingTimeInterval(-3600)).data
    )
    let privateKeyUpdates: CriticalState<Int> = .init(0)
    self.prepareStatefulPinnedKey(serverKeys: serverKeys, pinnedKey: pinnedKey, privateKeyUpdates: privateKeyUpdates)

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    try await testedInstance.acknowledgeDeletedKey()
    serverKeys.set([.mock(fingerPrint: "fingerprint", modified: .now, modifiedBy: .mock_admin)])
    try await testedInstance.initialize()
    try await testedInstance.trustKey("fingerprint")

    await assertValid(
      try await testedInstance.validatePinnedKey(),
      "The approved key is pinned."
    )
    XCTAssertEqual(privateKeyUpdates.get(), 1, "The approved key is signed.")

    serverKeys.set(.init())
    try await testedInstance.initialize()
    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .deleted,
      "Deleting the approved key is reported again."
    )
  }

  func testPinnedKeyValidation_afterAcknowledgingDeletedKey_newKeySignedByCurrentUser_shouldPass() async throws {
    let serverKeys: CriticalState<Array<MetadataKeyDTO>> = .init(.init())
    let pinnedKey: CriticalState<JSON?> = .init(
      MetadataPinnedKeyMock(fingerPrint: "OLD_FINGERPRINT", modified: .now.addingTimeInterval(-3600)).data
    )
    let privateKeyUpdates: CriticalState<Int> = .init(0)
    self.prepareStatefulPinnedKey(serverKeys: serverKeys, pinnedKey: pinnedKey, privateKeyUpdates: privateKeyUpdates)
    patch(
      \SessionCryptography.decryptAndVerifyMessage,
      with: { (input, _) async throws -> PGP.VerifiedMessage in
        .init(
          content: input.rawValue,
          signature: .init(
            signature: "signature",
            createdAt: .now,
            fingerprint: "CURRENT_USER_FINGERPRINT",
            primaryFingerprint: "CURRENT_USER_FINGERPRINT",
            keyID: "signature key id"
          )
        )
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    try await testedInstance.acknowledgeDeletedKey()
    serverKeys.set([.mock(fingerPrint: "fingerprint", modified: .now, modifiedBy: .mock_admin)])
    try await testedInstance.initialize()

    await assertValid(
      try await testedInstance.validatePinnedKey(),
      "A newer key already signed by the current user is accepted."
    )
    XCTAssertEqual(privateKeyUpdates.get(), 0, "A key signed by the current user is not signed again.")

    serverKeys.set(.init())
    try await testedInstance.initialize()
    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .deleted,
      "Deleting the accepted key is reported again."
    )
  }

  func testPinnedKeyValidation_afterAcknowledgingDeletedKey_restoredKeyRequiresApproval() async throws {
    let serverKeys: CriticalState<Array<MetadataKeyDTO>> = .init(.init())
    let pinnedKey: CriticalState<JSON?> = .init(
      MetadataPinnedKeyMock(fingerPrint: "fingerprint", modified: deletedKeyModified).data
    )
    let privateKeyUpdates: CriticalState<Int> = .init(0)
    self.prepareStatefulPinnedKey(serverKeys: serverKeys, pinnedKey: pinnedKey, privateKeyUpdates: privateKeyUpdates)

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    try await testedInstance.acknowledgeDeletedKey()

    serverKeys.set([.mock(fingerPrint: "fingerprint", modified: deletedKeyModified, modifiedBy: .mock_admin)])
    try await testedInstance.initialize()

    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .changed("mock 1", "fingerprint"),
      "A deleted key restored unchanged has to be approved again, not matched with the pin."
    )
    XCTAssertEqual(privateKeyUpdates.get(), 0, "The restored key must not be signed without approval.")
  }

  func testPinnedKeyValidation_afterAcknowledgingDeletedKey_restoredNewerKeySignedByCurrentUserRequiresApproval()
    async throws
  {
    let serverKeys: CriticalState<Array<MetadataKeyDTO>> = .init(.init())
    let pinnedKey: CriticalState<JSON?> = .init(
      MetadataPinnedKeyMock(fingerPrint: "fingerprint", modified: deletedKeyModified).data
    )
    let privateKeyUpdates: CriticalState<Int> = .init(0)
    self.prepareStatefulPinnedKey(serverKeys: serverKeys, pinnedKey: pinnedKey, privateKeyUpdates: privateKeyUpdates)
    // the deleted key was approved before, so its private key carries the current user's signature
    patch(
      \SessionCryptography.decryptAndVerifyMessage,
      with: { (input, _) async throws -> PGP.VerifiedMessage in
        .init(
          content: input.rawValue,
          signature: .init(
            signature: "signature",
            createdAt: .now,
            fingerprint: "CURRENT_USER_FINGERPRINT",
            primaryFingerprint: "CURRENT_USER_FINGERPRINT",
            keyID: "signature key id"
          )
        )
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    try await testedInstance.acknowledgeDeletedKey()

    serverKeys.set(
      [
        .mock(
          fingerPrint: "fingerprint",
          modified: deletedKeyModified.addingTimeInterval(60),
          modifiedBy: .mock_admin
        )
      ]
    )
    try await testedInstance.initialize()

    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .changed("mock 1", "fingerprint"),
      "A deleted key restored with a newer date has to be approved again, even with the user's own signature."
    )
  }

  func testPinnedKeyValidation_afterApprovingRestoredKey_shouldPass() async throws {
    let serverKeys: CriticalState<Array<MetadataKeyDTO>> = .init(.init())
    let pinnedKey: CriticalState<JSON?> = .init(
      MetadataPinnedKeyMock(fingerPrint: "fingerprint", modified: deletedKeyModified).data
    )
    let privateKeyUpdates: CriticalState<Int> = .init(0)
    self.prepareStatefulPinnedKey(serverKeys: serverKeys, pinnedKey: pinnedKey, privateKeyUpdates: privateKeyUpdates)

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    try await testedInstance.acknowledgeDeletedKey()
    serverKeys.set([.mock(fingerPrint: "fingerprint", modified: deletedKeyModified, modifiedBy: .mock_admin)])
    try await testedInstance.initialize()
    try await testedInstance.trustKey("fingerprint")

    await assertValid(
      try await testedInstance.validatePinnedKey(),
      "The approved restored key is pinned again, the dialog is not shown a second time."
    )
  }

  func testAcknowledgingDeletedKey_withoutPinnedKey_storesNothing() async throws {
    let serverKeys: CriticalState<Array<MetadataKeyDTO>> = .init(.init())
    let pinnedKey: CriticalState<JSON?> = .init(.none)
    let privateKeyUpdates: CriticalState<Int> = .init(0)
    self.prepareStatefulPinnedKey(serverKeys: serverKeys, pinnedKey: pinnedKey, privateKeyUpdates: privateKeyUpdates)

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.acknowledgeDeletedKey()

    XCTAssertNil(pinnedKey.get(), "Without a pin there is nothing to acknowledge.")
  }

  /// Keeps server keys and the pin in state; counts private key updates (signing) instead of failing on them.
  private func prepareStatefulPinnedKey(
    serverKeys: CriticalState<Array<MetadataKeyDTO>>,
    pinnedKey: CriticalState<JSON?>,
    privateKeyUpdates: CriticalState<Int>
  ) {
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: { _ async throws -> Array<MetadataKeyDTO> in
        serverKeys.get()
      }
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: { _ throws -> JSON? in
        pinnedKey.get()
      }
    )
    patch(
      \MetadataKeyDataStore.storePinnedMetadataKey,
      with: { (json: JSON, _) throws -> Void in
        pinnedKey.set(json)
      }
    )
    patch(
      \UserDetailsFetchDatabaseOperation.execute,
      with: always(.mock_1)
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success("CURRENT_USER_FINGERPRINT")
          : .success("fingerprint")
      }
    )
    patch(
      \SessionCryptography.encryptAndSignMessage,
      with: always(.init(rawValue: "signed message"))
    )
    patch(
      \MetadataUpdatePrivateKeyNetworkOperation.execute,
      with: { _ async throws -> MetadataUpdatePrivateKeyNetworkOperationDescription.Output in
        privateKeyUpdates.access { (count: inout Int) in count += 1 }
        return .init(userId: .mock_1, data: "", createdBy: nil, modifiedBy: nil)
      }
    )
  }
}

// MARK: - Trusting the approved key
// swift-format-ignore: AlwaysUseLowerCamelCase
extension MetadataKeysServiceTests {

  func testTrustingKey_whenActiveKeyChangedAfterApproval_shouldNotSignNorPin() async throws {
    let currentKeyFingerprint: CriticalState<Fingerprint> = .init("SHOWN_FINGERPRINT")
    let pinnedKey: CriticalState<JSON?> = .init(
      MetadataPinnedKeyMock(fingerPrint: "OLD_FINGERPRINT", modified: .now.addingTimeInterval(-3600)).data
    )
    let privateKeyUpdates: CriticalState<Int> = .init(0)
    patch(
      \MetadataKeysFetchNetworkOperation.execute,
      with: { _ async throws -> Array<MetadataKeyDTO> in
        [.mock(fingerPrint: currentKeyFingerprint.get(), modified: .now, modifiedBy: .mock_admin)]
      }
    )
    patch(
      \PGP.extractFingerprint,
      with: { (key: ArmoredPGPPublicKey) -> Result<Fingerprint, Error> in
        key == "public key"
          ? .success("CURRENT_USER_FINGERPRINT")
          : .success(currentKeyFingerprint.get())
      }
    )
    patch(
      \MetadataKeyDataStore.loadPinnedMetadataKey,
      with: { _ throws -> JSON? in
        pinnedKey.get()
      }
    )
    patch(
      \MetadataKeyDataStore.storePinnedMetadataKey,
      with: { (json: JSON, _) throws -> Void in
        pinnedKey.set(json)
      }
    )
    patch(
      \UserDetailsFetchDatabaseOperation.execute,
      with: always(.mock_1)
    )
    patch(
      \UsersPublicKeysFetchDatabaseOperation.execute,
      with: always([.init(userID: .mock_ada, publicKey: "public key")])
    )
    patch(
      \SessionCryptography.encryptAndSignMessage,
      with: always(.init(rawValue: "signed message"))
    )
    patch(
      \MetadataUpdatePrivateKeyNetworkOperation.execute,
      with: { _ async throws -> MetadataUpdatePrivateKeyNetworkOperationDescription.Output in
        privateKeyUpdates.access { (count: inout Int) in count += 1 }
        return .init(userId: .mock_1, data: "", createdBy: nil, modifiedBy: nil)
      }
    )

    let testedInstance: MetadataKeysService = try self.testedInstance()
    try await testedInstance.initialize()
    await assertInvalid(
      try await testedInstance.validatePinnedKey(),
      expectedFailure: .changed("mock 1", "SHOWN_FINGERPRINT"),
      "The shown key needs approval."
    )

    // The key is replaced while the dialog is open.
    currentKeyFingerprint.set("REPLACED_FINGERPRINT")
    try await testedInstance.initialize()

    do {
      try await testedInstance.trustKey("SHOWN_FINGERPRINT")
      XCTFail("Approving the shown key must not trust a different one.")
    }
    catch is MetadataKeyApprovalOutdated {
      // expected
    }
    XCTAssertEqual(privateKeyUpdates.get(), 0, "A key that was not shown must not be signed.")
    XCTAssertEqual(
      pinnedKey.get().flatMap { (json: JSON) -> String? in json[keyPath: \.fingerprint].stringValue },
      "OLD_FINGERPRINT",
      "A key that was not shown must not be pinned."
    )
  }
}
