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
import SwiftUI

public struct OTPValueView: View {

  public enum Accessory {
    case contextual
    case toggle
    case loader
  }

  /// Estimated validity of a covered TOTP value, its code is not known without the secret.
  public struct CoveredCountdown: Equatable, Sendable {

    public var timeLeft: Seconds
    public var period: Seconds

    public init(
      timeLeft: Seconds,
      period: Seconds
    ) {
      self.timeLeft = timeLeft
      self.period = period
    }

    /// Countdown of a TOTP with given period at given date.
    public init(
      at date: Date,
      period: Seconds
    ) {
      let rawPeriod: Int64 = max(period.rawValue, 1)
      let rawTimestamp: Int64 = Int64(date.timeIntervalSince1970)
      self.timeLeft = .init(rawValue: rawPeriod - rawTimestamp % rawPeriod)
      self.period = .init(rawValue: rawPeriod)
    }
  }

  private let value: OTPValue?
  private let accessory: Accessory
  private let coveredCountdown: CoveredCountdown?

  public init(
    value: OTPValue?,  // none is covered value
    accessory: Accessory,
    coveredCountdown: CoveredCountdown? = .none  // used only for covered value
  ) {
    self.value = value
    self.accessory = accessory
    self.coveredCountdown = coveredCountdown
  }

  public var body: some View {
    switch self.value {
    case .totp(let totp):
      HStack(spacing: 12) {
        Text(totp.otp.rawValue.split(every: 3).joined(separator: " "))
          .multilineTextAlignment(.leading)
          .font(
            .inconsolata(
              ofSize: 24,
              weight: .semibold
            )
          )
          .accessibilityIdentifier("totp.digits")

        switch self.accessory {
        case .contextual:
          CountdownCircleView(
            current: totp.timeLeft.rawValue,
            max: totp.period.rawValue
          )

        case .toggle:
          Image(named: .eyeSlash)
            .frame(
              width: 24,
              height: 24
            )

        case .loader:
          SwiftUI.ProgressView()
            .progressViewStyle(.circular)
            .frame(
              width: 24,
              height: 24
            )
        }
      }
      .frame(
        maxWidth: .infinity,
        alignment: .leading
      )
      .foregroundColor(
        totp.timeLeft > 5
          ? Color.passboltPrimaryText
          : Color.passboltSecondaryRed
      )

    case .hotp(let hotp):
      HStack(spacing: 12) {
        Text(hotp.otp.rawValue.split(every: 3).joined(separator: " "))
          .multilineTextAlignment(.leading)
          .font(
            .inconsolata(
              ofSize: 24,
              weight: .semibold
            )
          )

        switch self.accessory {
        case .contextual:
          EmptyView()

        case .toggle:
          Image(named: .eyeSlash)
            .frame(
              width: 24,
              height: 24
            )

        case .loader:
          SwiftUI.ProgressView()
            .progressViewStyle(.circular)
            .frame(
              width: 24,
              height: 24
            )
        }
      }
      .frame(
        maxWidth: .infinity,
        alignment: .leading
      )

    case .none:
      HStack(spacing: 12) {
        Text("••• •••")
          .multilineTextAlignment(.leading)
          .font(
            .inconsolata(
              ofSize: 24,
              weight: .semibold
            )
          )

        if let coveredCountdown: CoveredCountdown = self.coveredCountdown {
          CountdownCircleView(
            current: coveredCountdown.timeLeft.rawValue,
            max: coveredCountdown.period.rawValue
          )
        }

        switch self.accessory {
        case .contextual:
          EmptyView()

        case .toggle:
          Image(named: .eye)
            .frame(
              width: 24,
              height: 24
            )

        case .loader:
          SwiftUI.ProgressView()
            .progressViewStyle(.circular)
            .frame(
              width: 24,
              height: 24
            )
        }
      }
      .frame(
        maxWidth: .infinity,
        alignment: .leading
      )
      // none keeps the inherited colour
      .foregroundColor(
        self.coveredCountdown.map { (countdown: CoveredCountdown) -> Color in
          countdown.timeLeft > 5
            ? Color.passboltPrimaryText
            : Color.passboltSecondaryRed
        }
      )
    }
  }
}

#if DEBUG

internal struct OTPValueView_Previews: PreviewProvider {

  internal static var previews: some View {
    // No `.loader` accessory: its spinner is indeterminate, so it cannot be pinned.
    VStack(spacing: 12) {
      // Normal colour, countdown accessory.
      OTPValueView(
        value: .totp(
          .init(
            resourceID: .none,
            otp: "123456",
            timeLeft: 30,
            period: 30
          )
        ),
        accessory: .contextual
      )

      // <= 5s switches to the warning colour.
      OTPValueView(
        value: .totp(
          .init(
            resourceID: .none,
            otp: "123456",
            timeLeft: 4,
            period: 30
          )
        ),
        accessory: .contextual
      )

      // Revealed.
      OTPValueView(
        value: .totp(
          .init(
            resourceID: .none,
            otp: "123456",
            timeLeft: 30,
            period: 30
          )
        ),
        accessory: .toggle
      )

      // Covered, with reveal.
      OTPValueView(
        value: .none,
        accessory: .toggle
      )

      // Covered, no accessory.
      OTPValueView(
        value: .none,
        accessory: .contextual
      )

      // Covered with countdown.
      OTPValueView(
        value: .none,
        accessory: .contextual,
        coveredCountdown: .init(
          timeLeft: 20,
          period: 30
        )
      )

      // Covered with countdown, <= 5s switches to the warning colour.
      OTPValueView(
        value: .none,
        accessory: .contextual,
        coveredCountdown: .init(
          timeLeft: 4,
          period: 30
        )
      )
    }
    .padding(8)
  }
}
#endif
