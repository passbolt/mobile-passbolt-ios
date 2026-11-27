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

public struct MetadataTypesSettings: Decodable, Sendable, Equatable {

  public let defaultResourceTypes: VersionType
  public let allowV4ToV5Upgrade: Bool
  /// Organisation allows creating v5 resources, independent of the default resource types.
  public let allowCreationOfV5Resources: Bool

  public init(
    defaultResourceTypes: VersionType,
    allowV4ToV5Upgrade: Bool,
    allowCreationOfV5Resources: Bool = false
  ) {
    self.defaultResourceTypes = defaultResourceTypes
    self.allowV4ToV5Upgrade = allowV4ToV5Upgrade
    self.allowCreationOfV5Resources = allowCreationOfV5Resources
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    defaultResourceTypes = try container.decode(VersionType.self, forKey: .defaultResourceTypes)
    allowV4ToV5Upgrade = try container.decodeIfPresent(Bool.self, forKey: .allowV4ToV5Upgrade) ?? false
    allowCreationOfV5Resources =
      try container.decodeIfPresent(Bool.self, forKey: .allowCreationOfV5Resources) ?? false
  }

  private enum CodingKeys: String, CodingKey {
    case defaultResourceTypes = "default_resource_types"
    case allowV4ToV5Upgrade = "allow_v4_v5_upgrade"
    case allowCreationOfV5Resources = "allow_creation_of_v5_resources"
  }

  public enum VersionType: String, Decodable, Sendable {
    case v4
    case v5
  }
}

extension MetadataTypesSettings {
  public static let `default`: Self = .init(
    defaultResourceTypes: .v4,
    allowV4ToV5Upgrade: false,
    allowCreationOfV5Resources: false
  )

  public var defaultResourceTypeSlug: ResourceSpecification.Slug {
    switch defaultResourceTypes {
    case .v4:
      return .passwordWithDescription
    case .v5:
      return .v5Default
    }
  }

  /// Type of a new standalone TOTP resource.
  public var defaultTOTPResourceTypeSlug: ResourceSpecification.Slug {
    switch defaultResourceTypes {
    case .v4:
      return .totp
    case .v5:
      return .v5StandaloneTOTP
    }
  }
}
