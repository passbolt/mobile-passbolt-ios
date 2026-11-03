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
import SharedUIComponents

@MainActor
internal final class Window {

  private let window: UIWindow
  private let features: Features
  private let navigationStateRegistry: NavigationStateRegistry
  private var screenStateDispositionTask: Task<Void, Error>?

  private lazy var maskView: UIView = {
    let hostedController: UIHostingController<SplashView> = .init(rootView: .init())
    return hostedController.view
  }()
  private var screenStateAccount: Account?

  internal init(
    in scene: UIWindowScene,
    using lazyController: @escaping () -> WindowController,
    with features: Features
  ) throws {
    self.window = UIWindow(windowScene: scene)
    self.features = features
    let rootNavigation: RootNavigation = try features.instance()
    self.navigationStateRegistry = try features.instance()

    // Use a single permanent root view that observes RootNavigationState
    self.window.rootViewController = UIHostingController(
      rootView: RootView(rootState: rootNavigation.state) { SplashView() }
    )
    self.screenStateAccount = .none
    setupSnackBarMessages(within: self.window)
    self.screenStateDispositionTask = .init { @MainActor [self] in
      let controller: WindowController = lazyController()
      let navigationRestoration: NavigationRestoration = try features.instance()
      let navigationToSplashScreen: NavigationToSplashScreen = try self.features
        .instance()
      try await navigationToSplashScreen.perform(
        context: controller.initialAccount()
      )

      for try await disposition in controller.screenStateDispositionSequence() {
        switch disposition {
        // Use last state for same session after authorization.
        case .useAuthorizedScreenState(let account):
          self.screenStateAccount = account

          // restores only state saved for the same account,
          // other account starts from splash
          let restored: Bool = try await navigationRestoration.restore(account)
          if !restored {
            let navigationToSplashScreen: NavigationToSplashScreen =
              try self.features.instance()
            try await navigationToSplashScreen.perform(context: account)
          }
        // Go to initial screen state (through Splash)
        // which will be one of:
        // - welcome (no accounts)
        // - home (for authorized)
        // - account selection (for unauthorized)
        case .useInitialScreenState:
          // session closed, saved state can't be used anymore
          navigationRestoration.discard()
          let navigationToSplashScreen: NavigationToSplashScreen =
            try self.features.instance()
          try await navigationToSplashScreen.perform(context: .none)

        // Prompt user with authorization screen if it is not already displayed.
        case .requestPassphrase(let account, _):
          guard
            !self.isAuthorizationDisplayed
          else { return }
          try await navigationRestoration.saveCurrent(account)
          self.screenStateAccount = account

          let navigationToAccountSelection: NavigationToAccountSelection =
            try self.features.instance()
          try await navigationToAccountSelection.perform(
            context: .init(isSignIn: true)
          )

          let navigationToAuthorization: NavigationToAuthorization =
            try self.features.instance()
          try await navigationToAuthorization.perform(
            animated: false,
            context: account
          )

        // Prompt user with mfa screen if it is not already displayed.
        case .requestMFA(let account, let providers):
          guard
            !self.isMFAPromptDisplayed
          else { return }

          self.screenStateAccount = account

          // errors are consumed here on purpose, throwing out of this loop
          // ends the task and stops handling any further screen state
          await self.features.navigateToMFAAuthorizationCatching(providers: providers)
        }
      }
    }
  }
}

extension Window {

  internal var isActive: Bool {
    get { window.isKeyWindow }
    set {
      switch newValue {
      case true:
        maskView.removeFromSuperview()
        window.makeKeyAndVisible()

      case false:
        maskView.frame = window.bounds
        window.addSubview(maskView)
        window.resignKey()
      }
    }
  }
}

extension Window {

  private var isAuthorizationDisplayed: Bool {
    guard let navigationState: NavigationState = navigationStateRegistry.activeState()
    else { return false }
    return navigationState.exists(with: NavigationToAuthorizationDestination.identifier)
      || navigationState.exists(with: NavigationToTransferSignInDestination.identifier)
  }

  private var isMFAPromptDisplayed: Bool {
    guard let navigationState: NavigationState = navigationStateRegistry.activeState()
    else { return false }
    return navigationState.exists(with: NavigationToMFADestination.identifier)
      || navigationState.exists(with: NavigationToUnsupportedMFADestination.identifier)
  }
}
