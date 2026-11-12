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
import Session

public struct MFAView: ControlledView {

  public let controller: MFAViewController

  public init(controller: MFAViewController) {
    self.controller = controller
  }

  public var body: some View {
    VStack(spacing: 0) {
      with(\.currentProvider) { (provider: SessionMFAProvider) in
        switch provider {
        case .totp:
          if let totpController: TOTPViewController = self.controller.totpController {
            TOTPView(controller: totpController)
          }
        case .yubiKey:
          if let yubiKeyController: YubiKeyViewController = self.controller.yubiKeyController {
            YubiKeyView(controller: yubiKeyController)
          }
        case .duo:
          if let duoController: DUOAuthorizationViewController = self.controller.duoController {
            DUOAuthorizationView(controller: duoController)
          }
        case .webauthn:
          if let webauthnController: WebauthnAuthorizationViewController = self.controller.webauthnController {
            WebauthnAuthorizationView(controller: webauthnController)
          }
        case .unknown:
          // unsupported providers are filtered out by the controller,
          // unsupported MFA is presented using a dedicated screen
          EmptyView()
        }
      }

      // with a single provider switching is a no-op, don't offer it
      if self.controller.hasMultipleProviders {
        SecondaryButton(
          title: "mfa.provider.try.another",
          action: { await self.controller.nextProvider() }
        )
      }
    }
    .padding(.horizontal, 16)
    .navigationBarBackButtonHidden()
    // pending MFA blocks the whole session,
    // other tabs must not be reachable from the prompt
    .toolbar(.hidden, for: .tabBar)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        IconButton(
          iconName: .close,
          action: self.controller.close
        )
      }
    }
    .overlay {
      when(\.isLoading) {
        LoadingOverlay(
          loadingMessage: .localized(key: .loading),
          longLoadingMessage: .localized(key: .loadingLong),
          longLoadingDelay: 15.0
        )
      }
    }

  }
}
