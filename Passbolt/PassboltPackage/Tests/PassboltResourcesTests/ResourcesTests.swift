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

import FeatureScopes
import Resources
import SessionData
import TestExtensions
import XCTest

@testable import Accounts
@testable import PassboltResources

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverUseImplicitlyUnwrappedOptionals
final class ResourcesControllerTests: FeaturesTestCase {

  let updatesSequence: Variable<Timestamp> = .init(initial: 0)

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    register(
      { $0.usePassboltResources() },
      for: ResourcesController.self
    )
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1
      )
    )
    patch(
      \Session.currentAccount,
      with: always(.mock_ada)
    )
    patch(
      \ResourcesStoreDatabaseOperation.execute,
      with: always(Void())
    )
    patch(
      \ResourceTypesStoreDatabaseOperation.execute,
      with: always(Void())
    )
    patch(
      \ResourcesFetchNetworkOperation.execute,
      with: always(.empty())
    )
    patch(
      \ResourceTypesFetchNetworkOperation.execute,
      with: always([])
    )
    patch(
      \OSTime.timestamp,
      with: always(100)
    )
    patch(
      \SessionData.lastUpdate,
      with: self.updatesSequence.asAnyUpdatable()
    )
    patch(
      \SessionData.refreshIfNeeded,
      with: always(Void())
    )
  }

  func test_filteredResourcesList_publishesResourcesFromDatabase() async throws {
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: always(.testResources)
    )

    let feature: ResourcesController = try testedInstance()

    let result: Array<ResourceListItemDSV>? =
      try await feature
      .filteredResourcesList(testFilter)

    XCTAssertEqual(result, .testResources)
  }

  func test_filteredResourcesList_usesFilterWhenAccessingDatabase() async throws {
    let expectedResult: ResourcesDatabaseFilter = testDatabaseFilter
    let result: UnsafeSendable<ResourcesDatabaseFilter> = .init()
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (input) async throws in
        result.value = input
        return .testResources
      }
    )

    let feature: ResourcesController = try testedInstance()

    _ = try await feature.filteredResourcesList(testFilter)

    XCTAssertEqual(result.value, expectedResult)
  }

  func test_filteredResourcesList_requestsOnlySigningPasskeys_forPasskeySignIn() async throws {
    let result: UnsafeSendable<ResourcesDatabaseFilter> = .init()
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (input) async throws in
        result.value = input
        return .testResources
      }
    )
    let matched: UnsafeSendable<PasskeyAssertionParameters> = .init()
    patch(
      \PasskeyCredentials.matching,
      with: { (parameters: PasskeyAssertionParameters) async throws -> Array<PasskeyCredentialDSV> in
        matched.value = parameters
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

    let feature: ResourcesController = try testedInstance()

    _ = try await feature.filteredResourcesList(
      .init(
        sorting: .nameAlphabetically,
        otpOnly: true,
        passkeys: .signableOnly(assertion)
      )
    )

    // passkeys of other accounts or websites are not listed, they cannot sign the request
    XCTAssertEqual(matched.value, assertion)
    XCTAssertEqual(result.value?.includedResourceIDs, [.mock_2])
    XCTAssertNil(result.value?.includedPasskeyResourceIDs)
    // a passkey request never lists TOTP resources
    XCTAssertEqual(result.value?.includedTypeSlugs, [.v5Passkey])
  }

  func test_filteredResourcesList_requestsNoResources_withoutSigningPasskeys() async throws {
    let result: UnsafeSendable<ResourcesDatabaseFilter> = .init()
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (input) async throws in
        result.value = input
        return .init()
      }
    )
    patch(
      \PasskeyCredentials.matching,
      with: always(Array<PasskeyCredentialDSV>())
    )

    let feature: ResourcesController = try testedInstance()

    _ = try await feature.filteredResourcesList(
      .init(
        sorting: .nameAlphabetically,
        passkeys: .signableOnly(
          .init(
            relyingPartyID: "webauthn.io",
            clientDataHash: Data(repeating: 0xCD, count: 32),
            allowedCredentialIDs: .init()
          )
        )
      )
    )

    XCTAssertEqual(result.value?.includedResourceIDs, Set<Resource.ID>())
  }

  func test_filteredResourcesList_listsOnlyPasskeysAbleToSign_forPasswordsWithPasskeys() async throws {
    let result: UnsafeSendable<ResourcesDatabaseFilter> = .init()
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (input) async throws in
        result.value = input
        return .testResources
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

    let feature: ResourcesController = try testedInstance()

    _ = try await feature.filteredResourcesList(
      .init(
        sorting: .nameAlphabetically,
        passkeys: .signableWithOtherResources(
          .init(
            relyingPartyID: "webauthn.io",
            clientDataHash: Data(repeating: 0xCD, count: 32),
            allowedCredentialIDs: .init()
          )
        )
      )
    )

    // passwords are listed as without a passkey sign in, passkeys are limited to the ones able to sign it
    XCTAssertNil(result.value?.includedResourceIDs)
    XCTAssertEqual(result.value?.includedPasskeyResourceIDs, [.mock_2])
  }

  func test_filteredResourcesList_doesNotLimitPasskeyResourceIDs_withoutPasskeySignIn() async throws {
    let result: UnsafeSendable<ResourcesDatabaseFilter> = .init()
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (input) async throws in
        result.value = input
        return .testResources
      }
    )

    let feature: ResourcesController = try testedInstance()

    _ = try await feature.filteredResourcesList(testFilter)

    XCTAssertNil(result.value?.includedPasskeyResourceIDs)
  }

  func test_filteredResourcesList_doesNotLimitResourceIDs_withoutPasskeySignIn() async throws {
    let result: UnsafeSendable<ResourcesDatabaseFilter> = .init()
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: { (input) async throws in
        result.value = input
        return .testResources
      }
    )

    let feature: ResourcesController = try testedInstance()

    _ = try await feature.filteredResourcesList(testFilter)

    XCTAssertNotNil(result.value)
    XCTAssertNil(result.value?.includedResourceIDs)
  }

  func test_listedTypes_listsOnlyTOTP_whenOTPOnlyAndPasskeysWithOtherResourcesAreSet() {
    XCTAssertEqual(
      ResourceSpecification.Slug.listedTypes(otpOnly: true, passkeys: .signableWithOtherResources(listedAssertion)),
      ResourceSpecification.Slug.allTOTPTypes
    )
  }

  func test_listedTypes_listsOnlyPasskeys_whenOTPOnlyAndOnlyPasskeysAreSet() {
    XCTAssertEqual(
      ResourceSpecification.Slug.listedTypes(otpOnly: true, passkeys: .signableOnly(listedAssertion)),
      [.v5Passkey]
    )
  }

  func test_listedTypes_listsAllTypes_withPasskeysWithOtherResources_outsideExtension() {
    // tests do not run in the extension, all types are listed there regardless of passkeys
    XCTAssertEqual(
      ResourceSpecification.Slug.listedTypes(otpOnly: false, passkeys: .signableWithOtherResources(listedAssertion)),
      Set<ResourceSpecification.Slug>()
    )
  }

  func test_filteredResourcesList_throws_onDatabaseError() async throws {
    patch(
      \ResourcesListFetchDatabaseOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    let feature: ResourcesController = try testedInstance()

    await XCTAssertError(
      matches: MockIssue.self
    ) {
      try await feature.filteredResourcesList(testFilter)
    }
  }

  func test_delete_triggersRefreshIfNeeded_whenDeletion_succeeds() async throws {
    let result: UnsafeSendable<Void> = .init()
    patch(
      \SessionData.refreshIfNeeded,
      with: { () async throws in
        result.value = Void()
      }
    )
    patch(
      \ResourceDeleteNetworkOperation.execute,
      with: always(Void())
    )

    let feature: ResourcesController = try testedInstance()

    try await feature.delete(.mock_1)

    XCTAssertNotNil(result.value)
  }

  func test_delete_refreshesSessionData_whenDeleteSucceeded() async throws {
    let result: UnsafeSendable<Void> = .init()
    patch(
      \SessionData.refreshIfNeeded,
      with: { () async throws in
        result.value = Void()
      }
    )
    patch(
      \ResourceDeleteNetworkOperation.execute,
      with: always(Void())
    )

    let feature: ResourcesController = try testedInstance()

    try await feature.delete(.mock_1)

    XCTAssertNotNil(result.value)
  }

  func test_delete_fails_whenDeleteFails() async throws {
    patch(
      \ResourceDeleteNetworkOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    let feature: ResourcesController = try testedInstance()

    do {
      try await feature.delete(.mock_1)
      XCTFail()
    }
    catch {
      // expected
    }
  }
}

private let testFilter: ResourcesFilter = .init(
  sorting: .nameAlphabetically,
  text: "test"
)

private let listedAssertion: PasskeyAssertionParameters = .init(
  relyingPartyID: "webauthn.io",
  clientDataHash: Data(repeating: 0xCD, count: 32),
  allowedCredentialIDs: .init()
)

private let testDatabaseFilter: ResourcesDatabaseFilter = .init(
  sorting: .nameAlphabetically,
  text: "test",
  name: "",
  url: "",
  excludedTypeSlugs: []
)
