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

import Accounts
import DatabaseOperations
import OSFeatures

import struct Foundation.Data
import struct Foundation.URL

// MARK: - Implementation

extension AccountsListStorage {

  @MainActor fileprivate static func load(
    features: Features
  ) throws -> Self {
    let keychain: OSKeychain = features.instance()
    let files: OSFiles = features.instance()
    let preferences: OSPreferences = features.instance()
    let metadataKeyDataStore: MetadataKeyDataStore = try features.instance()
    let databaseAccess: DatabaseAccess = try features.instance()

    @Sendable func forceDelete(matching query: OSKeychainQuery) {
      Diagnostics.debug("Purging data for \(query.key)")
      switch keychain.delete(matching: query) {
      case .success:
        break
      case .failure(let error):
        error
          .asTheError()
          .pushing(.message("Keychain data force delete failed"))
          .recording(query, for: "query")
          .asFatalError()
      }
    }

    /// Removes everything the account's database consists of - the file, the `-wal` / `-shm`
    /// sidecars SQLite keeps next to it and the keychain entry holding its encryption key.
    /// `DatabaseAccess` is the single owner of that list: it is the code that creates those
    /// files and that key, so a second copy of the rule here would be free to drift from it.
    @Sendable func deleteDatabaseData(
      forAccountWithID accountID: Account.LocalID
    ) throws {
      try databaseAccess.delete(accountID)
    }

    @Sendable func ensureDataIntegrity() throws {
      Diagnostics.logger.info("Verifying data integrity...")
      defer {
        Diagnostics.logger.info("...data integrity verification finished")
      }

      // storedAccountsList - user defaults control list
      let storedAccountsList: Array<Account.LocalID> =
        preferences
        .load(Array<Account.LocalID>.self, for: .accountsList)
      Diagnostics.debug("Stored accounts list: \(storedAccountsList)")

      // storedAccounts - keychain accounts
      let storedAccounts: Array<Account.LocalID>
      switch keychain.loadAll(Account.self, matching: .accountsQuery) {
      case .success(let accounts):
        storedAccounts = accounts.map(\.localID)
      case .failure(let error):
        error.logged(
          info: .message("Failed to load accounts data, recovering with empty list")
        )
        forceDelete(matching: .accountsQuery)
        storedAccounts = .init()
      }
      Diagnostics.debug("Stored accounts: \(storedAccounts)")

      // storedAccountProfiles - keychain accounts metadata
      let storedAccountsProfiles: Array<Account.LocalID>
      switch keychain.loadAll(AccountProfile.self, matching: .accountsProfilesQuery) {
      case .success(let accounts):
        storedAccountsProfiles = accounts.map(\.accountID)
      case .failure(let error):
        error
          .logged(
            info: .message("Failed to load account profiles data, recovering with empty list")
          )
        forceDelete(matching: .accountsProfilesQuery)
        storedAccountsProfiles = .init()
      }
      Diagnostics.debug("Stored account profiles: \(storedAccountsProfiles)")

      // storedAccountMFATokens - keychain accounts mfa tokens
      let storedAccountMFATokens: Array<Account.LocalID>
      switch keychain.loadMeta(matching: .accountMFATokenQuery()) {
      case .success(let accounts):
        storedAccountMFATokens =
          accounts
          .compactMap(\.tag?.rawValue)
          .map(Account.LocalID.init(rawValue:))
      case .failure(let error):
        error.logged(
          info: .message("Failed to load account mfa tokens data, recovering with empty list")
        )
        forceDelete(matching: .accountMFATokenQuery())
        storedAccountMFATokens = .init()
      }
      Diagnostics.debug("Stored account mfa tokens: \(storedAccountMFATokens)")

      // storedServerFingerprints - keychain accounts server fingerprints
      let storedServerFingerprints: Array<Account.LocalID>
      switch keychain.loadMeta(matching: .serverFingerprintQuery()) {
      case .success(let accounts):
        storedServerFingerprints =
          accounts
          .compactMap(\.tag?.rawValue)
          .map(Account.LocalID.init(rawValue:))
      case .failure(let error):
        error
          .logged(
            info: .message("Failed to load account server fingerprint data, recovering with empty list")
          )
        forceDelete(matching: .serverFingerprintQuery())
        storedServerFingerprints = .init()
      }
      Diagnostics.debug("Stored server fingerprints: \(storedServerFingerprints)")

      // storedAccountKeys - keychain accounts private keys
      let storedAccountKeys: Array<Account.LocalID>
      let armoredKeysQuery: OSKeychainQuery = .init(
        key: "accountArmoredKey",
        tag: nil,
        requiresBiometrics: false
      )
      switch keychain.loadMeta(matching: armoredKeysQuery) {
      case .success(let keysMeta):
        storedAccountKeys =
          keysMeta
          .compactMap(\.tag)
          .map { tag in
            Account.LocalID(rawValue: tag.rawValue)
          }
      case .failure(let error):
        error.logged(
          info: .message("Failed to load armored keys metadata, recovering with empty list")
        )
        forceDelete(matching: armoredKeysQuery)
        storedAccountKeys = .init()
      }
      Diagnostics.debug("Stored account keys: \(storedAccountKeys)")

      let updatedAccountsList: Array<Account.LocalID> =
        storedAccountsList
        .filter {
          storedAccounts.contains($0)
            && storedAccountsProfiles.contains($0)
            && storedAccountKeys.contains($0)
        }
      preferences
        .save(updatedAccountsList, for: .accountsList)
      Diagnostics.debug("Updated accounts list: \(updatedAccountsList)")

      let accountsToRemove: Array<Account.LocalID> =
        storedAccounts
        .filter { !updatedAccountsList.contains($0) }

      for accountID in accountsToRemove {
        switch keychain.delete(matching: .accountQuery(for: accountID)) {
        case .success:
          continue
        case .failure(let error):
          throw
            error
            .asTheError()
            .pushing(.message("Failed to delete account"))
            .recording(accountID, for: "accountID")
            .log()
        }
      }
      Diagnostics.debug("Deleted accounts: \(accountsToRemove)")

      let accountProfilesToRemove: Array<Account.LocalID> =
        storedAccountsProfiles
        .filter { !updatedAccountsList.contains($0) }

      for accountID in accountProfilesToRemove {
        switch keychain.delete(matching: .accountProfileQuery(for: accountID)) {
        case .success:
          continue
        case .failure(let error):
          throw
            error
            .asTheError()
            .pushing(.message("Failed to delete account profile"))
            .recording(accountID, for: "accountID")
            .log()
        }
      }
      Diagnostics.debug("Deleted account profiles: \(accountProfilesToRemove)")

      let mfaTokensToRemove: Array<Account.LocalID> =
        storedAccountMFATokens
        .filter { !updatedAccountsList.contains($0) }

      for accountID in mfaTokensToRemove {
        switch keychain.delete(matching: .accountMFATokenQuery(for: accountID)) {
        case .success:
          continue
        case .failure(let error):
          throw
            error
            .logged(
              info: .message("Failed to delete account mfa token")
            )
        }
      }
      Diagnostics.debug("Deleted account mfa tokens: \(mfaTokensToRemove)")

      let serverFingerprintsToRemove: Array<Account.LocalID> =
        storedServerFingerprints
        .filter { !updatedAccountsList.contains($0) }

      for accountID in serverFingerprintsToRemove {
        switch keychain.delete(matching: .serverFingerprintQuery(for: accountID)) {
        case .success:
          continue
        case .failure(let error):
          throw
            error
            .asTheError()
            .pushing(.message("Failed to delete server fingerpring"))
            .recording(accountID, for: "accountID")
            .log()
        }
      }
      Diagnostics.debug("Deleted server fingerprints: \(serverFingerprintsToRemove)")

      let keysToRemove: Array<Account.LocalID> =
        storedAccountKeys
        .filter { !updatedAccountsList.contains($0) }

      for accountID in keysToRemove {
        switch keychain.delete(matching: .accountArmoredKeyQuery(for: accountID)) {
        case .success:
          continue
        case .failure(let error):
          throw
            error
            .asTheError()
            .pushing(.message("Failed to delete account private key"))
            .recording(accountID, for: "accountID")
            .log()
        }
      }
      Diagnostics.debug("Deleted account private keys: \(keysToRemove)")

      if updatedAccountsList.isEmpty {
        Diagnostics.debug("Deleting stored passphrases")
        switch keychain.delete(matching: .accountPassphraseDeletionQuery()) {
        case .success:
          break
        case .failure(let error):
          throw
            error
            .asTheError()
            .pushing(.message("Failed to delete stored passphrases"))
            .log()
        }
      }
      else {
        /* We can't delete passphrases selectively due to biometrics */
      }

      let applicationDataDirectory: URL = try files.applicationDataDirectory()

      // The `-wal` / `-shm` sidecars are listed alongside the database itself so that a crash
      // which left one behind without its `.sqlite` file still yields the account it belongs
      // to. Otherwise such an orphan would never be seen here and never be removed.
      let databaseFileSuffixes: Array<String> = [
        ".sqlite",
        ".sqlite-wal",
        ".sqlite-shm",
      ]

      var storedDatabases: Array<Account.LocalID> = .init()
      for fileName: String in try files.contentsOfDirectory(applicationDataDirectory) {
        guard
          let suffix: String = databaseFileSuffixes.first(where: { fileName.hasSuffix($0) })
        else { continue }
        var identifier: String = fileName
        identifier.removeLast(suffix.count)
        guard !identifier.isEmpty
        else { continue }
        let accountID: Account.LocalID = .init(rawValue: identifier)
        guard !storedDatabases.contains(accountID)
        else { continue }
        storedDatabases.append(accountID)
      }

      Diagnostics.debug("Stored databases: \(storedDatabases)")

      let databasesToRemove: Array<Account.LocalID> =
        storedDatabases
        .filter { !updatedAccountsList.contains($0) }

      for accountID in databasesToRemove {
        try deleteDatabaseData(forAccountWithID: accountID)
      }

      Diagnostics.debug("Deleted account databases: \(databasesToRemove)")

      let deleted: Set<Account.LocalID> = .init(
        accountsToRemove + accountProfilesToRemove + keysToRemove + databasesToRemove
      )

      Diagnostics.debug("Deleted accounts: \(deleted)")
    }

    @Sendable func loadAccounts() -> Array<Account> {
      let keychainLoadResult: Result<Array<Account>, Error> =
        keychain
        .loadAll(
          Account.self,
          matching: .accountsQuery
        )
      switch keychainLoadResult {
      case .success(let accounts):
        return accounts
      case .failure(let error):
        error.logged(
          info: .message("Failed to load accounts")
        )
        return []
      }
    }

    @Sendable func loadLastUsedAccount() -> Account? {
      preferences
        .load(
          Account.LocalID.self,
          for: .lastUsedAccount
        )
        .flatMap { accountID in
          guard !accountID.rawValue.isEmpty else { return .none }
          let keychainResult: Result<Account?, Error> =
            keychain
            .loadFirst(
              Account.self,
              matching: .accountQuery(for: accountID)
            )
          switch keychainResult {
          case .success(let account):
            return account
          case .failure(let error):
            error.logged(
              info: .message("Failed to load last used account")
            )
            return nil
          }
        }
    }

    @Sendable func storeLastUsedAccount(_ accountID: Account.LocalID) {
      preferences.save(accountID, for: .lastUsedAccount)
    }

    @Sendable func store(
      account: Account,
      profile: AccountProfile,
      armoredKey: ArmoredPGPPrivateKey
    ) throws {
      // data integrity check performs cleanup in case of partial success
      defer {
        do {
          try ensureDataIntegrity()
        }
        catch {
          error
            .asTheError()
            .asFatalError(message: "Data integrity protection")
        }
      }

      try keychain
        .save(profile, for: .accountProfileQuery(for: account.localID))
        .get()
      try keychain
        .save(account, for: .accountQuery(for: account.localID))
        .get()
      try keychain
        .save(
          armoredKey,
          for: .accountArmoredKeyQuery(for: account.localID)
        )
        .get()
      var accountIdentifiers: Array<Account.LocalID> =
        preferences
        .load(Array<Account.LocalID>.self, for: .accountsList)
      accountIdentifiers.append(account.localID)
      preferences.save(accountIdentifiers, for: .accountsList)
      preferences.save(account.localID, for: .lastUsedAccount)
      // workaround to ensure that AccountInitialSetup is set up properly for new account
      // it should be changed when refactoring AccountsDataStore
      preferences.save(AccountInitialSetup.SetupElement.allCases, for: "unfinishedSetup-\(account.localID)")
    }

    @Sendable func deleteAccount(withID accountID: Account.LocalID) {
      // There is a risk of calling this method with valid session for deleted account,
      // we should assert on that or make it impossible")

      // data integrity check performs cleanup in case of partial success
      defer {
        do {
          try ensureDataIntegrity()
        }
        catch {
          error
            .asTheError()
            .asFatalError(message: "Data integrity protection")
        }
      }

      var accountIdentifiers: Array<Account.LocalID> =
        preferences
        .load(Array<Account.LocalID>.self, for: .accountsList)

      accountIdentifiers.removeAll(where: { $0 == accountID })
      preferences.save(accountIdentifiers, for: .accountsList)
      let lastUsedAccount: Account.LocalID? =
        preferences
        .load(
          Account.LocalID.self,
          for: .lastUsedAccount
        )

      if lastUsedAccount == accountID {
        preferences
          .deleteValue(
            for: .lastUsedAccount
          )
      }
      else {
        /* */
      }
      do {
        try keychain
          .delete(matching: .accountPassphraseQuery(for: accountID))
          .get()

        try keychain
          .delete(matching: .accountArmoredKeyQuery(for: accountID))
          .get()

        try keychain
          .delete(matching: .accountMFATokenQuery(for: accountID))
          .get()

        try metadataKeyDataStore.deletePinnedMetadataKey(accountID)

        try keychain
          .delete(matching: .accountQuery(for: accountID))
          .get()

        try keychain
          .delete(matching: .accountProfileQuery(for: accountID))
          .get()

        try deleteDatabaseData(forAccountWithID: accountID)
      }
      catch {
        error.logged(
          info: .message("Failed to properly delete account")
        )
      }
    }

    return Self(
      verifyDataIntegrity: ensureDataIntegrity,
      loadAccounts: loadAccounts,
      loadLastUsedAccount: loadLastUsedAccount,
      storeLastUsedAccount: storeLastUsedAccount(_:),
      storeAccount: store(account:profile:armoredKey:),
      deleteAccount: deleteAccount(withID:)
    )
  }
}

extension OSPreferences.Key {

  fileprivate static var accountsList: Self { "accountsList" }
  fileprivate static var lastUsedAccount: Self { "lastUsedAccount" }
}

extension OSKeychainQuery {

  fileprivate static var accountsQuery: Self {
    Self(
      key: "account",
      tag: nil,
      requiresBiometrics: false
    )
  }

  fileprivate static func accountQuery(
    for identifier: Account.LocalID
  ) -> Self {
    assert(
      !identifier.rawValue.isEmpty,
      "Cannot use empty account identifiers for account keychain operations"
    )
    return Self(
      key: "account",
      tag: .init(rawValue: identifier.rawValue),
      requiresBiometrics: false
    )
  }

  fileprivate static var accountsProfilesQuery: Self {
    Self(
      key: "accountProfile",
      tag: nil,
      requiresBiometrics: false
    )
  }

  fileprivate static func accountProfileQuery(
    for identifier: Account.LocalID
  ) -> Self {
    assert(
      !identifier.rawValue.isEmpty,
      "Cannot use empty account identifiers for account keychain operations"
    )
    return Self(
      key: "accountProfile",
      tag: .init(rawValue: identifier.rawValue),
      requiresBiometrics: false
    )
  }

  fileprivate static func accountArmoredKeyQuery(
    for identifier: Account.LocalID
  ) -> Self {
    assert(
      !identifier.rawValue.isEmpty,
      "Cannot use empty account identifiers for private key keychain operations"
    )
    return Self(
      key: "accountArmoredKey",
      tag: .init(rawValue: identifier.rawValue),
      requiresBiometrics: false
    )
  }

  fileprivate static func accountPassphraseDeletionQuery() -> Self {
    Self(
      key: "accountPassphrase",
      tag: nil,
      // all passphrases has to be stored with biometrics, but it is not required to delete them
      requiresBiometrics: false
    )
  }

  fileprivate static func accountPassphraseQuery(
    for identifier: Account.LocalID
  ) -> Self {
    assert(
      !identifier.rawValue.isEmpty,
      "Cannot use empty account identifiers for passphrase keychain operations"
    )
    return Self(
      key: "accountPassphrase",
      tag: .init(rawValue: identifier.rawValue),
      requiresBiometrics: true
    )
  }

  fileprivate static func accountMFATokenQuery(
    for identifier: Account.LocalID? = nil
  ) -> Self {
    assert(
      identifier == nil || !(identifier?.rawValue.isEmpty ?? false),
      "Cannot use empty account identifiers for database operations"
    )
    return Self(
      key: "accountMFAToken",
      tag: (identifier?.rawValue).map(OSKeychainQuery.Tag.init(rawValue:)),
      requiresBiometrics: false
    )
  }

  fileprivate static func serverFingerprintQuery(
    for identifier: Account.LocalID? = nil
  ) -> Self {
    assert(
      identifier == nil || !(identifier?.rawValue.isEmpty ?? false),
      "Cannot use empty account identifiers for database operations"
    )
    return Self(
      key: "serverFingerprint",
      tag: (identifier?.rawValue).map(OSKeychainQuery.Tag.init(rawValue:)),
      requiresBiometrics: false
    )
  }
}

extension FeaturesRegistry {

  public mutating func usePassboltAccountsListStorage() {
    self.use(
      .lazyLoaded(
        AccountsListStorage.self,
        load: AccountsListStorage.load(features:)
      )
    )
  }
}
