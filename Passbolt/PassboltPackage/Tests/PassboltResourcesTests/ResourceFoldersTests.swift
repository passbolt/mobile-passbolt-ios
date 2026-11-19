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
import Resources
import SessionData
import TestExtensions

@testable import PassboltResources

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverUseImplicitlyUnwrappedOptionals
final class ResourceFoldersTests: LoadableFeatureTestCase<ResourceFolders>, @unchecked Sendable {

  override class var testedImplementationScope: any FeaturesScope.Type { SessionScope.self }

  override class func testedImplementationRegister(
    _ registry: inout FeaturesRegistry
  ) {
    registry.usePassboltResourceFolders()
  }

  private var updatesSequenceSource: Variable<Timestamp>!

  override func prepare() throws {
    self.set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1
      )
    )

    updatesSequenceSource = .init(initial: 0)
    patch(
      \SessionData.lastUpdate,
      with: updatesSequenceSource.asAnyUpdatable()
    )
    use(ResourceFolderDetailsFetchDatabaseOperation.placeholder)
  }

  func test_filteredFolderContent_producesContentForRequestedFolderIDAndFlatteningMode() async throws {
    patch(
      \ResourceFoldersListFetchDatabaseOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    let filter: ResourceFoldersFilter = .init(
      sorting: .nameAlphabetically,
      text: "",
      folderID: .mock_1,
      flattenContent: false,
      permissions: .init()
    )

    let feature: ResourceFolders = try self.testedInstance()

    await XCTAssertError(matches: MockIssue.self) {
      try await feature.filteredFolderContent(filter)
    }
  }

  func test_filteredFolderContent_throws_whenDatabaseFetchingFail() async throws {
    patch(
      \ResourceFoldersListFetchDatabaseOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    let filter: ResourceFoldersFilter = .init(
      sorting: .nameAlphabetically,
      text: "",
      folderID: .mock_1,
      flattenContent: false,
      permissions: .init()
    )

    let feature: ResourceFolders = try self.testedInstance()

    await XCTAssertError(matches: MockIssue.self) {
      try await feature.filteredFolderContent(filter)
    }
  }

  func test_filteredFolderContent_producesContent_whenDatabaseFetchingSucceeds() async throws {
    let folders: Array<ResourceFolderListItemDSV> = [.mock_1]

    let resources: Array<ResourceListItemDSV> = .testResources

    patch(
      \ResourceFoldersListFetchDatabaseOperation.execute,
      with: always(folders)
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always(resources)
    )

    let filter: ResourceFoldersFilter = .init(
      sorting: .nameAlphabetically,
      text: "",
      folderID: .mock_1,
      flattenContent: false,
      permissions: .init()
    )

    let feature: ResourceFolders = try self.testedInstance()

    let result: ResourceFolderContent = try await feature.filteredFolderContent(filter)

    XCTAssertEqual(
      result,
      .init(
        folderID: filter.folderID,
        flattened: filter.flattenContent,
        subfolders: folders,
        resources: resources
      )
    )
  }

  func test_filteredFolderContent_producesContentWithRequestedFolderID_whenDatabaseFetchingSucceeds() async throws {
    let folders: Array<ResourceFolderListItemDSV> = [.mock_1]

    let resources: Array<ResourceListItemDSV> = .testResources

    patch(
      \ResourceFoldersListFetchDatabaseOperation.execute,
      with: always(folders)
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always(resources)
    )

    let filter: ResourceFoldersFilter = .init(
      sorting: .nameAlphabetically,
      text: "",
      folderID: .mock_1,
      flattenContent: false,
      permissions: .init()
    )

    let feature: ResourceFolders = try self.testedInstance()

    let result: ResourceFolderContent = try await feature.filteredFolderContent(filter)

    XCTAssertEqual(
      result,
      .init(
        folderID: filter.folderID,
        flattened: filter.flattenContent,
        subfolders: folders,
        resources: resources
      )
    )
  }

  func test_filteredFolderContent_producesNewContent_whenFiltersChange() async throws {
    let folders: Array<ResourceFolderListItemDSV> = [.mock_1]

    let resources: Array<ResourceListItemDSV> = .testResources

    patch(
      \ResourceFoldersListFetchDatabaseOperation.execute,
      with: always(folders)
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always(resources)
    )

    let filters: Array<ResourceFoldersFilter> = [
      .init(
        sorting: .nameAlphabetically,
        text: "",
        folderID: .mock_1,
        flattenContent: false,
        permissions: .init()
      ),
      .init(
        sorting: .nameAlphabetically,
        text: "",
        folderID: .mock_2,
        flattenContent: false,
        permissions: .init()
      ),
    ]

    let feature: ResourceFolders = try self.testedInstance()

    var result: Array<ResourceFolderContent> = .init()
    try await result.append(feature.filteredFolderContent(filters[0]))
    try await result.append(feature.filteredFolderContent(filters[1]))

    XCTAssertEqual(
      result,
      [
        .init(
          folderID: filters[0].folderID,
          flattened: filters[0].flattenContent,
          subfolders: folders,
          resources: resources
        ),
        .init(
          folderID: filters[1].folderID,
          flattened: filters[1].flattenContent,
          subfolders: folders,
          resources: resources
        ),
      ]
    )
  }

  func test_filteredFolderContent_requestsOnlyTOTPTypes_whenOTPOnly() async throws {
    let requestedTypes: CriticalState<Set<ResourceSpecification.Slug>?> = .init(.none)
    patch(
      \ResourceFoldersListFetchDatabaseOperation.execute,
      with: always(Array<ResourceFolderListItemDSV>())
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (filter: ResourcesDatabaseFilter) -> Array<ResourceListItemDSV> in
        requestedTypes.access { (types: inout Set<ResourceSpecification.Slug>?) in
          types = filter.includedTypeSlugs
        }
        return []
      }
    )

    let filter: ResourceFoldersFilter = .init(
      sorting: .nameAlphabetically,
      text: "",
      folderID: .mock_1,
      flattenContent: false,
      permissions: .init(),
      otpOnly: true
    )

    let feature: ResourceFolders = try self.testedInstance()

    _ = try await feature.filteredFolderContent(filter)

    XCTAssertEqual(requestedTypes.get(\.self), ResourceSpecification.Slug.allTOTPTypes)
  }

  func test_filteredFolderContent_requestsAllTypes_whenNotOTPOnly() async throws {
    let requestedTypes: CriticalState<Set<ResourceSpecification.Slug>?> = .init(.none)
    patch(
      \ResourceFoldersListFetchDatabaseOperation.execute,
      with: always(Array<ResourceFolderListItemDSV>())
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (filter: ResourcesDatabaseFilter) -> Array<ResourceListItemDSV> in
        requestedTypes.access { (types: inout Set<ResourceSpecification.Slug>?) in
          types = filter.includedTypeSlugs
        }
        return []
      }
    )

    let filter: ResourceFoldersFilter = .init(
      sorting: .nameAlphabetically,
      text: "",
      folderID: .mock_1,
      flattenContent: false,
      permissions: .init()
    )

    let feature: ResourceFolders = try self.testedInstance()

    _ = try await feature.filteredFolderContent(filter)

    XCTAssertEqual(requestedTypes.get(\.self), Set<ResourceSpecification.Slug>())
  }

  func test_filteredFolderContent_requestsOnlySigningPasskeys_forPasskeySignIn() async throws {
    let requested: CriticalState<ResourcesDatabaseFilter?> = .init(.none)
    patch(
      \ResourceFoldersListFetchDatabaseOperation.execute,
      with: always(Array<ResourceFolderListItemDSV>())
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (filter: ResourcesDatabaseFilter) -> Array<ResourceListItemDSV> in
        requested.set(filter)
        return []
      }
    )
    let matched: CriticalState<PasskeyAssertionParameters?> = .init(.none)
    patch(
      \PasskeyCredentials.matching,
      with: { (parameters: PasskeyAssertionParameters) -> Array<PasskeyCredentialDSV> in
        matched.set(parameters)
        return [
          .init(
            resourceID: .mock_2,
            name: "webauthn.io",
            passkey: .init(
              relyingPartyID: "webauthn.io",
              credentialID: Data([0x01, 0x02]),
              userHandle: Data([0xFB, 0xFF]),
              userName: "demo1"
            )
          )
        ]
      }
    )
    let assertion: PasskeyAssertionParameters = .init(
      relyingPartyID: "webauthn.io",
      clientDataHash: Data(repeating: 0xCD, count: 32),
      allowedCredentialIDs: [Data([0x01, 0x02])]
    )

    let filter: ResourceFoldersFilter = .init(
      sorting: .nameAlphabetically,
      text: "",
      folderID: .mock_1,
      flattenContent: false,
      permissions: .init(),
      otpOnly: true,
      passkeys: .signableOnly(assertion)
    )

    let feature: ResourceFolders = try self.testedInstance()

    _ = try await feature.filteredFolderContent(filter)

    // passkeys of other accounts or websites are not listed, they cannot sign the request
    XCTAssertEqual(matched.get(\.self), assertion)
    XCTAssertEqual(requested.get(\.self)?.includedResourceIDs, [.mock_2])
    XCTAssertNil(requested.get(\.self)?.includedPasskeyResourceIDs)
    // a passkey request never lists TOTP resources
    XCTAssertEqual(requested.get(\.self)?.includedTypeSlugs, [.v5Passkey])
  }

  func test_filteredFolderContent_listsOnlyPasskeysAbleToSign_forPasswordsWithPasskeys() async throws {
    let requested: CriticalState<ResourcesDatabaseFilter?> = .init(.none)
    patch(
      \ResourceFoldersListFetchDatabaseOperation.execute,
      with: always(Array<ResourceFolderListItemDSV>())
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (filter: ResourcesDatabaseFilter) -> Array<ResourceListItemDSV> in
        requested.set(filter)
        return []
      }
    )
    patch(
      \PasskeyCredentials.matching,
      with: always(
        [
          .init(
            resourceID: .mock_2,
            name: "webauthn.io",
            passkey: .init(
              relyingPartyID: "webauthn.io",
              credentialID: Data([0x01, 0x02]),
              userHandle: Data([0xFB, 0xFF]),
              userName: "demo1"
            )
          )
        ]
      )
    )

    let filter: ResourceFoldersFilter = .init(
      sorting: .nameAlphabetically,
      text: "",
      folderID: .mock_1,
      flattenContent: false,
      permissions: .init(),
      passkeys: .signableWithOtherResources(
        .init(
          relyingPartyID: "webauthn.io",
          clientDataHash: Data(repeating: 0xCD, count: 32),
          allowedCredentialIDs: .init()
        )
      )
    )

    let feature: ResourceFolders = try self.testedInstance()

    _ = try await feature.filteredFolderContent(filter)

    // passwords are listed as without a passkey sign in, passkeys are limited to the ones able to sign it
    XCTAssertNil(requested.get(\.self)?.includedResourceIDs)
    XCTAssertEqual(requested.get(\.self)?.includedPasskeyResourceIDs, [.mock_2])
  }

  func test_filteredFolderContent_doesNotLimitResourceIDs_withoutPasskeySignIn() async throws {
    let requested: CriticalState<ResourcesDatabaseFilter?> = .init(.none)
    patch(
      \ResourceFoldersListFetchDatabaseOperation.execute,
      with: always(Array<ResourceFolderListItemDSV>())
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (filter: ResourcesDatabaseFilter) -> Array<ResourceListItemDSV> in
        requested.set(filter)
        return []
      }
    )

    let filter: ResourceFoldersFilter = .init(
      sorting: .nameAlphabetically,
      text: "",
      folderID: .mock_1,
      flattenContent: false,
      permissions: .init()
    )

    let feature: ResourceFolders = try self.testedInstance()

    _ = try await feature.filteredFolderContent(filter)

    XCTAssertNotNil(requested.get(\.self))
    XCTAssertNil(requested.get(\.self)?.includedResourceIDs)
  }
}
