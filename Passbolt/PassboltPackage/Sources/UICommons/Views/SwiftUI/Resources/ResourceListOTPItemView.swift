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

internal struct ResourceListOTPItemView: View {

  /// Period of the countdown, the real period is a part of the secret which is not decrypted for the list.
  private static let defaultPeriod: Seconds = 30

  private let resource: ResourceListItemDSV
  private let selectAction: @MainActor () async throws -> Void

  internal init(
    resource: ResourceListItemDSV,
    selectAction: @escaping @MainActor () async throws -> Void
  ) {
    self.resource = resource
    self.selectAction = selectAction
  }

  internal var body: some View {
    ListRowView(
      leftAccessory: {
        ResourceListIconView(
          icon: self.resource.icon,
          resourceTypeSlug: self.resource.typeInfo.typeSlug,
          isExpired: self.resource.isExpired
        )
      },
      contentAction: self.selectAction,
      content: {
        VStack(alignment: .leading, spacing: 4) {
          Text(self.resource.name)
            .font(.inter(ofSize: 14, weight: .semibold))
            .lineLimit(1)
            .foregroundColor(Color.passboltPrimaryText)

          // covered value has no code, its validity is estimated from the clock
          TimelineView(.periodic(from: .now, by: 1)) { (timeline: TimelineViewDefaultContext) in
            OTPValueView(
              value: .none,
              accessory: .contextual,
              coveredCountdown: .init(
                at: timeline.date,
                period: Self.defaultPeriod
              )
            )
          }
        }
      },
      rightAccessory: EmptyView.init
    )
  }
}
