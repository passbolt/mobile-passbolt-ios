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

@MainActor
final internal class TransferAccountHighCoachingRiskTests: UITestCase {

  override internal func configureLauncher() {
    super.configureLauncher()
    launcher.with(trustInsightsOutcome: .high)
  }

  func test_asAUserBeingCoachedISeeAWarningBeforeEnteringMyPassphrase() async throws {
    await executeSteps {
      NavigateToTransferDetails()
      On(TransferAccountDetailsScreen.self) { transfer in
        Tap(transfer.startTransferButton, "Start transfer")
      }
      On(CoachingWarningScreen.self) { warning in
        VerifyEqual(warning.title.label, "Is someone asking you to do this?", "Title is displayed")
        VerifyEqual(
          warning.message.label,
          """
          Transferring your account grants another device full access to all your passwords and encrypted data. \
          Only continue if you are setting up your own personal device.
          """,
          "Transfer message is displayed"
        )
        VerifyEqual(warning.cancelButton.label, "Cancel", "Cancel button is displayed")
        VerifyEqual(warning.continueButton.isEnabled, false, "Continue is disabled during the countdown")
      }
    }
  }

  func test_asAUserBeingCoachedICanCancelTheTransferFromTheWarning() async throws {
    await executeSteps {
      NavigateToTransferDetails()
      On(TransferAccountDetailsScreen.self) { transfer in
        Tap(transfer.startTransferButton, "Start transfer")
      }
      On(CoachingWarningScreen.self) { warning in
        Tap(warning.cancelButton, "Cancel transfer")
        WaitForDisappearance(warning.title, "Warning is dismissed")
      }
      On(TransferAccountDetailsScreen.self) { transfer in
        Verify(transfer.startTransferButton.exists, "Transfer details screen is displayed")
      }
    }
  }
}
