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
import FeatureScopes
import SessionData
import TestExtensions
import XCTest

@testable import PassboltResources
@testable import Resources

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverUseImplicitlyUnwrappedOptionals
final class ResourceControllerTests: FeaturesTestCase {

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    register(
      { $0.usePassboltResourceController() },
      for: ResourceController.self
    )
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_1
      )
    )
    set(
      ResourceScope.self,
      context: .mock_1
    )
    patch(
      \SessionData.lastUpdate,
      with: Variable<Timestamp>(initial: 0).asAnyUpdatable()
    )
  }

  func test_state_providesDatabaseValue_initially() async throws {
    let expectedResult: Resource = .mock_1
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(expectedResult)
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertValue(
      equal: expectedResult
    ) {
      try await feature.state.value
    }
  }

  func test_state_isBroken_whenDatabaseFails() async throws {
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertError(
      matches: MockIssue.self
    ) {
      try await feature.state.value
    }
  }

  func test_state_isBroken_whenInitialResourceIsNotValid() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    // ensure invalid resource, it should have some meta or secret rquired
    resource.set(\.meta, nil)
    resource.set(\.secret, nil)
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertError(
      matches: InvalidResourceField.self
    ) {
      try await feature.state.value
    }
  }

  func test_state_updates_whenSessionDataUpdates() async throws {
    let updatesSource: Variable<Timestamp> = .init(initial: 0)
    patch(
      \SessionData.lastUpdate,
      with: updatesSource.asAnyUpdatable()
    )
    let expectedResult_0: Resource = {
      var resource: Resource = .mock_1
      resource.meta.name = "expectedResult_0"
      return resource
    }()
    let expectedResult_1: Resource = {
      var resource: Resource = .mock_1
      resource.meta.name = "expectedResult_1"
      return resource
    }()
    let expectedResult_2: Resource = {
      var resource: Resource = .mock_1
      resource.meta.name = "expectedResult_2"
      return resource
    }()
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: { _ in
        self.mockExecuted()
        switch self.mockExecutedCount {
        case 1:
          return expectedResult_0

        case 2:
          return expectedResult_1

        case 3:
          return expectedResult_2

        case _:
          // ends updates
          XCTFail("Updates should be ended")
          throw CancellationError()
        }
      }
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertValue(
      equal: expectedResult_0
    ) {
      try await feature.state.value
    }

    updatesSource.assign(1)
    await XCTAssertValue(
      equal: expectedResult_1
    ) {
      try await feature.state.value
    }

    updatesSource.assign(2)
    await XCTAssertValue(
      equal: expectedResult_2
    ) {
      try await feature.state.value
    }

    XCTAssertEqual(self.mockExecutedCount, 3)
  }

  func test_state_breaks_whenSessionDataUpdatesFail() async throws {
    let updatesSource: Variable<Timestamp> = .init(initial: 0)
    patch(
      \SessionData.lastUpdate,
      with: updatesSource.asAnyUpdatable()
    )
    let expectedResult: Resource = .mock_1
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: { _ in
        self.mockExecuted()
        switch self.mockExecutedCount {
        case 1:
          return expectedResult

        case _:
          // fail updates
          throw MockIssue.error()
        }
      }
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertValue(
      equal: expectedResult
    ) {
      try await feature.state.value
    }

    updatesSource.assign(1)
    await XCTAssertError(
      matches: MockIssue.self
    ) {
      try await feature.state.value
    }

    XCTAssertEqual(self.mockExecutedCount, 2)
  }

  func test_fetchSecretIfNeeded_failsWhenFetchingSecretFromNetworkFails() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.secret, nil)  // ensure no initial secret
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSecretFetchNetworkOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertError(
      matches: MockIssue.self
    ) {
      try await feature.fetchSecretIfNeeded(force: true)
    }
  }

  func test_fetchSecretIfNeeded_failsWhenDecryptingSecretFails() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.secret, nil)  // ensure no initial secret
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSecretFetchNetworkOperation.execute,
      with: always(.init(data: "encrypted_secret"))
    )
    patch(
      \SessionCryptography.decryptMessage,
      with: alwaysThrow(MockIssue.error())
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertError(
      matches: MockIssue.self
    ) {
      try await feature.fetchSecretIfNeeded(force: true)
    }
  }

  func test_fetchSecretIfNeeded_failsWhenSecretValidationFails() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.secret, nil)  // ensure no initial secret
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSecretFetchNetworkOperation.execute,
      with: always(.init(data: "encrypted_secret"))
    )
    patch(
      \SessionCryptography.decryptMessage,
      with: always("{\"secret\":\"invalid\"}")
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertError(
      matches: InvalidResourceField.self
    ) {
      try await feature.fetchSecretIfNeeded()
    }
  }

  func test_fetchSecretIfNeeded_fetchesSecretFromNetworkInitially() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.secret, nil)  // ensure no initial secret
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSecretFetchNetworkOperation.execute,
      with: always(.init(data: "encrypted_secret"))
    )
    patch(
      \SessionCryptography.decryptMessage,
      with: always("{\"password\":\"decrypted\"}")
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertValue(
      equal: ["password": "decrypted"]
    ) {
      try await feature.fetchSecretIfNeeded()
    }
  }

  func test_fetchSecretIfNeeded_doesNotFetchSecretFromNetworkWhenAvailable() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.secret, nil)  // ensure no initial secret
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSecretFetchNetworkOperation.execute,
      with: { _ in
        self.mockExecuted()
        return .init(data: "encrypted_secret")
      }
    )
    patch(
      \SessionCryptography.decryptMessage,
      with: always("{\"password\":\"decrypted\"}")
    )

    let feature: ResourceController = try self.testedInstance()

    _ = try await feature.fetchSecretIfNeeded(force: false)
    await XCTAssertValue(
      equal: ["password": "decrypted"]
    ) {
      try await feature.fetchSecretIfNeeded(force: false)
    }
    XCTAssertEqual(self.mockExecutedCount, 1)
  }

  func test_fetchSecretIfNeeded_decryptsAvailableSecretAgain() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.secret, nil)  // ensure no initial secret
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSecretFetchNetworkOperation.execute,
      with: always(.init(data: "encrypted_secret"))
    )
    patch(
      \SessionCryptography.decryptMessage,
      with: { _, _ in
        self.mockExecuted()
        return "{\"password\":\"decrypted\"}"
      }
    )

    let feature: ResourceController = try self.testedInstance()

    _ = try await feature.fetchSecretIfNeeded(force: false)
    _ = try await feature.fetchSecretIfNeeded(force: false)
    XCTAssertEqual(self.mockExecutedCount, 2)
  }

  func test_fetchSecretIfNeeded_throws_whenDecryptingAvailableSecretAgainFails() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.secret, nil)  // ensure no initial secret
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSecretFetchNetworkOperation.execute,
      with: always(.init(data: "encrypted_secret"))
    )
    patch(
      \SessionCryptography.decryptMessage,
      with: { _, _ in
        self.mockExecuted()
        // passphrase expired after the first decryption and authorization was not completed
        guard self.mockExecutedCount == 1
        else { throw MockIssue.error() }
        return "{\"password\":\"decrypted\"}"
      }
    )

    let feature: ResourceController = try self.testedInstance()

    _ = try await feature.fetchSecretIfNeeded(force: false)
    await XCTAssertError(
      matches: MockIssue.self
    ) {
      try await feature.fetchSecretIfNeeded(force: false)
    }
    // resource stays available after failure
    await XCTAssertValue(
      equal: true
    ) {
      try await feature.state.value.secretAvailable
    }
  }

  func test_fetchSecretIfNeeded_fetchesSecretFromNetworkAgain_whenSessionDataUpdates() async throws {
    let updatesSource: Variable<Timestamp> = .init(initial: 0)
    patch(
      \SessionData.lastUpdate,
      with: updatesSource.asAnyUpdatable()
    )
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.secret, nil)  // ensure no initial secret
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSecretFetchNetworkOperation.execute,
      with: { _ in
        self.mockExecuted()
        return .init(data: "encrypted_secret")
      }
    )
    patch(
      \SessionCryptography.decryptMessage,
      with: always("{\"password\":\"decrypted\"}")
    )

    let feature: ResourceController = try self.testedInstance()

    _ = try await feature.fetchSecretIfNeeded(force: false)
    updatesSource.assign(1)
    _ = try await feature.fetchSecretIfNeeded(force: false)
    XCTAssertEqual(self.mockExecutedCount, 2)
  }

  func test_fetchSecretIfNeeded_decryptsLatestFetchedSecret_afterForcedFetch() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.secret, nil)  // ensure no initial secret
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    let fetchCount: CriticalState<Int> = .init(0)
    patch(
      \ResourceSecretFetchNetworkOperation.execute,
      with: { _ in
        let count: Int = fetchCount.access { (count: inout Int) -> Int in
          count += 1
          return count
        }
        return .init(data: "encrypted_secret_\(count)")
      }
    )
    let decrypted: CriticalState<Array<ArmoredPGPMessage>> = .init(.init())
    patch(
      \SessionCryptography.decryptMessage,
      with: { (message: ArmoredPGPMessage, _: ArmoredPGPPublicKey?) async throws -> String in
        decrypted.access { $0.append(message) }
        return "{\"password\":\"decrypted\"}"
      }
    )

    let feature: ResourceController = try self.testedInstance()

    _ = try await feature.fetchSecretIfNeeded(force: false)
    _ = try await feature.fetchSecretIfNeeded(force: true)
    _ = try await feature.fetchSecretIfNeeded(force: false)
    XCTAssertEqual(decrypted.get().last, "encrypted_secret_2")
  }

  func test_fetchSecretIfNeeded_fetchesSecretFromNetworkWhenAvailableButForced() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.secret, ["password": "initial"])  // ensure any initial secret
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSecretFetchNetworkOperation.execute,
      with: { _ in
        self.mockExecuted()
        return .init(data: "encrypted_secret")
      }
    )
    patch(
      \SessionCryptography.decryptMessage,
      with: always("{\"password\":\"decrypted\"}")
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertValue(
      equal: ["password": "decrypted"]
    ) {
      try await feature.fetchSecretIfNeeded(force: true)
    }
    XCTAssertEqual(self.mockExecutedCount, 1)
  }

  func test_toggleFavorite_throws_whenNetworkRequestThrows_whenAddingFavorite() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.favoriteID, .none)
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceFavoriteAddNetworkOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertError(
      matches: MockIssue.self
    ) {
      try await feature.toggleFavorite()
    }
  }

  func test_toggleFavorite_throws_whenNetworkRequestThrows_whenRemovingFavorite() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.favoriteID, .mock_1)
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceFavoriteDeleteNetworkOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertError(
      matches: MockIssue.self
    ) {
      try await feature.toggleFavorite()
    }
  }

  func test_toggleFavorite_addsFavorite_whenAddingFavoriteSucceeds() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.favoriteID, .none)
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSetFavoriteDatabaseOperation.execute,
      with: always(Void())
    )
    patch(
      \ResourceFavoriteAddNetworkOperation.execute,
      with: always(.init(favoriteID: .mock_1))
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertNoError {
      try await feature.toggleFavorite()
    }
    await XCTAssertValue(
      equal: .mock_1
    ) {
      try await feature.state.value.favoriteID
    }
  }

  func test_toggleFavorite_removesFavorite_whenDeletingFavoriteSucceeds() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.favoriteID, .mock_1)
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceSetFavoriteDatabaseOperation.execute,
      with: always(Void())
    )
    patch(
      \ResourceFavoriteDeleteNetworkOperation.execute,
      with: always(Void())
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertNoError {
      try await feature.toggleFavorite()
    }
    await XCTAssertValue(
      equal: .none
    ) {
      try await feature.state.value.favoriteID
    }
  }

  func test_delete_fails_whenDeleteFails() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.favoriteID, .mock_1)
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceDeleteNetworkOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \SessionData.refreshIfNeeded,
      with: always(Void())
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertError(
      matches: MockIssue.self
    ) {
      try await feature.delete()
    }
  }

  func test_delete_succeeds_whenDeleteSucceeds() async throws {
    let resource: CriticalState<Resource> = .init(.mock_1)
    resource.set(\.favoriteID, .mock_1)
    patch(
      \ResourceDetailsFetchDatabaseOperation.execute,
      with: always(resource.get())
    )
    patch(
      \ResourceDeleteNetworkOperation.execute,
      with: always(Void())
    )
    patch(
      \SessionData.refreshIfNeeded,
      with: always(Void())
    )

    let feature: ResourceController = try self.testedInstance()

    await XCTAssertNoError {
      try await feature.delete()
    }
  }
}
