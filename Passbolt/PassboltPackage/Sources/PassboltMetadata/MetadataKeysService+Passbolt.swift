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
import Crypto
import DatabaseOperations
import FeatureScopes
import Metadata
import NetworkOperations
import Resources
import Session
import Users

import struct Foundation.Data
import struct Foundation.Date
import class Foundation.JSONDecoder
import class Foundation.JSONEncoder

extension MetadataKeysService {

  private typealias KeysCache = Dictionary<CachedKeys.ID, CachedKeys>
  private typealias Signature = PGP.Signature

  @MainActor static func load(
    features: Features
  ) throws -> Self {
    let context: SessionScope.Context = try features.context(of: SessionScope.self)
    let configuration: SessionConfiguration = try features.sessionConfiguration()
    let sessionCryptography: SessionCryptography = try features.instance()
    let fetchOperation: MetadataKeysFetchNetworkOperation = try features.instance()
    let userPGP: UsersPGPMessages = try features.instance()
    let jsonDecoder: JSONDecoder = .default
    let jsonEncoder: JSONEncoder = .default
    jsonEncoder.dateEncodingStrategy = .iso8601
    jsonDecoder.dateDecodingStrategy = .iso8601
    let pgp: PGP = features.instance()
    let refreshTask: CriticalState<Task<Void, Error>?> = .init(.none)

    let sessionKeysFetchNetworkOperation: MetadataSessionKeysFetchNetworkOperation = try features.instance()
    let sessionKeysUpdateNetworkOperation: MetadataSessionKeysUpdateNetworkOperation = try features.instance()
    let updateMetadataPrivatekeyOperation: MetadataUpdatePrivateKeyNetworkOperation = try features.instance()

    let fetchUserPublicKey: UsersPublicKeysFetchDatabaseOperation = try features.instance()
    let fetchUser: UserDetailsFetchDatabaseOperation = try features.instance()

    let metadataKeyDataStore: MetadataKeyDataStore = try features.instance()
    let metadataSettings: MetadataSettingsService = try features.instance()

    let cachedKeys: CriticalState<KeysCache> = .init([:])
    let cachedSessionKeys: CriticalState<SessionKeysCache> = .init(.empty)
    let configuredDecryptors: CriticalState<Dictionary<EncryptionType, ConfiguredDecryptor>> = .init(.init())

    /// Newest active key - the one validated and picked for new shared encryption.
    @Sendable nonisolated func activeMetadataKey() -> CachedKeys? {
      cachedKeys.get().values
        .filter { $0.expired == .none && $0.deleted == .none }
        .min(by: { (lhs: CachedKeys, rhs: CachedKeys) -> Bool in
          lhs.modifiedAt != rhs.modifiedAt
            ? lhs.modifiedAt > rhs.modifiedAt
            : lhs.id.rawValue.rawValue.uuidString < rhs.id.rawValue.rawValue.uuidString
        })
    }

    @Sendable func verifiedMetadataKey(
      encryptedMessage: String,
      signerUserID: User.ID,
      privateKeyId: MetadataKeyDTO.MetadataPrivateKey.ID
    ) async throws -> VerifiedMetadataPrivateKey? {
      // Verify against the copy owner's key: each user signs their own copy when trusting the key.
      // The signer is the owner, not the metadata key's `modifiedBy` (often a different user).
      guard
        let signerPublicKeyDSV: UserPublicKeyDSV = try await fetchUserPublicKey.execute([signerUserID]).first
      else {
        Diagnostics.logger.warning("No public key stored for the signer of a metadata private key copy.")
        return .none
      }

      let publicKey: ArmoredPGPPublicKey = signerPublicKeyDSV.publicKey

      let result: PGP.VerifiedMessage = try await sessionCryptography.decryptAndVerifyMessage(
        .init(rawValue: encryptedMessage),
        publicKey
      )

      let data: Data = .init(result.content.utf8)
      let privateKeyData: MetadataDecryptedPrivateKey =
        try jsonDecoder.decode(
          MetadataDecryptedPrivateKey.self,
          from: data
        )

      return .init(signature: result.signature, data: privateKeyData, raw: result.content, privateKeyId: privateKeyId)
    }

    @Sendable func decodeAndVerify(
      encryptedMessage: String,
      signerUserID: User.ID,
      privateKeyId: MetadataKeyDTO.MetadataPrivateKey.ID
    ) async throws -> VerifiedMetadataPrivateKey {
      let armoredMessage: ArmoredPGPMessage = .init(rawValue: encryptedMessage)
      do {
        if let verifiedKey: VerifiedMetadataPrivateKey = try await verifiedMetadataKey(
          encryptedMessage: encryptedMessage,
          signerUserID: signerUserID,
          privateKeyId: privateKeyId
        ) {
          return verifiedKey
        }
      }
      catch let error as PGPIssue {
        // Unsigned copies are legitimate, so the fallback stays - but the failure has to be visible.
        error
          .recording(signerUserID, for: "signerUserID")
          .recording(privateKeyId, for: "privateKeyId")
          .logged()
      }

      let decryptedMessage: String = try await sessionCryptography.decryptMessage(armoredMessage, .none)
      let data: Data = .init(decryptedMessage.utf8)
      let privateKeyData: MetadataDecryptedPrivateKey =
        try jsonDecoder.decode(
          MetadataDecryptedPrivateKey.self,
          from: data
        )

      return .init(signature: .none, data: privateKeyData, raw: decryptedMessage, privateKeyId: privateKeyId)
    }

    @Sendable func decode(encryptedMessage: String) async throws -> MetadataDecryptedPrivateKey {
      let armoredMessage: ArmoredPGPMessage = .init(rawValue: encryptedMessage)
      let decryptedMessage: String = try await sessionCryptography.decryptMessage(armoredMessage, .none)
      let data: Data = .init(decryptedMessage.utf8)
      return try jsonDecoder.decode(MetadataDecryptedPrivateKey.self, from: data)
    }

    @Sendable func createCachedKey(
      publicKey: MetadataKeyDTO,
      privateKeys: Array<VerifiedMetadataPrivateKey>
    ) async throws -> CachedKeys {
      try publicKey.validate(withPrivateKeys: privateKeys.map(\.data))
      // The identity of the key has to come from the key material, not from the field next to it.
      let computedFingerprint: Fingerprint = try pgp.extractFingerprint(publicKey.armoredKey).get()
      try verifyPrivateKeysPairing(privateKeys, with: computedFingerprint)
      let keysPair: CachedKeys = .init(
        metadataKey: publicKey,
        privateKeys: privateKeys,
        fingerprint: computedFingerprint
      )
      return keysPair
    }

    /// Verifies that every metadata private key copy belongs to the metadata public key pair.
    @Sendable func verifyPrivateKeysPairing(
      _ privateKeys: Array<VerifiedMetadataPrivateKey>,
      with publicKeyFingerprint: Fingerprint
    ) throws {
      for privateKey in privateKeys {
        // Empty passphrase - the same assumption `configuredDecryptor` makes.
        let derivedPublicKey: ArmoredPGPPublicKey =
          try pgp.extractPublicKey(privateKey.data.armoredKey, .empty).get()
        let derivedFingerprint: Fingerprint = try pgp.extractFingerprint(derivedPublicKey).get()

        guard derivedFingerprint.rawValue.uppercased() == publicKeyFingerprint.rawValue.uppercased()
        else {
          throw
            PGPFingerprintMismatch
            .error("Metadata private key does not belong to the metadata public key")
            .recording(publicKeyFingerprint, for: "publicKeyFingerprint")
            .recording(derivedFingerprint, for: "privateKeyFingerprint")
        }
      }
    }

    @Sendable nonisolated func initialize() async throws {
      let task: Task<Void, Error> = refreshTask.access { (task: inout Task<Void, Error>?) -> Task<Void, Error> in
        if let runningTask: Task<Void, Error> = task {
          return runningTask
        }
        else {
          let runningTask: Task<Void, Error> = .init {
            defer {
              refreshTask.access { task in
                task = .none
              }
            }
            let newCachedKeys: KeysCache = try await fetchKeys()
            cachedKeys.access { cachedKeys in
              cachedKeys = newCachedKeys
            }

            try await refreshSessionKeys()
          }
          task = runningTask
          return runningTask
        }
      }

      return try await task.value
    }

    @Sendable func fetchKeys() async throws -> KeysCache {
      let newKeys: Array<MetadataKeyDTO> = try await fetchOperation()

      var cachedKeys: KeysCache = .init()
      for key in newKeys {
        let privateKeys: Array<VerifiedMetadataPrivateKey> = try await key.privateKeys
          .asyncMap {
            try await decodeAndVerify(
              encryptedMessage: $0.encryptedData,
              signerUserID: $0.userId,
              privateKeyId: $0.id
            )
          }
        do {
          let cached: CachedKeys = try await createCachedKey(publicKey: key, privateKeys: privateKeys)
          cachedKeys[key.id] = cached
        }
        catch {
          // log error, but don't break the process
          error.logged()
        }
      }

      return cachedKeys
    }

    @Sendable func encrypt(message: String, with encryptionType: EncryptionType) async throws -> ArmoredPGPMessage? {
      if case .sharedKey(let keyId) = encryptionType {
        guard let keys: CachedKeys = cachedKeys.get()[keyId] else { return nil }
        let result: String = try pgp.encrypt(message, keys.publicKey).get()
        return .init(rawValue: result)
      }
      else {
        let userId: User.ID = context.account.userID
        return try await userPGP.encryptMessageForUsers([userId], message).first?.message
      }
    }

    @Sendable func encryptForSharing(message: String) async throws -> (ArmoredPGPMessage, MetadataKeyDTO.ID)? {
      guard
        let sharedKey: CachedKeys = activeMetadataKey(),
        let result: ArmoredPGPMessage = try await encrypt(message: message, with: .sharedKey(sharedKey.id))
      else {
        return nil
      }

      return (result, sharedKey.id)
    }

    @Sendable func decryptSessionKeysBundle(encryptedMessage: ArmoredPGPMessage) async throws -> Array<SessionKeyData> {
      let decryptedMessage: String = try await sessionCryptography.decryptMessage(encryptedMessage, nil)
      return try jsonDecoder.decode(CachedSessionKeysMessage.self, from: Data(decryptedMessage.utf8))
        .validated()
        .sessionKeys
    }

    @Sendable func fetchSessionKeys() async throws -> SessionKeysCache {
      let sessionKeysResponse: Array<EncryptedSessionKeyBundle> = try await sessionKeysFetchNetworkOperation()
        .filter({ $0.userId == context.account.userID })
        .sorted(by: { $0.modifiedAt > $1.modifiedAt })

      var keys: Dictionary<ForeignReference, SessionKeyData> = .init()

      for sessionKeyBundle in sessionKeysResponse {
        do {
          let bundleKeysData: Array<SessionKeyData> = try await decryptSessionKeysBundle(
            encryptedMessage: sessionKeyBundle.data
          )

          for bundleKey in bundleKeysData where keys[bundleKey.key] == nil {
            keys[bundleKey.key] = bundleKey
          }
        }
        catch {
          error.logged()
        }
      }

      let newestBundle: EncryptedSessionKeyBundle? = keys.isEmpty ? nil : sessionKeysResponse.first
      let sessionKeysCache: SessionKeysCache = .init(
        id: newestBundle?.id,
        modifiedAt: newestBundle?.modifiedAt,
        keysByForeignReference: keys,
        localKeysByForeignReference: .init()
      )

      return sessionKeysCache
    }

    @Sendable func refreshSessionKeys() async throws {
      let newSessionKeysCache: SessionKeysCache = try await fetchSessionKeys()
      cachedSessionKeys.access { cachedSessionKeys in
        cachedSessionKeys.merge(with: newSessionKeysCache)
      }
    }

    @Sendable func prepareSessionKeysPayload() async throws -> EncryptedSessionKeysCache? {
      let currentCache: SessionKeysCache = cachedSessionKeys.get()
      let payload: CachedSessionKeysMessage = .init(sessionKeys: currentCache.allSessionKeys)
      let json: Data = try jsonEncoder.encode(payload)

      guard
        let jsonString: String = .init(data: json, encoding: .utf8),
        let encryptedMessage: ArmoredPGPMessage = try await encrypt(message: jsonString, with: .userKey)
      else { return nil }

      return .init(id: currentCache.id, modifiedAt: currentCache.modifiedAt, data: encryptedMessage)
    }

    @Sendable func trySendingSessionKeys() async throws {
      guard cachedSessionKeys.get().hasNewKeys
      else {
        Diagnostics.logger.info("No new session keys, skipping cache update.")
        return
      }
      Diagnostics.logger.info("Preparing session keys for submission...")
      guard let payload: EncryptedSessionKeysCache = try await prepareSessionKeysPayload() else { return }
      Diagnostics.logger.info("Submitting session keys...")
      let response: EncryptedSessionKeysCache = try await sessionKeysUpdateNetworkOperation(payload)
      Diagnostics.logger.info("... session keys submitted.")
      let keys: Array<SessionKeyData> = try await decryptSessionKeysBundle(encryptedMessage: response.data)
      let keysByForeignReference: Dictionary<ForeignReference, SessionKeyData> = keys.reduce(into: .init()) {
        $0[$1.key] = $1
      }
      cachedSessionKeys.access { cachedSessionKeys in
        cachedSessionKeys = .init(
          id: cachedSessionKeys.id,
          modifiedAt: response.modifiedAt,
          keysByForeignReference: keysByForeignReference,
          localKeysByForeignReference: .init()
        )
      }
    }

    @Sendable func sendSessionKeys() async throws {
      do {
        try await trySendingSessionKeys()
      }
      catch is HTTPConflict {
        // possibly cache is updated by two different actors, attempt to refresh and re-submit - only once.
        Diagnostics.logger.info("Conflicting session keys cache - attempting to refresh and re-submit.")
        try await refreshSessionKeys()
        try await trySendingSessionKeys()
      }
    }

    @Sendable func validatePinnedKey() async throws -> KeyValidationResult {
      let accountId: Account.LocalID = context.account.localID
      let pinnedKeyData: JSON? = try metadataKeyDataStore.loadPinnedMetadataKey(accountId)
      let pinnedKey: MetadataPinnedKey? = pinnedKeyData.flatMap(MetadataPinnedKey.init)
      // is server side metadata key available?
      guard let metadataKey: CachedKeys = activeMetadataKey() else {
        Diagnostics.logger.debug("No metadata key available.")

        guard let pinnedKey: MetadataPinnedKey, pinnedKey.deletionAcknowledged == false
        else { return .valid }
        Diagnostics.logger.debug("Pinned key is available in local storage.")

        return .invalid(.deleted)
      }

      let invalidResultBuilder: () async throws -> KeyValidationResult = {
        guard let userId: User.ID = metadataKey.modifiedBy else {
          return .invalid(.unknown)
        }

        let userData: UserDetailsDSV = try await fetchUser.execute(userId)
        let userDisplayName: String = [userData.firstName, userData.lastName].joined(separator: " ")

        return .invalid(.changed(.init(rawValue: userDisplayName), metadataKey.fingerprint))
      }

      // Before the pinning branches: without a pin there is nothing else to compare against.
      guard metadataKey.fingerprintMatchesDeclaration
      else {
        Diagnostics.logger.warning(
          "Metadata key fingerprint does not match the fingerprint declared by the server."
        )
        return try await invalidResultBuilder()
      }

      guard let pinnedKey else {
        Diagnostics.logger.debug("No pinned key in local storage.")
        try await trustKey(expected: metadataKey.fingerprint)

        return .valid
      }

      // Checked before the match and the signed-and-newer branches - both would accept it silently.
      if pinnedKey.deletionAcknowledged, metadataKey.fingerprint == pinnedKey.fingerprint {
        Diagnostics.logger.warning("Metadata key restored after its deletion was acknowledged - approval required.")
        return try await invalidResultBuilder()
      }

      if metadataKey.fingerprint == pinnedKey.fingerprint,
        metadataKey.modifiedAt.timeIntervalSince1970 == pinnedKey.modified.timeIntervalSince1970
      {
        Diagnostics.logger.debug("Server and pinned key match.")
        return .valid
      }

      Diagnostics.logger.debug("Server and pinned key mismatch - fingerprint and/or modification date.")

      if await hasSignedPrivateKey(in: metadataKey.privateKeys) {
        if metadataKey.modifiedAt > pinnedKey.modified {
          Diagnostics.logger.debug(
            "Server metadata key has valid signature from current user and is newer, saving."
          )
          let pinnedKey: MetadataPinnedKey = .init(
            fingerprint: metadataKey.fingerprint,
            modified: metadataKey.modifiedAt
          )
          try metadataKeyDataStore.storePinnedMetadataKey(pinnedKey.json, accountId)
          return .valid
        }

        Diagnostics.logger.debug(
          "Server metadata key has valid signature from current user but is older than stored."
        )
        return try await invalidResultBuilder()
      }

      // No valid signature from current user found - key was not trusted by this user
      Diagnostics.logger.warning("No valid signature from current user found.")
      return try await invalidResultBuilder()
    }

    /// Public key of the current user, verified against the locally stored account fingerprint.
    @Sendable func currentUserPublicKey() async throws -> ArmoredPGPPublicKey {
      guard
        let userPublicKeyDSV: UserPublicKeyDSV =
          try await fetchUserPublicKey.execute([context.account.userID]).first
      else {
        throw UserPublicKeyMissing.error()
      }

      guard
        try pgp.verifyPublicKeyFingerprint(
          userPublicKeyDSV.publicKey,
          context.account.fingerprint
        )
        .get()
      else {
        Diagnostics.logger.warning(
          "Public key stored for the current user does not match the account fingerprint."
        )
        throw
          InvalidUserPublicKey
          .error()
          .recording(context.account.fingerprint, for: "accountFingerprint")
      }

      return userPublicKeyDSV.publicKey
    }

    @Sendable func hasSignedPrivateKey(
      in privateKeys: Array<VerifiedMetadataPrivateKey>
    ) async -> Bool {
      do {
        let userPublicKey: ArmoredPGPPublicKey = try await currentUserPublicKey()
        let currentUserFingerprint: String =
          try pgp.extractFingerprint(userPublicKey)
          .get()
          .rawValue
          .uppercased()

        for privateKey in privateKeys {
          guard let signature: PGP.Signature = privateKey.signature else {
            continue
          }

          // Match on the primary fingerprint, not the issuer: a subkey signature's `fingerprint` is
          // the subkey's and would never equal the user's primary fingerprint.
          if signature.primaryFingerprint.rawValue.uppercased() == currentUserFingerprint {
            Diagnostics.logger.debug("Found valid signature from current user.")
            return true
          }
          else {
            Diagnostics.logger.warning(
              "Signature fingerprint does not match current user's public key."
            )
          }
        }
      }
      catch {
        Diagnostics.logger.warning("Failed to verify signature: \(error)")
      }

      return false
    }

    @Sendable func signMetadataKey(message: String) async throws -> ArmoredPGPMessage? {
      // Throwing, not `.none` - otherwise the shared private key is re-encrypted to an unverified key.
      let userPublicKey: ArmoredPGPPublicKey = try await currentUserPublicKey()

      return try await sessionCryptography.encryptAndSignMessage(message, userPublicKey)
    }

    @Sendable func trustKey(expected: Fingerprint) async throws {
      guard let metadataKey: CachedKeys = activeMetadataKey() else { return }

      guard metadataKey.fingerprint.rawValue.uppercased() == expected.rawValue.uppercased()
      else {
        Diagnostics.logger.warning("Metadata key fingerprint does not match the expected value.")
        throw
          MetadataKeyApprovalOutdated
          .error()
          .recording(expected, for: "expectedFingerprint")
          .recording(metadataKey.fingerprint, for: "activeFingerprint")
      }

      // Repeated here - accepting the trust dialog must not pin a misdeclared key.
      guard metadataKey.fingerprintMatchesDeclaration
      else {
        Diagnostics.logger.warning(
          "Refusing to trust the metadata key - the server declared a fingerprint the key does not carry."
        )
        throw
          PGPFingerprintMismatch
          .error("Metadata key fingerprint does not match the one declared by the server")
          .recording(metadataKey.declaredFingerprint, for: "declaredFingerprint")
          .recording(metadataKey.fingerprint, for: "computedFingerprint")
      }

      let storeInLocalStorage: () throws -> Void = {
        let pinnedKey: MetadataPinnedKey = .init(
          fingerprint: metadataKey.fingerprint,
          modified: metadataKey.modifiedAt
        )
        try metadataKeyDataStore.storePinnedMetadataKey(pinnedKey.json, context.account.localID)
      }

      if await hasSignedPrivateKey(in: metadataKey.privateKeys) == false {
        Diagnostics.logger.debug("Server metadata key is not signed by current user - signing.")
        if let privateKey: VerifiedMetadataPrivateKey = metadataKey.privateKeys.first,
          let signedMessage: ArmoredPGPMessage = try await signMetadataKey(message: privateKey.raw)
        {
          do {
            _ = try await updateMetadataPrivatekeyOperation.execute(
              .init(
                privateKeyId: privateKey.privateKeyId,
                data: signedMessage.rawValue
              )
            )
          }
          catch let validationFailure as NetworkRequestValidationFailure
          where validationFailure.indicatesMetadataPrivateKeyAlreadyEdited {
            // Already signed server-side: pin locally instead of re-failing the update on each edit/retry.
            Diagnostics.logger.info("Metadata private key already edited by current user - storing locally.")
          }
          try storeInLocalStorage()
        }
      }
      else {
        Diagnostics.logger.debug("Server metadata key is signed by current user, saving.")
        try storeInLocalStorage()
      }
      // reinitialize to reload keys from server
      try await initialize()
    }

    @Sendable func acknowledgeDeletedKey() async throws {
      let accountId: Account.LocalID = context.account.localID
      guard
        var pinnedKey: MetadataPinnedKey = try metadataKeyDataStore.loadPinnedMetadataKey(accountId)
          .flatMap(MetadataPinnedKey.init)
      else { return }
      // Kept so the next key is compared against it.
      pinnedKey.deletionAcknowledged = true
      try metadataKeyDataStore.storePinnedMetadataKey(pinnedKey.json, accountId)
    }

    @Sendable nonisolated func configuredDecryptor(
      for encryptionType: EncryptionType
    ) async throws -> ConfiguredDecryptor? {
      if let decryptor = configuredDecryptors.get()[encryptionType] {
        return decryptor
      }
      var decryptor: ConfiguredDecryptor?
      switch encryptionType {
      case .sharedKey(let keyId):
        guard let keys: CachedKeys = cachedKeys.get()[keyId] else { return .none }
        if let privateKey: ArmoredPGPPrivateKey = keys.privateKeys.first?.data.armoredKey {
          decryptor = try pgp.configuredDecryptor(privateKey, .empty)
        }

      case .userKey:
        decryptor = try await sessionCryptography.sessionDecryptor()
      }
      guard let decryptor else { return .none }
      // With parallel decryption several callers can build a decryptor before any is cached.
      // In a single atomic step keep the first one, or discard this extra and return the cached
      // one — so we never leak Gopenpgp decryptors nor race a separate cache read.
      return configuredDecryptors.access { decryptors in
        if let cached: ConfiguredDecryptor = decryptors[encryptionType] {
          decryptor.deinitialize()
          return cached
        }
        else {
          decryptors[encryptionType] = decryptor
          return decryptor
        }
      }
    }

    @Sendable nonisolated func batchDecrypt(
      message: String,
      reference: ForeignReference,
      decryptionKey: EncryptionType
    ) async throws -> Data? {
      if let sessionKeyData: SessionKeyData = cachedSessionKeys.get()[reference] {
        do {
          if let result: String = try pgp.decryptWithSessionKey(message, sessionKeyData.sessionKey) {
            return result.data(using: .utf8)
          }
        }
        catch {
          // don't break the process, try to use standard decryption method
          error.logged()
        }
      }

      guard
        let decryptor: ConfiguredDecryptor = try await configuredDecryptor(for: decryptionKey),
        let data: Data = message.data(using: .utf8)
      else {
        return .none
      }
      let result = try decryptor.decrypt(data)
      if let sessionKey: SessionKey = result.sessionKey {
        cachedSessionKeys.access { keys in
          keys[reference] = .init(
            foreignModel: reference.model,
            foreignId: reference.id,
            sessionKey: sessionKey,
            modified: .now
          )
        }
      }

      return result.data
    }

    @Sendable nonisolated func cleanupDecryptionCache() async throws {
      for decryptor in configuredDecryptors.get().values {
        decryptor.deinitialize()
      }
      configuredDecryptors.access { decryptors in
        decryptors.removeAll()
      }
      pgp.forceFreeMemory()
    }

    @Sendable nonisolated func determineKeyType(_ sharedResource: Bool) -> EncryptionType? {
      let areUserKeysAllowed: Bool = metadataSettings.keysSettings().allowUsageOfPersonalKeys
      if sharedResource || areUserKeysAllowed == false {
        if let sharedKey: CachedKeys = activeMetadataKey(),
          sharedKey.privateKeys.isEmpty == false
        {
          return .sharedKey(sharedKey.id)
        }
        return nil
      }

      return .userKey
    }

    @Sendable nonisolated func hasAccessToSharedKey(_ keyId: MetadataKeyDTO.ID) async throws -> Bool {
      guard let keys: CachedKeys = cachedKeys.get()[keyId] else { return false }
      return keys.privateKeys.isEmpty == false
    }

    /// Ensures that the appropriate encryption key is available for the given resource.
    /// - Parameters:
    /// - resource: The resource to check encryption availability for
    /// - forceSharing: A flag indicating whether to force sharing considerations
    /// - Throws: `MetadataEncryptionKeyUnavailableError` if the required encryption key is not available
    ///
    /// The function determines if encryption is possible based on:
    /// - Whether any folder in the resource's path is shared
    /// - Whether the resource itself is shared (non-owner or multiple permissions)
    @Sendable nonisolated func ensureCanEncrypt(
      resource: Resource,
      forSharing forceSharing: Bool = false
    ) async throws {
      guard
        configuration.metadata.enabled,  // only if metadata plugin is enabled
        resource.type.isV4ResourceType == false  // prior v5 resources do not use metadata encryption
      else { return }
      let isFolderShared: Bool = resource.path.contains(where: { $0.shared })
      let isResourceShared: Bool =
        resource.permission != .owner || resource.permissions.count > 1  // User is owner or has at least one more

      guard
        let _: MetadataKeysService.EncryptionType = determineKeyType(
          isFolderShared || isResourceShared || forceSharing
        )
      else {
        throw MetadataEncryptionKeyUnavailableError.error(
          context: .context(
            .message(
              "Cannot edit or create resource because the required encryption key is unavailable",
              details: [
                "resourceId": resource.id?.rawValue ?? "(none)",
                "isFolderShared": String(isFolderShared),
                "isResourceShared": String(isResourceShared),
              ]
            )
          )
        )
      }
      // all checks passed - encryption key is available
    }

    return .init(
      initialize: initialize,
      decrypt: batchDecrypt,
      encrypt: encrypt,
      encryptForSharing: encryptForSharing,
      determineKeyType: determineKeyType,
      sendSessionKeys: sendSessionKeys,
      validatePinnedKey: validatePinnedKey,
      trustKey: trustKey(expected:),
      acknowledgeDeletedKey: acknowledgeDeletedKey,
      cleanupDecryptionCache: cleanupDecryptionCache,
      hasAccessToSharedKey: hasAccessToSharedKey,
      ensureCanEncrypt: ensureCanEncrypt(resource:forSharing:)
    )
  }
}

extension FeaturesRegistry {

  internal mutating func usePassboltMetadataKeysService() {
    self.use(
      .lazyLoaded(
        MetadataKeysService.self,
        load: MetadataKeysService.load(features:)
      ),
      in: SessionScope.self
    )
  }
}

private struct CachedKeys: Identifiable, Sendable {

  fileprivate var id: MetadataKeyDTO.ID
  fileprivate var publicKey: ArmoredPGPPublicKey
  fileprivate var privateKeys: Array<VerifiedMetadataPrivateKey>
  fileprivate var expired: Date?
  fileprivate var deleted: Date?
  fileprivate var modifiedAt: Date
  fileprivate var modifiedBy: User.ID?
  /// Computed from `publicKey`, never the value declared by the server.
  fileprivate var fingerprint: Fingerprint
  /// Declared by the API, kept only to detect a tampered response.
  fileprivate var declaredFingerprint: Fingerprint

  /// `false` when the server declares a fingerprint the key material does not carry.
  fileprivate var fingerprintMatchesDeclaration: Bool {
    fingerprint.rawValue.uppercased() == declaredFingerprint.rawValue.uppercased()
  }

  fileprivate init(
    metadataKey: MetadataKeyDTO,
    privateKeys: Array<VerifiedMetadataPrivateKey>,
    fingerprint: Fingerprint
  ) {
    self.id = metadataKey.id
    self.publicKey = metadataKey.armoredKey
    self.privateKeys = privateKeys
    self.expired = metadataKey.expired
    self.deleted = metadataKey.deleted
    self.modifiedAt = metadataKey.modified
    self.modifiedBy = metadataKey.modifiedBy
    self.fingerprint = fingerprint
    self.declaredFingerprint = metadataKey.fingerprint
  }
}

internal struct MetadataDecryptedPrivateKey: Decodable {

  internal var fingerprint: String
  internal var armoredKey: ArmoredPGPPrivateKey
  internal var objectType: MetadataObjectType

  private enum CodingKeys: String, CodingKey {

    case fingerprint
    case armoredKey = "armored_key"
    case objectType = "object_type"
  }
}

extension MetadataKeyDTO {

  func validate(withPrivateKeys privateKeys: Array<MetadataDecryptedPrivateKey>) throws {
    let maxLength: Int = 10_000

    guard armoredKey.count <= maxLength
    else {
      throw InvalidValue.tooLong(
        validationRule: ValidationRule.publicKeyTooLong,
        value: id,
        displayable: "Public key too long."
      )
    }
    for privateKey in privateKeys {
      guard privateKey.armoredKey.count <= maxLength
      else {
        throw InvalidValue.tooLong(
          validationRule: ValidationRule.privateKeyTooLong,
          value: id,
          displayable: "Private key too long."
        )
      }
      // Two server provided fields - anchored only because the caller ties both to the fingerprint
      // computed from the key material.
      guard privateKey.fingerprint == fingerprint
      else {
        throw InvalidValue.invalid(
          validationRule: ValidationRule.fingerprintsMismatch,
          value: [
            "publicKeyFingerprint": fingerprint as any Sendable,
            "privateKeyFingerprint": privateKey.fingerprint as any Sendable,
          ],
          displayable: "Public and private key fingerprints mismatch."
        )
      }
      guard privateKey.objectType == .privateKeyMetadata
      else {
        throw InvalidValue.invalid(
          validationRule: ValidationRule.invalidObjectType,
          value: privateKey.objectType,
          displayable: "Invalid object type."
        )
      }
    }
  }

  internal struct ValidationRule {

    internal static let publicKeyTooLong: StaticString = "publicKeyTooLong"
    internal static let privateKeyTooLong: StaticString = "privateKeyTooLong"
    internal static let fingerprintsMismatch: StaticString = "fingerprintsMismatch"
    internal static let invalidObjectType: StaticString = "invalidObjectType"
  }
}

extension MetadataKeysService {

  fileprivate struct SessionKeyData: Codable, Sendable {

    fileprivate var foreignModel: ForeignModel
    fileprivate var foreignId: PassboltID
    fileprivate var sessionKey: SessionKey
    fileprivate var modified: Date?

    fileprivate var key: ForeignReference {
      .init(model: foreignModel, id: foreignId)
    }

    private enum CodingKeys: String, CodingKey {

      case foreignModel = "foreign_model"
      case foreignId = "foreign_id"
      case sessionKey = "session_key"
      case modified = "modified"
    }

    fileprivate struct Key: Hashable {

      fileprivate let foreignModel: ForeignModel
      fileprivate let foreignId: PassboltID
    }

    fileprivate func validate() throws {
      guard foreignModel != .unknown
      else {
        throw InvalidValue.invalid(
          validationRule: ValidationRule.invalidForeignModel,
          value: foreignModel,
          displayable: "Invalid foreign model."
        )
      }
    }

    fileprivate struct ValidationRule {

      static let invalidForeignModel: StaticString = "invalidForeignModel"
    }

    fileprivate func with(modifiedAt: Date) -> Self {
      if self.modified != nil {
        return self
      }

      return .init(
        foreignModel: foreignModel,
        foreignId: foreignId,
        sessionKey: sessionKey,
        modified: modifiedAt
      )
    }
  }

  fileprivate struct CachedSessionKeysMessage: Codable, Sendable {

    private var objectType: MetadataObjectType
    fileprivate var sessionKeys: Array<SessionKeyData>

    fileprivate init(sessionKeys: Array<SessionKeyData>) {
      self.objectType = .sessionKeys
      self.sessionKeys = sessionKeys
    }

    private enum CodingKeys: String, CodingKey {

      case objectType = "object_type"
      case sessionKeys = "session_keys"
    }

    fileprivate func validated() throws -> Self {
      guard objectType == .sessionKeys
      else {
        throw InvalidValue.invalid(
          validationRule: ValidationRule.invalidObjectType,
          value: objectType,
          displayable: "Invalid object type."
        )
      }

      var validSessionKeys: Array<SessionKeyData> = .init()

      for sessionKey in sessionKeys {
        do {
          try sessionKey.validate()
          validSessionKeys.append(sessionKey)
        }
        catch {
          // consume error, but don't break process
          error.logged()
        }
      }

      return .init(sessionKeys: validSessionKeys)
    }

    fileprivate struct ValidationRule {

      static let invalidObjectType: StaticString = "invalidObjectType"
    }
  }

  private struct SessionKeysCache {

    fileprivate let id: PassboltID?
    fileprivate var modifiedAt: Date?
    fileprivate var keysByForeignReference: Dictionary<ForeignReference, SessionKeyData>
    fileprivate var localKeysByForeignReference: Dictionary<ForeignReference, SessionKeyData>
    fileprivate var hasNewKeys: Bool = false

    static fileprivate let empty: Self = .init(
      id: nil,
      keysByForeignReference: .init(),
      localKeysByForeignReference: .init()
    )

    fileprivate var allSessionKeys: Array<SessionKeyData> {
      keysByForeignReference.merging(localKeysByForeignReference) { remote, local in
        if let remoteModifiedAt = remote.modified,
          let localModifiedAt = local.modified
        {
          return remoteModifiedAt > localModifiedAt ? remote : local
        }

        return local
      }
      .values.map { $0 }
    }

    subscript(key: ForeignReference) -> SessionKeyData? {
      get {
        localKeysByForeignReference[key] ?? keysByForeignReference[key]
      }
      set(newValue) {
        keysByForeignReference[key] = newValue
        hasNewKeys = true
      }
    }

    mutating func merge(with newCache: Self) {
      let hasNewLocalKeys: Bool = self.hasNewKeys
      self = .init(
        id: newCache.id,
        modifiedAt: newCache.modifiedAt,
        keysByForeignReference: newCache.keysByForeignReference,
        localKeysByForeignReference: localKeysByForeignReference
      )
      self.hasNewKeys = hasNewLocalKeys
    }
  }
}

private struct VerifiedMetadataPrivateKey: Sendable {

  fileprivate let signature: PGP.Signature?
  fileprivate let data: MetadataDecryptedPrivateKey
  fileprivate let raw: String
  fileprivate let privateKeyId: MetadataKeyDTO.MetadataPrivateKey.ID

  fileprivate init(
    signature: PGP.Signature?,
    data: MetadataDecryptedPrivateKey,
    raw: String,
    privateKeyId: MetadataKeyDTO.MetadataPrivateKey.ID
  ) {
    self.signature = signature
    self.data = data
    self.raw = raw
    self.privateKeyId = privateKeyId
  }
}

private struct MetadataPinnedKey {

  let fingerprint: Fingerprint
  let modified: Date
  var deletionAcknowledged: Bool

  init?(data: JSON) {
    guard
      let fingerprintValue: String = data[keyPath: \.fingerprint].stringValue,
      let modifiedValue: Double = data[keyPath: \.modified].doubleValue
    else {
      return nil
    }

    self.fingerprint = .init(rawValue: fingerprintValue)
    self.modified = Date(timeIntervalSince1970: modifiedValue)
    self.deletionAcknowledged = data[keyPath: \.deletionAcknowledged].boolValue ?? false
  }

  init(fingerprint: Fingerprint, modified: Date) {
    self.fingerprint = fingerprint
    self.modified = modified
    self.deletionAcknowledged = false
  }

  var json: JSON {
    var json: JSON = .object([:])
    json[keyPath: \.fingerprint] = .string(fingerprint.rawValue)
    json[keyPath: \.modified] = .float(modified.timeIntervalSince1970)
    if deletionAcknowledged {
      json[keyPath: \.deletionAcknowledged] = .bool(true)
    }
    return json
  }
}

extension NetworkRequestValidationFailure {

  /// `true` for the HTTP 400 returned when the current user already edited this metadata private key.
  /// Matched on the envelope header message - the only signal the API gives (its `code` is plain 400).
  fileprivate var indicatesMetadataPrivateKeyAlreadyEdited: Bool {
    guard
      let header: Dictionary<String, Any> = validationViolations["header"] as? Dictionary<String, Any>,
      let message: String = header["message"] as? String
    else {
      return false
    }
    return message.lowercased().contains("already edited")
  }
}
