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

internal struct PasskeyRegistrationView: ControlledView {

  internal let controller: PasskeyRegistrationViewController

  internal init(
    controller: PasskeyRegistrationViewController
  ) {
    self.controller = controller
  }

  internal var body: some View {
    WithViewState(from: self.controller) { (state: PasskeyRegistrationViewController.ViewState) in
      switch state.phase {
      case .registering:
        AutofillLoadingView(
          close: self.controller.close
        )

      case .saving:
        AutofillLoadingView(
          close: .none
        )

      case .unavailable(let message):
        self.failure(
          title: "autofill.extension.passkey.unavailable.title",
          message: message,
          close: self.controller.close
        )

      case .failed(let message):
        self.failure(
          title: "autofill.extension.passkey.registration.failed.title",
          message: message,
          close: self.controller.closeAfterFailure
        )
      }
    }
    .task {
      await self.controller.activate()
    }
  }

  @ViewBuilder private func failure(
    title: DisplayableString,
    message: DisplayableString,
    close: @escaping @MainActor () -> Void
  ) -> some View {
    GeometryReader { (reader: GeometryProxy) in
      VStack(spacing: 0) {
        Spacer()
        Image(named: .failureMark)
          .resizable()
          .scaledToFit()
          .frame(width: reader.size.width * 0.4)
          .frame(maxWidth: .infinity)
        Text(displayable: title)
          .titleStyle()
          .padding(.top, 32)
          .accessibilityIdentifier("passkey.registration.failure.title.label")
        Text(displayable: message)
          .infoStyle()
          .padding(.top, 16)
          .accessibilityIdentifier("passkey.registration.failure.message.label")
        Spacer()
        PrimaryButton(
          title: "autofill.extension.passkey.unavailable.close.button",
          action: close
        )
        .accessibilityIdentifier("passkey.registration.failure.close.button")
      }
    }
    .padding(16)
    .backgroundColor(.passboltBackground)
  }
}
