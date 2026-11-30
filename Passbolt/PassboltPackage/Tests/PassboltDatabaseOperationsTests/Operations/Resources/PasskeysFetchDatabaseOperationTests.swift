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
import Database
import DatabaseOperations
import Foundation
import XCTest

@testable import PassboltDatabaseOperations

final internal class PasskeysFetchDatabaseOperationTests: DatabaseOperationsTestCase {

  private let passkeyResourceType: ResourceType = .init(id: .init(), slug: .v5Passkey)

  override internal func registerOperations() {
    register(
      { $0.usePassboltPasskeysFetchDatabaseOperation() },
      for: PasskeysFetchDatabaseOperation.self
    )
  }

  override internal func commonPrepare() async throws {
    try await super.commonPrepare()

    try await self.storeUsers([currentUser])
    try await self.storeResourceTypes([testResourceType, passkeyResourceType])
  }

  internal func test_execute_returnsPasskeyAttributes_ofPasskeyResourcesOnly() async throws {
    try await self.storeResources([
      try self.passkeyResource(id: .mock_1, userName: "alice"),
      .create(id: .mock_2, resourceTypeId: testResourceType.id, name: "Password"),
    ])

    let operation: PasskeysFetchDatabaseOperation = try self.testedInstance()
    let results: Array<PasskeyCredentialDSV> = try await operation()

    XCTAssertEqual(
      results,
      [
        PasskeyCredentialDSV(
          resourceID: .mock_1,
          name: "webauthn.io",
          passkey: .init(
            relyingPartyID: "webauthn.io",
            credentialID: Data([0x01, 0x02]),
            userHandle: Data([0xFB, 0xFF]),
            userName: "alice"
          )
        )
      ]
    )
  }

  internal func test_execute_skipsPasskeysWithInvalidMetadata_andKeepsOthers() async throws {
    try await self.storeResources([
      try self.passkeyResource(id: .mock_1, userName: "alice", credentialID: .none),
      try self.passkeyResource(id: .mock_2, userName: "bob"),
    ])

    let operation: PasskeysFetchDatabaseOperation = try self.testedInstance()
    let results: Array<PasskeyCredentialDSV> = try await operation()

    XCTAssertEqual(results.map(\.resourceID), [.mock_2])
  }

  internal func test_execute_skipsPasskeysWithUndecodableMetadata_andKeepsOthers() async throws {
    try await self.storeResources([
      try self.passkeyResource(id: .mock_1, userName: "alice"),
      try self.passkeyResource(id: .mock_2, userName: "bob"),
    ])
    // the store operation accepts valid JSON only, corrupting the row directly
    let connection: SQLiteConnection = try XCTUnwrap(self.databaseConnection)
    try connection.execute(
      .statement(
        "UPDATE resourceMetadata SET data = ?1 WHERE resource_id = ?2;",
        arguments: Data([0x00]),
        Resource.ID.mock_1
      )
    )

    let operation: PasskeysFetchDatabaseOperation = try self.testedInstance()
    let results: Array<PasskeyCredentialDSV> = try await operation()

    XCTAssertEqual(results.map(\.resourceID), [.mock_2])
  }

  internal func test_execute_returnsPasskeys_sortedByName() async throws {
    try await self.storeResources([
      try self.passkeyResource(id: .mock_1, name: "zulu.example", userName: "alice"),
      try self.passkeyResource(id: .mock_2, name: "Alpha.example", userName: "bob"),
    ])

    let operation: PasskeysFetchDatabaseOperation = try self.testedInstance()
    let results: Array<PasskeyCredentialDSV> = try await operation()

    XCTAssertEqual(results.map(\.resourceID), [.mock_2, .mock_1])
  }

  /// Passkey resource with its attributes in the stored metadata JSON, as decrypted from the server.
  private func passkeyResource(
    id: Resource.ID,
    name: String = "webauthn.io",
    userName: String,
    credentialID: String? = Data([0x01, 0x02]).base64URLEncodedString()
  ) throws -> ResourceDTO {
    var resource: ResourceDTO = .create(id: id, resourceTypeId: passkeyResourceType.id, name: name)
    var metadata: JSON = [
      "name": .string(name),
      "username": .string(userName),
      "passkey": [
        "rp_id": "webauthn.io",
        "user_handle": .string(Data([0xFB, 0xFF]).base64URLEncodedString()),
        "prf_support": false,
      ],
    ]
    metadata.passkey.credential_id = credentialID.map(JSON.string) ?? .null
    resource.metadata = try .init(
      resourceId: id,
      data: try JSONEncoder.default.encode(metadata)
    )
    return resource
  }
}
