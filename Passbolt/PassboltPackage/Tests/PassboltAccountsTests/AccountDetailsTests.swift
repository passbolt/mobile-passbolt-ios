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

import TestExtensions

@testable import PassboltAccounts

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverUseImplicitlyUnwrappedOptionals
final class AccountDetailsTests: FeaturesTestCase {

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    set(
      AccountScope.self,
      context: .mock_ada
    )
    register(
      { $0.usePassboltAccountDetails() },
      for: AccountDetails.self
    )
  }

  func test_avatarImage_returnsNone_whenLoadingProfileFails() async {
    patch(
      \AccountProfileStorage.loadAccountProfile,
      with: alwaysThrow(MockIssue.error())
    )

    await withInstance(returns: .none) { (feature: AccountDetails) in
      try await feature.avatarImage()
    }
  }

  func test_avatarImage_returnsNone_whenMediaDownloadFails() async {
    patch(
      \AccountProfileStorage.loadAccountProfile,
      with: always(.mock_ada)
    )
    patch(
      \MediaDownloadNetworkOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    await withInstance(returns: .none) { (feature: AccountDetails) in
      try await feature.avatarImage()
    }
  }

  func test_avatarImage_returnsData_whenMediaDownloadSucceeds() async {
    patch(
      \AccountProfileStorage.loadAccountProfile,
      with: always(.mock_ada)
    )
    patch(
      \MediaDownloadNetworkOperation.execute,
      with: always(Data([0x65, 0x66]))
    )

    await withInstance(returns: Data([0x65, 0x66])) { (feature: AccountDetails) in
      try await feature.avatarImage()
    }
  }

  func test_isPassphraseStored_returnsTrue_whenAccountDataStoresPassphrase() async {
    patch(
      \AccountPassphraseStorage.isAccountPassphraseStored,
      with: always(true)
    )

    await withInstance(returns: true) { (feature: AccountDetails) in
      feature.isPassphraseStored()
    }
  }

  func test_isPassphraseStored_returnsFalse_whenAccountDataDoesNotStirePassphrase() async {
    patch(
      \AccountPassphraseStorage.isAccountPassphraseStored,
      with: always(false)
    )

    await withInstance(returns: false) { (feature: AccountDetails) in
      feature.isPassphraseStored()
    }
  }

  func test_keyDetails_fails_whenFetchingDataFails() async {
    patch(
      \UserDetailsFetchNetworkOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    await withInstance(throws: MockIssue.self) { (feature: AccountDetails) in
      try await feature.keyDetails()
    }
  }

  func test_keyDetails_succeeds_whenFetchingDataSucceeds() async {
    patch(
      \UserDetailsFetchNetworkOperation.execute,
      with: always(.mock_ada_matchingAccount)
    )
    patch(
      \PGP.verifyPublicKeyFingerprint,
      with: { _, _ in .success(true) }
    )

    await withInstance(returns: .mock_ada_matchingAccount) { (feature: AccountDetails) in
      try await feature.keyDetails()
    }
  }

  func test_keyDetails_verifiesServerKey_againstAccountFingerprint() async throws {
    patch(
      \UserDetailsFetchNetworkOperation.execute,
      with: always(.mock_ada_matchingAccount)
    )
    let verified: CriticalState<(ArmoredPGPPublicKey, Fingerprint)?> = .init(.none)
    patch(
      \PGP.verifyPublicKeyFingerprint,
      with: { (publicKey: ArmoredPGPPublicKey, fingerprint: Fingerprint) -> Result<Bool, Error> in
        verified.set((publicKey, fingerprint))
        return .success(true)
      }
    )

    let feature: AccountDetails = try self.testedInstance()
    _ = try await feature.keyDetails()

    XCTAssertEqual(verified.get()?.0, PGPKeyDetails.mock_ada_matchingAccount.publicKey)
    XCTAssertEqual(verified.get()?.1, Account.mock_ada.fingerprint)
  }

  func test_keyDetails_succeeds_whenFingerprintFieldDiffersOnlyInCase() async {
    patch(
      \UserDetailsFetchNetworkOperation.execute,
      with: always(.mock_ada_lowercasedFingerprintField)
    )
    patch(
      \PGP.verifyPublicKeyFingerprint,
      with: { _, _ in .success(true) }
    )

    await withInstance(returns: .mock_ada_lowercasedFingerprintField) { (feature: AccountDetails) in
      try await feature.keyDetails()
    }
  }

  func test_keyDetails_throws_whenServerKeyDoesNotMatchAccountFingerprint() async {
    patch(
      \UserDetailsFetchNetworkOperation.execute,
      with: always(.mock_ada_matchingAccount)
    )
    patch(
      \PGP.verifyPublicKeyFingerprint,
      with: { _, _ in .success(false) }
    )

    await withInstance(throws: InvalidUserPublicKey.self) { (feature: AccountDetails) in
      try await feature.keyDetails()
    }
  }

  func test_keyDetails_throws_whenFingerprintFieldDoesNotMatchAccountFingerprint() async {
    // the key itself matches, only the displayed fingerprint field differs
    patch(
      \UserDetailsFetchNetworkOperation.execute,
      with: always(.mock_ada_otherFingerprintField)
    )
    patch(
      \PGP.verifyPublicKeyFingerprint,
      with: { _, _ in .success(true) }
    )

    await withInstance(throws: InvalidUserPublicKey.self) { (feature: AccountDetails) in
      try await feature.keyDetails()
    }
  }

  func test_profile_fails_whenLoadingProfileDataFails() async {
    patch(
      \AccountProfileStorage.loadAccountProfile,
      with: alwaysThrow(MockIssue.error())
    )

    await withInstance(throws: MockIssue.self) { (feature: AccountDetails) in
      try feature.profile()
    }
  }

  func test_profile_loadsStoredProfile() async {
    patch(
      \AccountProfileStorage.loadAccountProfile,
      with: always(.mock_ada)
    )

    await withInstance(returns: .mock_ada) { (feature: AccountDetails) in
      try feature.profile()
    }
  }

  func test_updateProfile_throws_whenFetchingDataFails() async {
    patch(
      \AccountProfileStorage.loadAccountProfile,
      with: alwaysThrow(MockIssue.error())
    )

    await withInstance(throws: MockIssue.self) { (feature: AccountDetails) in
      try await feature.updateProfile()
    }
  }

  func test_updateProfile_throws_whenFetchingProfileUpdateFails() async {
    patch(
      \AccountProfileStorage.loadAccountProfile,
      with: always(.mock_ada)
    )
    patch(
      \UserDetailsFetchNetworkOperation.execute,
      with: alwaysThrow(MockIssue.error())
    )

    await withInstance(throws: MockIssue.self) { (feature: AccountDetails) in
      try await feature.updateProfile()
    }
  }

  func test_updateProfile_throws_whenStoringProfileUpdateFails() async {
    patch(
      \AccountProfileStorage.loadAccountProfile,
      with: always(.mock_ada)
    )
    patch(
      \UserDetailsFetchNetworkOperation.execute,
      with: always(.mock_ada)
    )
    patch(
      \AccountProfileStorage.updateAccountProfile,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \AccountProfileStorage.updateAccountProfile,
      with: alwaysThrow(MockIssue.error())
    )

    await withInstance(throws: MockIssue.self) { (feature: AccountDetails) in
      try await feature.updateProfile()
    }
  }

  func test_updateProfile_succeeds_whenStoringProfileUpdateSucceeds() async {
    patch(
      \AccountProfileStorage.loadAccountProfile,
      with: always(.mock_ada)
    )
    patch(
      \UserDetailsFetchNetworkOperation.execute,
      with: always(.mock_ada)
    )
    patch(
      \AccountProfileStorage.updateAccountProfile,
      with: alwaysThrow(MockIssue.error())
    )
    patch(
      \AccountProfileStorage.updateAccountProfile,
      with: always(Void())
    )

    await withInstance { (feature: AccountDetails) in
      try await feature.updateProfile()
    }
  }
}

// swift-format-ignore: AlwaysUseLowerCamelCase
extension PGPKeyDetails {

  /// Key details with the fingerprint of `Account.mock_ada`.
  fileprivate static let mock_ada_matchingAccount: Self = .init(
    publicKey: PGPKeyDetails.mock_ada.publicKey,
    userID: PGPKeyDetails.mock_ada.userID,
    fingerprint: Account.mock_ada.fingerprint,
    length: PGPKeyDetails.mock_ada.length,
    algorithm: PGPKeyDetails.mock_ada.algorithm,
    created: PGPKeyDetails.mock_ada.created,
    expires: PGPKeyDetails.mock_ada.expires
  )

  /// Key details with the fingerprint of `Account.mock_ada` in lowercase.
  fileprivate static let mock_ada_lowercasedFingerprintField: Self = .init(
    publicKey: PGPKeyDetails.mock_ada.publicKey,
    userID: PGPKeyDetails.mock_ada.userID,
    fingerprint: .init(rawValue: Account.mock_ada.fingerprint.rawValue.lowercased()),
    length: PGPKeyDetails.mock_ada.length,
    algorithm: PGPKeyDetails.mock_ada.algorithm,
    created: PGPKeyDetails.mock_ada.created,
    expires: PGPKeyDetails.mock_ada.expires
  )

  /// Key details with a fingerprint field different from `Account.mock_ada`.
  fileprivate static let mock_ada_otherFingerprintField: Self = .init(
    publicKey: PGPKeyDetails.mock_ada.publicKey,
    userID: PGPKeyDetails.mock_ada.userID,
    fingerprint: "OTHER_FINGERPRINT",
    length: PGPKeyDetails.mock_ada.length,
    algorithm: PGPKeyDetails.mock_ada.algorithm,
    created: PGPKeyDetails.mock_ada.created,
    expires: PGPKeyDetails.mock_ada.expires
  )
}

// swift-format-ignore: AlwaysUseLowerCamelCase
extension UserDTO {

  fileprivate static let mock_ada_matchingAccount: Self = {
    var user: UserDTO = .mock_ada
    user.key = .mock_ada_matchingAccount
    return user
  }()

  fileprivate static let mock_ada_lowercasedFingerprintField: Self = {
    var user: UserDTO = .mock_ada
    user.key = .mock_ada_lowercasedFingerprintField
    return user
  }()

  fileprivate static let mock_ada_otherFingerprintField: Self = {
    var user: UserDTO = .mock_ada
    user.key = .mock_ada_otherFingerprintField
    return user
  }()
}
