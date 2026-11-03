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

import AuthenticationServices
import Features

import struct Foundation.Data

// MARK: - Interface

/// Access to the system credential identity store,
/// the source of autofill suggestions shown without launching the extension.
public struct OSCredentialIdentityStore: Sendable {

  /// Replaces all identities in the store with given identities.
  public var replaceIdentities: @Sendable (Array<CredentialIdentity>) async -> Void
  /// Removes all identities from the store.
  public var removeAllIdentities: @Sendable () async -> Void
}

extension OSCredentialIdentityStore {

  /// Identity suggested by the system autofill, it holds no secrets.
  public enum CredentialIdentity: Equatable, Sendable {

    /// One-time code (TOTP)
    /// - Parameters:
    ///   - domain: Domain the code is suggested for.
    ///   - label: Label visible in the suggestion.
    ///   - recordIdentifier: Identifier passed back to the extension when the suggestion is selected.
    case oneTimeCode(
      domain: String,
      label: String,
      recordIdentifier: String
    )
    /// Passkey (WebAuthn credential)
    /// - Parameters:
    ///   - relyingPartyID: Relying party the passkey is suggested for.
    ///   - userName: User name visible in the suggestion.
    ///   - credentialID: WebAuthn credential ID.
    ///   - userHandle: WebAuthn user handle.
    ///   - recordIdentifier: Identifier passed back to the extension when the suggestion is selected.
    case passkey(
      relyingPartyID: String,
      userName: String,
      credentialID: Data,
      userHandle: Data,
      recordIdentifier: String
    )
  }
}

extension OSPreferences.Key {

  /// Local ID of the account whose identities are currently in the store.
  public static var autofillIdentitiesOwner: Self { "autofillIdentitiesOwner" }
}

extension OSCredentialIdentityStore: StaticFeature {

  #if DEBUG
  nonisolated public static var placeholder: Self {
    Self(
      replaceIdentities: unimplemented1(),
      removeAllIdentities: unimplemented0()
    )
  }
  #endif
}

// MARK: - Implementation

extension OSCredentialIdentityStore {

  fileprivate static var live: Self {

    // last scheduled store operation, operations run one after another in call order
    // so that a remove issued after a replace always wins
    let lastOperation: CriticalState<Task<Void, Never>?> = .init(.none)

    @Sendable func serialized(
      _ operation: @escaping @Sendable () async -> Void
    ) async {
      let scheduled: Task<Void, Never> = lastOperation.access { (last: inout Task<Void, Never>?) -> Task<Void, Never> in
        let previous: Task<Void, Never>? = last
        let next: Task<Void, Never> = .init {
          await previous?.value
          await operation()
        }
        last = next
        return next
      }
      await scheduled.value
    }

    @Sendable func storeEnabled() async -> Bool {
      await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
        ASCredentialIdentityStore.shared.getState { (state: ASCredentialIdentityStoreState) in
          continuation.resume(returning: state.isEnabled)
        }
      }
    }

    @Sendable func storeIdentity(
      for identity: CredentialIdentity
    ) -> (any ASCredentialIdentity)? {
      switch identity {
      case .oneTimeCode(let domain, let label, let recordIdentifier):
        guard #available(iOS 18.0, *)
        else { return .none }
        return ASOneTimeCodeCredentialIdentity(
          serviceIdentifier: ASCredentialServiceIdentifier(
            identifier: domain,
            type: .domain
          ),
          label: label,
          recordIdentifier: recordIdentifier
        )

      case .passkey(let relyingPartyID, let userName, let credentialID, let userHandle, let recordIdentifier):
        return ASPasskeyCredentialIdentity(
          relyingPartyIdentifier: relyingPartyID,
          userName: userName,
          credentialID: credentialID,
          userHandle: userHandle,
          recordIdentifier: recordIdentifier
        )
      }
    }

    @Sendable func replaceIdentities(
      _ identities: Array<CredentialIdentity>
    ) async {
      guard await storeEnabled()
      else { return }

      let storeIdentities: Array<any ASCredentialIdentity> = identities.compactMap(storeIdentity(for:))

      await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        ASCredentialIdentityStore.shared.replaceCredentialIdentities(storeIdentities) {
          (success: Bool, _: Error?) in
          if !success {
            Diagnostics.logger.info("Failed to replace autofill credential identities.")
          }
          continuation.resume()
        }
      }
    }

    @Sendable func removeAllIdentities() async {
      guard await storeEnabled()
      else { return }

      await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        ASCredentialIdentityStore.shared.removeAllCredentialIdentities { (success: Bool, _: Error?) in
          if !success {
            Diagnostics.logger.info("Failed to remove autofill credential identities.")
          }
          continuation.resume()
        }
      }
    }

    return Self(
      replaceIdentities: { (identities: Array<CredentialIdentity>) in
        await serialized { await replaceIdentities(identities) }
      },
      removeAllIdentities: {
        await serialized { await removeAllIdentities() }
      }
    )
  }
}

extension FeaturesRegistry {

  internal mutating func useOSCredentialIdentityStore() {
    self.use(
      OSCredentialIdentityStore.live
    )
  }
}
