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

/// Logo of the extension launch screen covered with the loading overlay,
/// shown while a request is completed without user interaction.
internal struct AutofillLoadingView: View {

  /// None when the operation in progress must not be interrupted.
  private let close: (@MainActor () -> Void)?

  internal init(
    close: (@MainActor () -> Void)?
  ) {
    self.close = close
  }

  internal var body: some View {
    ZStack {
      Image(named: .passboltLogo)
    }
    .ignoresSafeArea()
    .frame(
      maxWidth: .infinity,
      maxHeight: .infinity
    )
    .backgroundColor(.passboltBackground)
    .overlay {
      LoadingOverlay(
        loadingMessage: .localized(key: .loading),
        longLoadingMessage: .localized(key: .loadingLong),
        longLoadingDelay: 5.0
      )
      .ignoresSafeArea()
    }
    .overlay(alignment: .topTrailing) {
      if let close: @MainActor () -> Void = self.close {
        self.closeButton(close)
      }  // else nothing to close
    }
    .accessibilityIdentifier("autofill.loading.view")
  }

  @ViewBuilder private func closeButton(
    _ close: @escaping @MainActor () -> Void
  ) -> some View {
    AsyncButton(
      action: {
        close()
      },
      label: {
        Image(named: .close)
          .renderingMode(.template)
          .foregroundStyle(Color.passboltPrimaryText)
          .padding(.trailing, 24)
          .padding(.top, 24)
      }
    )
    .accessibilityIdentifier("autofill.loading.close.button")
  }
}
