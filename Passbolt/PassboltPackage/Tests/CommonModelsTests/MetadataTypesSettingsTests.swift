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

import Commons
import XCTest

@testable import CommonModels

final class MetadataTypesSettingsTests: XCTestCase {

  func test_defaultTOTPResourceTypeSlug_isV4StandaloneTOTP_forV4DefaultTypes() {
    let settings: MetadataTypesSettings = .init(
      defaultResourceTypes: .v4,
      allowV4ToV5Upgrade: false
    )

    XCTAssertEqual(settings.defaultTOTPResourceTypeSlug, .totp)
  }

  func test_defaultTOTPResourceTypeSlug_isV5StandaloneTOTP_forV5DefaultTypes() {
    let settings: MetadataTypesSettings = .init(
      defaultResourceTypes: .v5,
      allowV4ToV5Upgrade: false
    )

    XCTAssertEqual(settings.defaultTOTPResourceTypeSlug, .v5StandaloneTOTP)
  }

  func test_decoding_readsAllowCreationOfV5Resources() throws {
    let allowed: MetadataTypesSettings = try self.decode(
      #"{"default_resource_types":"v4","allow_creation_of_v5_resources":true}"#
    )
    let notAllowed: MetadataTypesSettings = try self.decode(
      #"{"default_resource_types":"v5","allow_creation_of_v5_resources":false}"#
    )

    XCTAssertTrue(allowed.allowCreationOfV5Resources)
    XCTAssertFalse(notAllowed.allowCreationOfV5Resources)
  }

  func test_decoding_doesNotAllowCreationOfV5Resources_whenMissing() throws {
    let settings: MetadataTypesSettings = try self.decode(#"{"default_resource_types":"v5"}"#)

    XCTAssertFalse(settings.allowCreationOfV5Resources)
  }

  private func decode(
    _ json: String
  ) throws -> MetadataTypesSettings {
    try JSONDecoder().decode(MetadataTypesSettings.self, from: Data(json.utf8))
  }
}
