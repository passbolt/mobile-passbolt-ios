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

// swift-format-ignore: AlwaysUseLowerCamelCase
final class ServerConfigurationDecodingTests: TestCase {

  func test_decode_providesNoPasskeysSetting_whenServerSendsNone() throws {
    let configuration: ServerConfiguration = try decode(plugins: #"{}"#)

    XCTAssertNil(configuration.plugins.passkeyResources)
  }

  func test_decode_providesNoInterceptionSetting_whenPasskeysPluginOmitsIt() throws {
    let configuration: ServerConfiguration = try decode(plugins: #"{"passkeyResourceTypes":{"enabled":true}}"#)

    XCTAssertNotNil(configuration.plugins.passkeyResources)
    XCTAssertNil(configuration.plugins.passkeyResources?.interceptionEnabled)
  }

  func test_decode_providesInterceptionDisabled() throws {
    let configuration: ServerConfiguration = try decode(
      plugins: #"{"passkeyResourceTypes":{"interceptionEnabled":false,"userVerificationPolicy":"required"}}"#
    )

    XCTAssertEqual(configuration.plugins.passkeyResources?.interceptionEnabled, false)
  }

  func test_decode_providesNoInterceptionSetting_whenValueIsNotBoolean() throws {
    let configuration: ServerConfiguration = try decode(
      plugins: #"{"passkeyResourceTypes":{"interceptionEnabled":"0"}}"#
    )

    XCTAssertNil(configuration.plugins.passkeyResources?.interceptionEnabled)
  }

  func test_decode_providesInterceptionEnabled() throws {
    let configuration: ServerConfiguration = try decode(
      plugins: #"{"passkeyResourceTypes":{"interceptionEnabled":true}}"#
    )

    XCTAssertEqual(configuration.plugins.passkeyResources?.interceptionEnabled, true)
  }
}

/// Body of `settings.json` with the given plugins object.
private func decode(
  plugins: String
) throws -> ServerConfiguration {
  let json: String =
    #"{"passbolt":{"legal":{"privacy_policy":{"url":""},"terms":{"url":""}},"plugins":"# + plugins + "}}"
  return try JSONDecoder.default.decode(ServerConfiguration.self, from: Data(json.utf8))
}
