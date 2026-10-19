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
import OSFeatures

internal struct CoachingWarningView: ControlledView {

  internal let controller: CoachingWarningController

  internal init(
    controller: CoachingWarningController
  ) {
    self.controller = controller
  }

  internal var body: some View {
    with(\.self) { (state: CoachingWarningController.ViewState) in
      self.content(state)
    }
    .padding(
      top: 32,
      leading: 16,
      bottom: 16,
      trailing: 16
    )
    .task {
      await self.controller.countDown()
    }
  }

  @ViewBuilder @MainActor private func content(
    _ state: CoachingWarningController.ViewState
  ) -> some View {
    VStack(spacing: 16) {
      Image(named: .warningMark)
        .resizable()
        .scaledToFit()
        .frame(
          width: 140,
          height: 140
        )
        .frame(
          maxWidth: .infinity,
          alignment: .center
        )

      Text(displayable: CoachingWarningText.title)
        .text(
          font: .inter(
            ofSize: 16,
            weight: .semibold
          ),
          color: .passboltPrimaryText
        )
        .multilineTextAlignment(.center)
        .accessibilityIdentifier("trust.insights.warning.title")

      Text(displayable: self.operationMessage(state.operation))
        .text(
          font: .inter(ofSize: 14),
          color: .passboltSecondaryText
        )
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("trust.insights.warning.message")

      VStack(spacing: 8) {
        self.buttons(state)
      }
      .padding(top: 8)
    }
  }

  @ViewBuilder @MainActor private func buttons(
    _ state: CoachingWarningController.ViewState
  ) -> some View {
    let continueTitle: DisplayableString =
      state.continueDelayRemaining > 0
      ? CoachingWarningText.continueCountdownButton(state.continueDelayRemaining)
      : CoachingWarningText.continueButton

    PrimaryButton(
      title: CoachingWarningText.cancelButton,
      style: .destructive,
      action: self.controller.cancel
    )
    .accessibilityIdentifier("trust.insights.warning.cancel.button")

    SecondaryButton(
      title: continueTitle,
      action: self.controller.proceed
    )
    .disabled(state.continueDelayRemaining > 0)
    .accessibilityIdentifier("trust.insights.warning.continue.button")
  }

  private func operationMessage(
    _ operation: OSTrustInsights.Operation
  ) -> DisplayableString {
    switch operation {
    case .accountTransfer:
      return CoachingWarningText.transferMessage

    case .privateKeyExport:
      return CoachingWarningText.keyExportMessage
    }
  }
}

private enum CoachingWarningText {

  fileprivate static let title: DisplayableString = .localized(
    key: "trust.insights.warning.title"
  )
  fileprivate static let transferMessage: DisplayableString = .localized(
    key: "trust.insights.warning.transfer.message"
  )
  fileprivate static let keyExportMessage: DisplayableString = .localized(
    key: "trust.insights.warning.key.export.message"
  )
  fileprivate static let continueButton: DisplayableString = .localized(
    key: "trust.insights.warning.continue.button.title"
  )
  fileprivate static let cancelButton: DisplayableString = .localized(
    key: "trust.insights.warning.cancel.button.title"
  )

  fileprivate static func continueCountdownButton(
    _ remainingSeconds: Int
  ) -> DisplayableString {
    // Resolved to a raw string, localized strings are equal regardless of their arguments,
    // so SwiftUI would not refresh the button when only the remaining seconds change.
    .raw(
      DisplayableString
        .localized(
          key: "trust.insights.warning.continue.countdown.title",
          arguments: [remainingSeconds]
        )
        .string()
    )
  }
}
