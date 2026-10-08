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

@MainActor
final internal class HomeFilterPersistenceTests: UITestCase {

  private static let persistedFilters: Array<HomeFilter> = [
    .allItems,
    .favorites,
    .recentlyModified,
    .sharedWithMe,
    .ownedByMe,
    .expiry,
    .folders,
    .tags,
    .groups,
  ]

  /// https://passbolt.testrail.io/index.php?/cases/view/2631
  func test_asAMobileUserISeeTheLatestUsedFilterOnTheHomePageWhenILogIn() async throws {
    let account: MockAccount = .automation
    let latestUsedFilter: HomeFilter = .favorites

    await executeSteps {
      Group("No fixed default filter is chosen") {
        SelectLatestUsedAsDefaultFilter()
      }

      Group("Use a filter other than the one the home screen opens with") {
        SelectFilter(latestUsedFilter)
        VerifyActiveFilter(latestUsedFilter)
      }

      Group("Open the application again") {
        RestartApplication()
        On(LoginScreen.self, timeout: .networkCall) { _ in
          // The passphrase is not stored, so a cold start opens on the sign in screen
        }
        Login(account: account)
        On(HomeScreen.self, timeout: .networkCall) { _ in
          // Successful authorization opens the home screen
        }
      }

      VerifyActiveFilter(latestUsedFilter)
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/2632
  func test_asALoggedInMobileUserISeeTheActiveFilterAfterComingBackToTheApplication() async throws {
    let account: MockAccount = .automation

    addTeardownBlock { @MainActor [weak self] in
      await self?.executeSteps("Restore the default authentication setting") {
        RestartApplication()
        On(LoginScreen.self, timeout: .networkCall) { _ in
          // The passphrase is not stored, so a cold start opens on the sign in screen
        }
        Login(account: .automation)
        On(HomeScreen.self, timeout: .networkCall) { _ in
          // Successful authorization opens the home screen
        }
        SetRequireAuthOnEveryEntry(enabled: false)
      }
    }

    await executeSteps {
      Group("Require authentication on every entry") {
        // Without it the passphrase wipe is deferred by a minute after entering the background, and
        // coming back would not ask for it - the scenario needs the sign in step to actually happen.
        SetRequireAuthOnEveryEntry(enabled: true)
      }

      for filter: HomeFilter in Self.persistedFilters {
        Group("\(filter.title) is still applied after losing focus") {
          SelectFilter(filter)
          VerifyActiveFilter(filter)
          SendToBackgroundAndReturn()
          On(LoginScreen.self, timeout: .networkCall) { _ in
            // The passphrase was wiped on entering the background, so returning asks for it again
          }
          Login(account: account)
          On(HomeScreen.self, timeout: .networkCall) { _ in
            // Successful authorization opens the home screen
          }
          VerifyActiveFilter(filter)
        }
      }
    }
  }

  /// https://passbolt.testrail.io/index.php?/cases/view/2633
  func test_asALoggedInMobileUserISeeTheActiveFilterAfterVisitingTheSettingsPage() async throws {
    await executeSteps {
      for filter: HomeFilter in Self.persistedFilters {
        Group("\(filter.title) is still applied after a visit to the settings page") {
          SelectFilter(filter)
          VerifyActiveFilter(filter)
          OpenSettingsTab()
          On(SettingsScreen.self) { _ in
            // Nothing to do here, the settings page only has to be visited
          }
          OpenHomeTab()
          VerifyActiveFilter(filter)
        }
      }
    }
  }
}
