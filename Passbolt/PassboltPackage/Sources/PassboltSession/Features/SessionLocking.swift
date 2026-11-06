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
import Features
import OSFeatures
import SessionData

// MARK: - Interface

internal struct SessionLocking {

  internal var ensureLocking: @Sendable (Account) -> Void
}

extension SessionLocking: LoadableFeature {

  #if DEBUG
  internal nonisolated static var placeholder: Self {
    Self(
      ensureLocking: unimplemented1()
    )
  }
  #endif
}

extension SessionLocking {

  private struct LockingTask {

    fileprivate let account: Account
    fileprivate let task: Task<Void, Never>
  }

  @MainActor fileprivate static func load(
    features: Features
  ) throws -> Self {
    let appLifecycle: ApplicationLifecycle = features.instance()
    let sessionState: SessionState = try features.instance()
    let osTime: OSTime = features.instance()

    // Currently hardcoded to 60s, but could be made configurable if needed
    let passphraseWipeDelaySeconds: Seconds = 60

    let lockingTask: CriticalState<LockingTask?> = .init(.none)
    let deferredTask: CriticalState<Task<Void, Never>?> = .init(.none)

    @Sendable nonisolated func ensureLocking(
      for account: Account
    ) {
      lockingTask.access { (currentTask: inout LockingTask?) in
        guard currentTask?.account != account else { return }
        currentTask?.task.cancel()

        currentTask = .init(
          account: account,
          task: .detached { @Sendable @SessionActor in
            Diagnostics.logger.info("Session auto locking enabled!")
            defer {
              deferredTask.access { task in
                task?.cancel()
                task = .none
              }
            }
            do {
              // account scope - readable without the session configuration (i.e. offline)
              let wipeSetting: PassphraseWipeOnBackgroundSetting?
              do {
                wipeSetting =
                  try await features
                  .branch(scope: AccountScope.self, context: account)
                  .instance(of: PassphraseWipeOnBackgroundSetting.self)
              }
              catch {
                error.logged()
                wipeSetting = .none  // setting stays unknown
              }

              // last successfully read value, `.none` while unknown
              var wipePassphraseOnBackground: Bool? = .none

              /// Keeps the last known value when the setting can not be read.
              func refreshWipePassphraseOnBackground() {
                guard let wipeSetting: PassphraseWipeOnBackgroundSetting
                else { return }  // unavailable, the setting stays unknown
                do {
                  wipePassphraseOnBackground = try wipeSetting.read()
                }
                catch {
                  error.logged()
                }
              }

              // `didEnterBackground` may come without a preceding `willResignActive`
              refreshWipePassphraseOnBackground()

              var backgroundEnteredAt: MonotonicTimestamp? = .none
              // The setting is kept in the keychain using `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`,
              // so it can be read only while the device is unlocked. The last successfully read value is
              // cached and refreshed on `willResignActive`, which always precedes `didEnterBackground`
              // and still happens before the device can lock.

              for try await update in appLifecycle.lifecycle {
                Diagnostics.logger.info("Application transition: \(update.rawValue)")

                // Check if account changed
                guard sessionState.account() == account
                else {
                  deferredTask.access { task in
                    task?.cancel()
                    task = .none
                  }
                  continue
                }  // account has changed
                switch (sessionState.pendingAuthorization(), update) {
                case (.none, .willResignActive):
                  // `willResignActive` always precedes `didEnterBackground` and still happens
                  // while the device is unlocked, so it is the last chance to read the setting
                  // from the keychain.
                  refreshWipePassphraseOnBackground()

                case (.none, .didEnterBackground):
                  backgroundEnteredAt = osTime.monotonicTimestamp()
                  if case .none = wipePassphraseOnBackground {
                    refreshWipePassphraseOnBackground()
                  }  // else - already known
                  // fail closed - an unknown setting is treated as enabled
                  if wipePassphraseOnBackground ?? true {
                    // forced - the setting asks for the cache to be gone as soon as the
                    // application is in background, so running tasks must not postpone it
                    sessionState.passphraseWipe(true)
                  }
                  else {
                    Diagnostics.logger.info("Deferring passphrase wipe...")
                    deferredTask.access { task in
                      task?.cancel()
                      task = Task.detached {
                        do {
                          try await osTime.waitFor(passphraseWipeDelaySeconds)
                        }
                        catch is CancellationError {
                          // NOP - just cancelled
                        }
                        catch {
                          Diagnostics.logger.warning("Deferred passphrase wipe timer interrupted: \(error)")
                        }
                        guard !Task.isCancelled, await sessionState.account() == account else { return }
                        // forced - the grace period already passed, postponing the wipe until
                        // running tasks finish would keep the passphrase cached indefinitely
                        await sessionState.passphraseWipe(true)
                      }
                    }
                  }

                case (.none, .willEnterForeground):
                  deferredTask.access { task in
                    task?.cancel()
                    task = .none
                  }
                  if let enteredBackgroundAt: MonotonicTimestamp = backgroundEnteredAt,
                    osTime.monotonicTimestamp().elapsed(since: enteredBackgroundAt)
                      >= passphraseWipeDelaySeconds
                  {
                    Diagnostics.logger
                      .info("Background time exceeded passphrase wipe delay, wiping passphrase cache...")
                    // forced - same reason as the deferred wipe above, the grace period passed
                    sessionState.passphraseWipe(true)
                  }  // else - still within the grace period, keep the cache
                  backgroundEnteredAt = .none
                  try sessionState.requestAuthorizationIfNeeded(.passphrase(account))
                case _:
                  break  // ignore
                }
              }
            }
            catch is Cancelled {
              // NOP - just cancelled
            }
            catch {
              error.logged(
                info: .message("Session locking broken!")
              )
            }
          }
        )
      }
    }

    return Self(
      ensureLocking: ensureLocking(for:)
    )
  }
}

extension FeaturesRegistry {

  internal mutating func usePassboltSessionLocking() {
    self.use(
      .lazyLoaded(
        SessionLocking.self,
        load: SessionLocking
          .load(features:)
      )
    )
  }
}
