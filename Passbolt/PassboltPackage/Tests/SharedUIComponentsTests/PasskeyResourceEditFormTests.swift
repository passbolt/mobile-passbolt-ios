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

import TestExtensions

@testable import SharedUIComponents

// swift-format-ignore: AlwaysUseLowerCamelCase
@MainActor
final class PasskeyResourceEditFormTests: XCTestCase {

  func test_mainForm_ofPasskeyWithoutIdentity_hasNoFieldsAndAllowsDescriptionAndAppearanceOnly() async {
    let resource: Resource = .init(type: .init(id: .init(), slug: .v5Passkey))

    let mainForm: MainFormViewModel = await prepareMainFormViewModel(
      for: resource,
      edited: .init(),
      countEntropy: { (_: String) async -> Entropy in .zero }
    )

    XCTAssertTrue(mainForm.fields.isEmpty)
    XCTAssertTrue(mainForm.additionalOptions.isEmpty)
    XCTAssertEqual(mainForm.metadataOptions, [.editDescription, .editIcon])
  }

  func test_mainForm_ofPasskey_showsRelyingPartyAndUsernameReadOnly() async {
    var resource: Resource = .init(type: .init(id: .init(), slug: .v5Passkey))
    resource[keyPath: \.meta.passkey.rp_id] = .string("passbolt.com")
    resource[keyPath: \.meta.username] = .string("ada@passbolt.com")

    let mainForm: MainFormViewModel = await prepareMainFormViewModel(
      for: resource,
      edited: .init(),
      countEntropy: { (_: String) async -> Entropy in .zero }
    )

    XCTAssertEqual(
      mainForm.fields.map(\.value),
      [
        .readOnly("passbolt.com"),
        .readOnly("ada@passbolt.com"),
      ]
    )
  }

  func test_mainForm_ofDefaultResource_stillAllowsAddingTOTP() async {
    let resource: Resource = .init(type: .init(id: .init(), slug: .v5Default))

    let mainForm: MainFormViewModel = await prepareMainFormViewModel(
      for: resource,
      edited: .init(),
      countEntropy: { (_: String) async -> Entropy in .zero }
    )

    XCTAssertTrue(mainForm.additionalOptions.contains(.addTOTP))
  }
}
