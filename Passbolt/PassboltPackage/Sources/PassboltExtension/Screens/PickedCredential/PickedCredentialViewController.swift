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

import Display
import FeatureScopes
import Resources
import SharedUIComponents

internal final class PickedCredentialViewController: ViewController {

  private let context: Context
  private let features: Features
  private let autofillContext: AutofillExtensionContext
  // view re-creation must not complete twice
  private var activated: Bool = false

  internal init(
    context: Context,
    features: Features
  ) throws {
    try features.ensureScope(SessionScope.self)
    self.context = context
    self.features = features.takeOwned()
    self.autofillContext = features.instance()
  }
}

extension PickedCredentialViewController {

  internal typealias Context = Resource.ID
}

extension PickedCredentialViewController {

  internal final func activate() async {
    guard !self.activated else { return }
    self.activated = true
    do {
      let resourceFeatures: Features = try self.features.branch(
        scope: ResourceScope.self,
        context: self.context
      )
      let resourceController: ResourceController = try resourceFeatures.instance()
      try await resourceController.fetchSecretIfNeeded(force: true)
      let resource: Resource = try await resourceController.state.value
      try self.autofillContext.complete(with: resource, using: resourceFeatures)
    }
    catch is CancellationError {
      // extension closed by the user, the system cancels the request
      self.activated = false
    }
    catch {
      // e.g. resource deleted or access revoked since the identity store was updated
      SnackBarMessageEvent.send(.error(error))
      error.logged()
      await consumingErrors {
        let navigationToHome: NavigationToHome = try await self.features.instance()
        try await navigationToHome.perform(
          context: self.features.context(of: SessionScope.self)
        )
      }
    }
  }

  internal final func closeExtension() {
    self.autofillContext.cancelAndCloseExtension()
  }
}
