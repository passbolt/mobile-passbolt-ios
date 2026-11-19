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

import DatabaseOperations
import FeatureScopes
import Foundation
import Session

// MARK: - Implementation

extension ResourcesListFetchDatabaseOperation {

  @Sendable fileprivate static func execute(
    _ input: ResourcesDatabaseFilter,
    connection: SQLiteConnection
  ) throws -> Array<ResourceListItemDSV> {
    var statement: SQLiteStatement
    if let foldersFilter: ResourcesFolderDatabaseFilter = input.folders {

      // note that current filters application is not optimal,
      // it should be more performant if applied on recursive
      // select but it might be less readable
      // unless there is any performance issue it is preferred
      // to be left in this way
      if foldersFilter.flattenContent {
        statement = """
            WITH RECURSIVE
              flattenedResourceFolders(
                id
              )
            AS
              (
                SELECT
                  ? AS id

                UNION

                SELECT
                  resourceFolders.id AS id
                FROM
                  resourceFolders
                JOIN
                  flattenedResourceFolders
                ON
                  resourceFolders.parentFolderID IS flattenedResourceFolders.id
              )
            SELECT DISTINCT
              resources.id AS id,
              resourceTypes.id AS typeID,
              resourceTypes.slug AS typeSlug,
              resources.permission AS permission,
              resources.parentFolderID AS parentFolderID,
              resourceMetadata.name AS name,
              resourceMetadata.username AS username,
              resourceMetadata.icon_type AS iconType,
              resourceMetadata.icon_value AS iconValue,
              resourceMetadata.icon_background_color AS iconBackgroundColor,
              resources.expired AS expired,
              json_group_array(resourceURI.uri) AS uris
            FROM
              resources
            JOIN
              flattenedResourceFolders
            ON
              resources.parentFolderID IS flattenedResourceFolders.id
            JOIN
              resourceTypes
            ON
              resources.typeID = resourceTypes.id
            JOIN
              resourceMetadata
            ON
              resources.id = resourceMetadata.resource_id
            LEFT JOIN
              resourceURI
            ON
              resources.id = resourceURI.resource_id
            WHERE
              1 -- equivalent of true, used to simplify dynamic query building
          """
        statement.appendArguments(
          foldersFilter.folderID
        )
      }
      else {
        statement = """
            SELECT
              resources.id AS id,
              resourceTypes.id AS typeID,
              resourceTypes.slug AS typeSlug,
              resources.permission AS permission,
              resources.parentFolderID AS parentFolderID,
              resourceMetadata.name AS name,
              resourceMetadata.username AS username,
              resources.expired AS expired,
              resourceMetadata.icon_type AS iconType,
              resourceMetadata.icon_value AS iconValue,
              resourceMetadata.icon_background_color AS iconBackgroundColor,
              json_group_array(resourceURI.uri) AS uris
            FROM
              resources
            JOIN
              resourceTypes
            ON
              resources.typeID = resourceTypes.id
            JOIN
              resourceMetadata
            ON
              resources.id = resourceMetadata.resource_id
            LEFT JOIN
              resourceURI
            ON
              resources.id = resourceURI.resource_id
            WHERE
              resources.parentFolderID IS ?
          """
        statement.appendArgument(foldersFilter.folderID)
      }
    }
    else {
      statement = """
          SELECT
            resources.id AS id,
            resourceTypes.id AS typeID,
            resourceTypes.slug AS typeSlug,
            resources.permission AS permission,
            resources.parentFolderID AS parentFolderID,
            resourceMetadata.name AS name,
            resourceMetadata.username AS username,
            resources.expired AS expired,
            resourceMetadata.icon_type AS iconType,
            resourceMetadata.icon_value AS iconValue,
            resourceMetadata.icon_background_color AS iconBackgroundColor,
            json_group_array(resourceURI.uri) AS uris
          FROM
            resources
          JOIN
            resourceTypes
          ON
            resources.typeID = resourceTypes.id
          JOIN
            resourceMetadata
          ON
            resources.id = resourceMetadata.resource_id
          LEFT JOIN
            resourceURI
          ON
            resources.id = resourceURI.resource_id
          WHERE
            1 -- equivalent of true, used to simplify dynamic query building
        """
    }

    if let ftsParams: FTSQueryParameters = prepareFTSQueries(text: input.text) {
      if ftsParams.useTrigramIndex {
        let ftsFilter: SQLiteStatement = .statement(
          """
          resources.id IN (
            SELECT resourceID FROM resourceSearchIndex WHERE resourceSearchIndex MATCH ?
            UNION
            SELECT resourceID FROM resourceSearchIndexSubstring WHERE resourceSearchIndexSubstring MATCH ?
          )
          """,
          arguments: ftsParams.unicodeQuery,
          ftsParams.trigramQuery
        )
        statement.append(.and(ftsFilter))
      }
      else {
        let ftsFilter: SQLiteStatement = .statement(
          """
          resources.id IN (
            SELECT resourceID FROM resourceSearchIndex WHERE resourceSearchIndex MATCH ?
          )
          """,
          arguments: ftsParams.unicodeQuery
        )
        statement.append(.and(ftsFilter))
      }
    }
    else {
      /* NOP */
    }

    if let ftsParams: FTSQueryParameters = prepareFTSQueries(text: input.name, columnFilter: "name") {
      if ftsParams.useTrigramIndex {
        let ftsFilter: SQLiteStatement = .statement(
          """
          resources.id IN (
            SELECT resourceID FROM resourceSearchIndex WHERE resourceSearchIndex MATCH ?
            UNION
            SELECT resourceID FROM resourceSearchIndexSubstring WHERE resourceSearchIndexSubstring MATCH ?
          )
          """,
          arguments: ftsParams.unicodeQuery,
          ftsParams.trigramQuery
        )
        statement.append(.and(ftsFilter))
      }
      else {
        let ftsFilter: SQLiteStatement = .statement(
          """
          resources.id IN (
            SELECT resourceID FROM resourceSearchIndex WHERE resourceSearchIndex MATCH ?
          )
          """,
          arguments: ftsParams.unicodeQuery
        )
        statement.append(.and(ftsFilter))
      }
    }
    else {
      /* NOP */
    }

    if let ftsParams: FTSQueryParameters = prepareFTSQueries(text: input.url, columnFilter: "uris") {
      if ftsParams.useTrigramIndex {
        let ftsFilter: SQLiteStatement = .statement(
          """
          resources.id IN (
            SELECT resourceID FROM resourceSearchIndex WHERE resourceSearchIndex MATCH ?
            UNION
            SELECT resourceID FROM resourceSearchIndexSubstring WHERE resourceSearchIndexSubstring MATCH ?
          )
          """,
          arguments: ftsParams.unicodeQuery,
          ftsParams.trigramQuery
        )
        statement.append(.and(ftsFilter))
      }
      else {
        let ftsFilter: SQLiteStatement = .statement(
          """
          resources.id IN (
            SELECT resourceID FROM resourceSearchIndex WHERE resourceSearchIndex MATCH ?
          )
          """,
          arguments: ftsParams.unicodeQuery
        )
        statement.append(.and(ftsFilter))
      }
    }
    else {
      /* NOP */
    }

    if let ftsParams: FTSQueryParameters = prepareFTSQueries(text: input.username, columnFilter: "username") {
      if ftsParams.useTrigramIndex {
        let ftsFilter: SQLiteStatement = .statement(
          """
          resources.id IN (
            SELECT resourceID FROM resourceSearchIndex WHERE resourceSearchIndex MATCH ?
            UNION
            SELECT resourceID FROM resourceSearchIndexSubstring WHERE resourceSearchIndexSubstring MATCH ?
          )
          """,
          arguments: ftsParams.unicodeQuery,
          ftsParams.trigramQuery
        )
        statement.append(.and(ftsFilter))
      }
      else {
        let ftsFilter: SQLiteStatement = .statement(
          """
          resources.id IN (
            SELECT resourceID FROM resourceSearchIndex WHERE resourceSearchIndex MATCH ?
          )
          """,
          arguments: ftsParams.unicodeQuery
        )
        statement.append(.and(ftsFilter))
      }
    }
    else {
      /* NOP */
    }

    if input.favoriteOnly {
      statement.append("AND resources.favoriteID IS NOT NULL ")
    }

    if input.expiredOnly {
      let currentDate = Date.now.timeIntervalSince1970
      statement.append("AND resources.expired < ? ")
      statement.appendArgument(currentDate)
    }

    else {
      /* NOP */
    }

    // since we cannot use array in query directly
    // we are preparing it manually as argument for each element
    if input.includedTypeSlugs.count > 1 {
      statement.append(
        """
        AND (
            SELECT
              1
            FROM
              resourceTypes
            WHERE
              resourceTypes.id == resources.typeID
            AND
              resourceTypes.slug IN (
        """
      )
      for index in input.includedTypeSlugs.indices {
        if index == input.includedTypeSlugs.startIndex {
          statement.append("?")
        }
        else {
          statement.append(", ? ")
        }
        statement.appendArgument(input.includedTypeSlugs[index].rawValue)
      }
      statement.append(") LIMIT 1 )")
    }
    else if let includedTypeSlug: ResourceSpecification.Slug = input.includedTypeSlugs.first {
      statement.append(
        """
        AND (
          SELECT
            1
          FROM
            resourceTypes
          WHERE
            resourceTypes.id == resources.typeID
          AND
            resourceTypes.slug == ?
          LIMIT 1
        )
        """
      )
      statement.appendArgument(includedTypeSlug)
    }
    else {
      /* NOP */
    }

    // since we cannot use array in query directly
    // we are preparing it manually as argument for each element
    if input.excludedTypeSlugs.count > 1 {
      statement.append(
        """
        AND (
            SELECT
              1
            FROM
              resourceTypes
            WHERE
              resourceTypes.id == resources.typeID
            AND
              resourceTypes.slug NOT IN (
        """
      )
      for index in input.excludedTypeSlugs.indices {
        if index == input.excludedTypeSlugs.startIndex {
          statement.append("?")
        }
        else {
          statement.append(", ? ")
        }
        statement.appendArgument(input.excludedTypeSlugs[index].rawValue)
      }
      statement.append(") LIMIT 1 )")
    }
    else if let excludedTypeSlug: ResourceSpecification.Slug = input.excludedTypeSlugs.first {
      statement.append(
        """
        AND (
          SELECT
            1
          FROM
            resourceTypes
          WHERE
            resourceTypes.id == resources.typeID
          AND
            resourceTypes.slug != ?
          LIMIT 1
        )
        """
      )
      statement.appendArgument(excludedTypeSlug)
    }
    else {
      /* NOP */
    }

    if let includedResourceIDs: Set<Resource.ID> = input.includedResourceIDs {
      // an empty set matches no resources
      statement.append("AND resources.id")
      statement.append(in: includedResourceIDs)
    }
    else {
      /* NOP */
    }

    if let includedPasskeyResourceIDs: Set<Resource.ID> = input.includedPasskeyResourceIDs {
      // an empty set matches no passkeys, resources of other types are not affected
      statement.append(
        """
        AND (
          resources.typeID NOT IN (
            SELECT
              resourceTypes.id
            FROM
              resourceTypes
            WHERE
              resourceTypes.slug == ?
          )
          OR resources.id
        """
      )
      statement.appendArgument(ResourceSpecification.Slug.v5Passkey)
      statement.append(in: includedPasskeyResourceIDs)
      statement.append(")")
    }
    else {
      /* NOP */
    }

    // since we cannot use array in query directly
    // we are preparing it manually as argument for each element
    if input.permissions.count > 1 {
      statement.append("AND resources.permission IN (")
      for index in input.permissions.indices {
        if index == input.permissions.startIndex {
          statement.append("?")
        }
        else {
          statement.append(", ?")
        }
        statement.appendArgument(input.permissions[index].rawValue)
      }
      statement.append(") ")
    }
    else if let permission: Permission = input.permissions.first {
      statement.append("AND resources.permission == ? ")
      statement.appendArgument(permission)
    }
    else {
      /* NOP */
    }

    // since we cannot use array in query directly
    // we are preparing it manually as argument for each element
    if input.tags.count > 1 {
      statement.append(
        """
        AND (
          SELECT
            1
          FROM
            resourcesTags
          WHERE
            resourcesTags.resourceID == resources.id
          AND
            resourcesTags.resourceTagID
          IN (
        """
      )
      for index in input.tags.indices {
        if index == input.tags.startIndex {
          statement.append("?")
        }
        else {
          statement.append(", ?")
        }
        statement.appendArgument(input.tags[index])
      }
      statement.append(") LIMIT 1")
    }
    else if let tag: ResourceTag.ID = input.tags.first {
      statement.append(
        """
        AND (
          SELECT
            1
          FROM
            resourcesTags
          WHERE
            resourcesTags.resourceID == resources.id
          AND
            resourcesTags.resourceTagID == ?
          LIMIT 1
        )
        """
      )
      statement.appendArgument(tag)
    }
    else {
      /* NOP */
    }

    // since we cannot use array in query directly
    // we are preparing it manually as argument for each element
    if input.userGroups.count > 1 {
      statement.append(
        """
        AND (
          SELECT
            1
          FROM
            userGroupsResources
          WHERE
            userGroupsResources.resourceID == resources.id
          AND
            userGroupsResources.userGroupID
          IN (
        )
        """
      )
      for index in input.userGroups.indices {
        if index == input.userGroups.startIndex {
          statement.append("?")
        }
        else {
          statement.append(", ?")
        }
        statement.appendArgument(input.userGroups[index])
      }
      statement.append(") LIMIT 1")
    }
    else if let userGroup: UserGroup.ID = input.userGroups.first {
      statement.append(
        """
        AND (
          SELECT
            1
          FROM
            userGroupsResources
          WHERE
            userGroupsResources.resourceID == resources.id
          AND
            userGroupsResources.userGroupID == ?
          LIMIT 1
        )
        """
      )
      statement.appendArgument(userGroup)
    }
    else {
      /* NOP */
    }
    statement.append("GROUP BY resources.id")  // group by to avoid duplicates generated by multiple URIs

    switch input.sorting {
    case .nameAlphabetically:
      statement.append("ORDER BY resourceMetadata.name COLLATE NOCASE ASC ")

    case .modifiedRecently:
      statement.append("ORDER BY resources.modified DESC ")
    case .expiryDate:
      statement.append("ORDER BY resources.expired ASC ")
    }

    // apply pagination if specified
    if let limit: Int = input.limit {
      statement.append("LIMIT ? ")
      statement.appendArgument(limit)

      if input.offset > 0 {
        statement.append("OFFSET ? ")
        statement.appendArgument(input.offset)
      }
    }

    // end query
    statement.append(";")

    let urisDecoder: JSONDecoder = .default

    return
      try connection
      .fetch(using: statement) { dataRow -> ResourceListItemDSV in
        guard
          let id: Resource.ID = dataRow.id,
          let permission: Permission = dataRow.permission,
          let typeID: ResourceType.ID = dataRow.typeID,
          let typeSlug: ResourceSpecification.Slug = dataRow.typeSlug,
          let name: String = dataRow.name
        else {
          throw
            DatabaseIssue
            .error(
              underlyingError:
                DatabaseDataInvalid
                .error(for: ResourceListItemDSV.self)
            )
            .recording(dataRow, for: "dataRow")
        }

        let isExpired: Bool? = dataRow.expired.flatMap {
          let timestamp = Timestamp.init(rawValue: $0)
          return timestamp.asDate.timeIntervalSinceNow < 0
        }

        let resourceIcon: ResourceIcon = .init(
          type: dataRow.iconType.flatMap { .init(rawValue: $0) },
          value: dataRow.iconValue.flatMap(ResourceIcon.IconIdentifier.init(rawValue:)),
          backgroundColor: dataRow.iconBackgroundColor
        )

        // URIs come as a JSON array, so a URI may contain any text; LEFT JOIN without URIs yields [null]
        let urisJSON: String = dataRow.uris ?? "[]"
        let uris: Array<String>
        do {
          uris =
            try urisDecoder
            .decode(Array<String?>.self, from: Data(urisJSON.utf8))
            .compactMap { $0 }
        }
        catch {
          throw
            DatabaseIssue
            .error(
              underlyingError:
                DatabaseDataInvalid
                .error(for: ResourceListItemDSV.self)
            )
            .recording(dataRow, for: "dataRow")
        }

        return ResourceListItemDSV(
          id: id,
          type: .init(
            id: typeID,
            slug: typeSlug
          ),
          permission: permission,
          parentFolderID: dataRow.parentFolderID.flatMap(ResourceFolder.ID.init(rawValue:)),
          name: name,
          username: dataRow.username,
          uris: uris,
          isExpired: isExpired ?? false,
          icon: resourceIcon
        )
      }
  }
}

extension FeaturesRegistry {

  internal mutating func usePassboltResourcesListFetchDatabaseOperation() {
    self.use(
      FeatureLoader.databaseOperation(
        of: ResourcesListFetchDatabaseOperation.self,
        execute: ResourcesListFetchDatabaseOperation.execute(_:connection:)
      ),
      in: SessionScope.self
    )
  }
}
