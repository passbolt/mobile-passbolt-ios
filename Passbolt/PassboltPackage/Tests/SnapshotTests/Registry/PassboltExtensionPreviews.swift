//
// Passbolt - Open source password manager for teams
// Copyright (c) 2026 Passbolt SA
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

import SnapshotTestsSupport
import SwiftUI

@testable import PassboltExtension

/// Previews from `PassboltExtension` enrolled in snapshot testing.
///
/// Coverage is opt-in: a preview is covered only once named here, and naming the type means
/// renaming or deleting one is a compile error rather than a vanishing test.
///
/// Main-actor isolated because `SnapshotPreview` stores a non-`Sendable` `@MainActor` view builder.
@MainActor
internal enum PassboltExtensionPreviews {

  private static let module: String = "PassboltExtension"

  /// Screen-level previews, four images each. Each is DI-bound and loads its content through
  /// `ViewStateSource`'s reactive pipeline, so built directly from its own `async`
  /// `makeSnapshotPreview()` rather than through `.of(_:)` — see `SnapshotPreview.view`'s doc for
  /// why a `.task`-based load isn't safe to snapshot otherwise.
  ///
  /// Their `previews` present the screen in a `.sheet`, which snapshots cannot see, so every
  /// `makeSnapshotPreview()` renders the screen directly.
  internal static var all: Array<SnapshotPreview> {
    [
      .init(
        module: module,
        name: "AccountSelection",
        layout: .device,
        view: { AnyView(await AccountSelectionView_Previews.makeSnapshotPreview()) }
      ),
      .init(
        module: module,
        name: "Authorization",
        layout: .device,
        view: { AnyView(await AuthorizationView_Previews.makeSnapshotPreview()) }
      ),
      .init(
        module: module,
        name: "ExtensionSetupCompleted",
        layout: .device,
        view: { AnyView(await ExtensionSetupCompletedView_Previews.makeSnapshotPreview()) }
      ),
      .init(
        module: module,
        name: "NoAccounts",
        layout: .device,
        view: { AnyView(await NoAccountsView_Previews.makeSnapshotPreview()) }
      ),
    ]
  }
}
