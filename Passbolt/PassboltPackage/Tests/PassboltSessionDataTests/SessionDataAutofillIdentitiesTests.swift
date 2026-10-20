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

import CoreTest
import Metadata
import TestExtensions

@testable import PassboltSessionData

// swift-format-ignore: AlwaysUseLowerCamelCase
final class SessionDataAutofillIdentitiesTests: FeaturesTestCase {

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    register(
      { $0.usePassboltSessionData() },
      for: SessionData.self
    )
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default.with { $0.metadata = .init(enabled: false) }
      )
    )
    patch(
      \UsersFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \UsersStoreDatabaseOperation.execute,
      with: always(Void())
    )
    patch(
      \UserGroupsFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \UserGroupsStoreDatabaseOperation.execute,
      with: always(Void())
    )
    patch(
      \OSTime.timestamp,
      with: always(0)
    )
    patch(
      \ResourceTypesFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \ResourceTypesStoreDatabaseOperation.execute,
      with: always(Void())
    )
    patch(
      \MetadataKeysService.cleanupDecryptionCache,
      with: always(Void())
    )
    patch(
      \ResourceUpdater.updateResources,
      with: { _, _ in }
    )
    patch(
      \Session.execute,
      with: { .init(operation: $0) }
    )
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always([])
    )
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: always(Void())
    )
  }

  func test_refreshIfNeeded_registersIdentities_forResourcesWithHost() async throws {
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always(
        [
          .mockTOTP(id: .mock_1, name: "With scheme", uris: ["https://sub.example.com/login?a=b"]),
          .mockTOTP(id: .mock_2, name: "Without scheme", uris: ["example.org/path"]),
          .mockTOTP(id: .mock_3, name: "Without URL", uris: []),
          .mockTOTP(id: .mock_3, name: "Without host", uris: [""]),
        ]
      )
    )
    let registered: CriticalState<Array<OSCredentialIdentityStore.CredentialIdentity>?> = .init(.none)
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (identities: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        registered.access { (stored: inout Array<OSCredentialIdentityStore.CredentialIdentity>?) in
          stored = identities
        }
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertEqual(
      registered.get(\.self),
      [
        .oneTimeCode(
          domain: "sub.example.com",
          label: "With scheme",
          recordIdentifier: Resource.ID.mock_1.rawValue.rawValue.uuidString.lowercased()
        ),
        .oneTimeCode(
          domain: "example.org",
          label: "Without scheme",
          recordIdentifier: Resource.ID.mock_2.rawValue.rawValue.uuidString.lowercased()
        ),
      ],
      "Only resources with a host in their URL are registered, a missing scheme is accepted"
    )
  }

  func test_refreshIfNeeded_registersIdentity_forEachDistinctDomainOfResourceURIs() async throws {
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always(
        [
          .mockTOTP(
            id: .mock_1,
            name: "Multiple URIs",
            uris: [
              "https://example.com",
              "https://example.com/login",
              "https://EXAMPLE.com",
              "accounts.example.org",
              "",
            ]
          )
        ]
      )
    )
    let registered: CriticalState<Array<OSCredentialIdentityStore.CredentialIdentity>?> = .init(.none)
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (identities: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        registered.access { (stored: inout Array<OSCredentialIdentityStore.CredentialIdentity>?) in
          stored = identities
        }
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertEqual(
      registered.get(\.self),
      [
        .oneTimeCode(
          domain: "example.com",
          label: "Multiple URIs",
          recordIdentifier: Resource.ID.mock_1.rawValue.rawValue.uuidString.lowercased()
        ),
        .oneTimeCode(
          domain: "accounts.example.org",
          label: "Multiple URIs",
          recordIdentifier: Resource.ID.mock_1.rawValue.rawValue.uuidString.lowercased()
        ),
      ],
      "Each distinct domain is registered once regardless of case, URIs without a host are skipped"
    )
  }

  func test_refreshIfNeeded_fetchesOnlyTOTPResources_forIdentities() async throws {
    let requestedTypes: CriticalState<Set<ResourceSpecification.Slug>?> = .init(.none)
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (filter: ResourcesDatabaseFilter) -> Array<ResourceListItemDSV> in
        requestedTypes.access { (types: inout Set<ResourceSpecification.Slug>?) in
          types = filter.includedTypeSlugs
        }
        return []
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()

    XCTAssertEqual(requestedTypes.get(\.self), ResourceSpecification.Slug.allTOTPTypes)
  }

  func test_refreshIfNeeded_doesNotRegisterIdentities_whenResourcesRefreshFails() async throws {
    patch(
      \ResourceUpdater.updateResources,
      with: { _, _ in
        throw MockIssue.error()
      }
    )
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (_: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        XCTFail("Identities must not be replaced after a failed resources refresh")
      }
    )

    let feature: SessionData = try self.testedInstance()
    await verifyIf(
      try await feature.refreshIfNeeded(),
      throws: MockIssue.self
    )
  }

  func test_refreshIfNeeded_succeeds_whenFetchingIdentitiesFails() async throws {
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \OSCredentialIdentityStore.replaceIdentities,
      with: { (_: Array<OSCredentialIdentityStore.CredentialIdentity>) in
        XCTFail("Identities must stay unchanged when they could not be read")
      }
    )

    let feature: SessionData = try self.testedInstance()
    try await feature.refreshIfNeeded()
  }
}

extension ResourceListItemDSV {

  fileprivate static func mockTOTP(
    id: Resource.ID,
    name: String,
    uris: Array<String>
  ) -> Self {
    .init(
      id: id,
      type: .mock_totp,
      permission: .owner,
      parentFolderID: .none,
      name: name,
      username: .none,
      uris: uris,
      icon: .none
    )
  }
}
