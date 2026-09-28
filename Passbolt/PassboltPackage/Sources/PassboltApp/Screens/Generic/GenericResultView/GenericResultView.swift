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

internal struct GenericResultView: ControlledView {

  internal let controller: GenericResultViewController

  internal init(controller: Controller) {
    self.controller = controller
  }

  internal var body: some View {
    VStack(spacing: 0) {
      GeometryReader { reader in
        VStack(spacing: 0) {
          Spacer()
          with(\.icon) {
            Image(named: $0)
              .resizable()
              .scaledToFit()
              .frame(width: reader.size.width * 0.4)
              .frame(maxWidth: .infinity)
          }
          with(\.title) {
            Text(displayable: $0)
              .titleStyle()
              .padding(.top, 32)
          }
          whenUnwrapped(\.message) { message in
            Text(displayable: message)
              .infoStyle()
              .padding(.top, 16)
          }
          Spacer()
        }
      }
      with(\.buttonTitle) {
        PrimaryButton(
          title: $0,
          action: self.controller.handleButtonTap
        )
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 16)
    .navigationBarBackButtonHidden()
  }
}

#if DEBUG
internal struct GenericResultView_Previews: PreviewProvider {

  private static let context: GenericResultViewController.Context = .init(
    icon: .failureMark,
    title: "Some error",
    message: "Error message",
    buttonTitle: "generic.try.again",
    buttonAction: {}
  )

  internal static var previews: some View {
    createPreview(
      GenericResultView.self,
      with: context
    )
  }

  internal static func makeSnapshotPreview() async -> some View {
    await createSnapshotPreview(
      GenericResultView.self,
      with: context
    )
  }
}
#endif
