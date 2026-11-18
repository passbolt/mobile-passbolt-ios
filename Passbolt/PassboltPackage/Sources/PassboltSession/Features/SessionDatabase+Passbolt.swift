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

import CryptoKit
import DatabaseOperations
import OSFeatures
import Session

// MARK: - Implementation

/// Database connection together with the account it was opened for.
private struct AccountDatabaseConnection: Sendable {

  fileprivate let accountID: Account.LocalID
  fileprivate let connection: SQLiteConnection
}

extension SessionDatabase {

  @MainActor fileprivate static func load(
    features: Features
  ) throws -> Self {

    let session: Session = try features.instance()
    let sessionState: SessionState = try features.instance()
    let sessionStateEnsurance: SessionStateEnsurance = try features.instance()
    let databaseAccess: DatabaseAccess = try features.instance()

    /// Key the database used to be encrypted with before per account random keys were
    /// introduced. It is still computed on every open so that a database created by an older
    /// build can be decrypted once and rekeyed in place - see `DatabaseAccess.openConnection`.
    @Sendable nonisolated func legacyDatabaseKey(
      from passphrase: Passphrase
    ) throws -> DatabaseKey {
      let key: String? = passphrase
        .rawValue
        .data(using: .utf8)
        .map { data in
          SHA512
            .hash(data: data)
            .compactMap { String(format: "%02x", $0) }
            .joined()
        }
      if let databaseKey: DatabaseKey = key.map(DatabaseKey.init(rawValue:)) {
        return databaseKey
      }
      else {
        throw
          InternalInconsistency
          .error("Failed to prepare database key")
      }
    }

    @SessionActor @Sendable func openDatabaseConnectionIfAble() async -> AccountDatabaseConnection? {
      guard let account: Account = sessionState.account()
      else { return .none }

      // Local database stays closed while MFA is pending, both at sign in
      // and when MFA is requested again during the session. Connection is
      // reopened on the session update emitted after MFA is provided.
      switch sessionState.pendingAuthorization() {
      case .mfa, .passphraseWithMFA:
        return .none

      case .passphrase, .none:
        break  // passphrase is awaited below
      }

      do {
        // The passphrase is no longer the database key, but it is still awaited here on
        // purpose: opening the local database stays gated on an authorized session.
        let passphrase: Passphrase = try await sessionStateEnsurance.passphrase(account)
        let key: DatabaseKey = try legacyDatabaseKey(from: passphrase)

        let connection: SQLiteConnection =
          try databaseAccess
          .openConnection(account.localID, key)
        return .init(
          accountID: account.localID,
          connection: connection
        )
      }
      catch {
        error.logged()
        return .none
      }
    }

    let databaseConnection: ComputedVariable<AccountDatabaseConnection?> = .init(
      transformed: session.updates
    ) { _ in
      await openDatabaseConnectionIfAble()
    }

    @Sendable nonisolated func currentConnection(
      _ accountID: Account.LocalID
    ) async throws -> SQLiteConnection {
      // session might have been switched to a different account,
      // never let it receive data of the previous one
      if let current: AccountDatabaseConnection = try await databaseConnection.value,
        current.accountID == accountID
      {
        return current.connection
      }
      else {
        throw
          DatabaseConnectionClosed
          .error()
      }
    }

    return Self(
      connection: currentConnection
    )
  }
}

extension FeaturesRegistry {

  internal mutating func usePassboltSessionDatabase() {
    self.use(
      .lazyLoaded(
        SessionDatabase.self,
        load: SessionDatabase
          .load(features:)
      )
    )
  }
}
