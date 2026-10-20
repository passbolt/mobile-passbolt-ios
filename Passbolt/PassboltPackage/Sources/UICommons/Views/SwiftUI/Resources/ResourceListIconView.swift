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

import CommonModels
import Commons
import SwiftUI

/// Icon of a resource list row with an expiry badge.
internal struct ResourceListIconView: View {

  private let icon: ResourceIcon
  private let resourceTypeSlug: ResourceSpecification.Slug?
  private let isExpired: Bool

  internal init(
    icon: ResourceIcon,
    resourceTypeSlug: ResourceSpecification.Slug?,
    isExpired: Bool
  ) {
    self.icon = icon
    self.resourceTypeSlug = resourceTypeSlug
    self.isExpired = isExpired
  }

  internal var body: some View {
    ZStack(alignment: .bottomTrailing) {
      ResourceIconView(
        resourceIcon: self.icon,
        resourceTypeSlug: self.resourceTypeSlug
      )
      .frame(
        width: 40,
        height: 40,
        alignment: .center
      )
      if self.isExpired {
        Image(named: .exclamationMark)
          .resizable()
          .frame(
            width: 12,
            height: 12
          )
          .alignmentGuide(.trailing) { (dimensions: ViewDimensions) -> CGFloat in
            dimensions[HorizontalAlignment.center] + 2
          }
          .alignmentGuide(.bottom) { (dimensions: ViewDimensions) -> CGFloat in
            dimensions[VerticalAlignment.center] + 2
          }
      }
    }
    .frame(
      width: 40,
      height: 40,
      alignment: .center
    )
  }
}
