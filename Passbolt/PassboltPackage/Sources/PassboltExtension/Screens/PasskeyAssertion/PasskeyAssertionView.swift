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

internal struct PasskeyAssertionView: ControlledView {

  internal let controller: PasskeyAssertionViewController

  internal init(
    controller: PasskeyAssertionViewController
  ) {
    self.controller = controller
  }

  internal var body: some View {
    WithViewState(from: self.controller) { (state: PasskeyAssertionViewController.ViewState) in
      if state.loading {
        AutofillLoadingView(
          close: self.controller.cancel
        )
      }
      else {
        self.content(with: state)
      }
    }
    .task {
      await self.controller.activate()
    }
  }

  @ViewBuilder private func content(
    with state: PasskeyAssertionViewController.ViewState
  ) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(displayable: "autofill.extension.passkey.assertion.title")
        .titleStyle()
        .accessibilityIdentifier("passkey.assertion.title.label")
      VStack(alignment: .leading, spacing: 4) {
        Text(displayable: "autofill.extension.passkey.website.label")
          .font(.inter(ofSize: 12, weight: .semibold))
          .foregroundColor(.passboltSecondaryText)
        Text(state.relyingPartyID)
          .font(.inter(ofSize: 14))
          .foregroundColor(.passboltPrimaryText)
          .lineLimit(2)
          .accessibilityIdentifier("passkey.assertion.website.label")
      }
      if let message: String = state.message {
        Text(message)
          .font(.inter(ofSize: 14))
          .foregroundColor(.passboltSecondaryText)
          .accessibilityIdentifier("passkey.assertion.message.label")
      }  // else no failure to show
      Spacer()
      SecondaryButton(
        title: .localized(key: .cancel),
        action: self.controller.cancel
      )
      .accessibilityIdentifier("passkey.assertion.cancel.button")
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .backgroundColor(.passboltBackground)
  }
}
