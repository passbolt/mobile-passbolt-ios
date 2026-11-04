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
import DatabaseOperations
import FeatureScopes
import Session

import struct Foundation.Data
import class Foundation.JSONDecoder

// MARK: - Implementation

extension PasskeysFetchDatabaseOperation {

  @Sendable fileprivate static func execute(
    _ input: Void,
    connection: SQLiteConnection
  ) throws -> Array<PasskeyCredentialDSV> {
    let statement: SQLiteStatement = .statement(
      """
      SELECT
        resources.id AS id,
        resourceTypes.id AS typeID,
        resourceMetadata.name AS name,
        resourceMetadata.data AS metadata
      FROM
        resources
      JOIN
        resourceTypes
      ON
        resources.typeID == resourceTypes.id
      JOIN
        resourceMetadata
      ON
        resources.id == resourceMetadata.resource_id
      WHERE
        resourceTypes.slug == ?1
      ORDER BY
        resourceMetadata.name COLLATE NOCASE ASC;
      """,
      arguments: ResourceSpecification.Slug.v5Passkey
    )

    return
      try connection
      .fetch(using: statement) { (dataRow: SQLiteRow) -> PasskeyCredentialDSV? in
        guard
          let id: Resource.ID = dataRow.id,
          let typeID: ResourceType.ID = dataRow.typeID,
          let name: String = dataRow.name,
          let metadata: Data = dataRow.metadata
        else {
          throw
            DatabaseDataInvalid
            .error(for: PasskeyCredentialDSV.self)
            .recording(dataRow, for: "dataRow")
        }

        // one broken passkey must not hide the others
        guard let metadataJSON: JSON = try? JSONDecoder.default.decode(JSON.self, from: metadata)
        else {
          Diagnostics.logger.info("Skipping passkey \(id.rawValue) with undecodable metadata.")
          return .none
        }
        let resource: Resource = .init(
          id: id,
          type: .init(
            id: typeID,
            slug: .v5Passkey
          ),
          meta: metadataJSON
        )
        guard let passkey: PasskeyCredential = resource.passkey
        else {
          Diagnostics.logger.info("Skipping passkey \(id.rawValue) with invalid metadata.")
          return .none
        }
        return PasskeyCredentialDSV(
          resourceID: id,
          name: name,
          passkey: passkey
        )
      }
      .compactMap { (item: PasskeyCredentialDSV?) -> PasskeyCredentialDSV? in item }
  }
}

extension FeaturesRegistry {

  internal mutating func usePassboltPasskeysFetchDatabaseOperation() {
    self.use(
      FeatureLoader.databaseOperation(
        of: PasskeysFetchDatabaseOperation.self,
        execute: PasskeysFetchDatabaseOperation.execute(_:connection:)
      ),
      in: SessionScope.self
    )
  }
}
