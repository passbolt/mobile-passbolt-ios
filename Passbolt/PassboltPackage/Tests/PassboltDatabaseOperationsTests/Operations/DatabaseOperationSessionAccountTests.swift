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
import Database
import DatabaseOperations
import Session
import XCTest

@testable import PassboltDatabaseOperations

/// Database operations write only to the database of the account their session scope belongs to.
final internal class DatabaseOperationSessionAccountTests: DatabaseOperationsTestCase {

  private nonisolated let requestedAccountIDs: CriticalState<Array<Account.LocalID>> = .init(.init())

  override internal func registerOperations() {
    register(
      { $0.usePassboltResourceTypesFetchDatabaseOperation() },
      for: ResourceTypesFetchDatabaseOperation.self
    )
  }

  override internal func commonPrepare() async throws {
    try await super.commonPrepare()
    let connection: SQLiteConnection = try XCTUnwrap(self.databaseConnection)
    let requestedAccountIDs: CriticalState<Array<Account.LocalID>> = self.requestedAccountIDs
    // session database is now signed in to a different account than the operations' session scope (ada)
    patch(
      \SessionDatabase.connection,
      with: { (accountID: Account.LocalID) async throws -> SQLiteConnection in
        requestedAccountIDs.access { (ids: inout Array<Account.LocalID>) in ids.append(accountID) }
        guard accountID == Account.mock_frances.localID
        else { throw DatabaseConnectionClosed.error() }
        return connection
      }
    )
  }

  internal func test_operationWithTransaction_isRejected_forPreviousAccount() async throws {
    do {
      try await self.storeUsers([currentUser])
      XCTFail("Expected the store to be rejected for the previous account")
    }
    catch {
      XCTAssertTrue(error is DatabaseConnectionClosed, "Unexpected error: \(error)")
    }

    XCTAssertEqual(self.requestedAccountIDs.get(), [Account.mock_ada.localID])
    let connection: SQLiteConnection = try XCTUnwrap(self.databaseConnection)
    XCTAssertEqual(
      try connection.fetch(.statement("SELECT id FROM users;")).count,
      0,
      "Data of the previous account must not be stored."
    )
  }

  internal func test_operation_isRejected_forPreviousAccount() async throws {
    let operation: ResourceTypesFetchDatabaseOperation = try testedInstance()

    do {
      _ = try await operation()
      XCTFail("Expected the fetch to be rejected for the previous account")
    }
    catch {
      XCTAssertTrue(error is DatabaseConnectionClosed, "Unexpected error: \(error)")
    }

    XCTAssertEqual(self.requestedAccountIDs.get(), [Account.mock_ada.localID])
  }
}
