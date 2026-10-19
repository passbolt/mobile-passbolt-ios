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

import FeatureScopes
import SharedUIComponents
import TestExtensions

@testable import Display
@testable import PassboltApp

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverUseImplicitlyUnwrappedOptionals
final class AccountKeyExportMenuViewControllerTests: FeaturesTestCase {

  private let events: CriticalState<Array<Event>> = .init(.init())

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default
      )
    )
    let events: CriticalState<Array<Event>> = self.events
    patch(
      \NavigationToAccountKeyExportMenu.mockRevert,
      with: { (_: Bool) in
        events.append(.menuDismissed)
      }
    )
  }

  func test_exportPrivateKey_dismissesMenuAfterEvaluation_andStops_whenUserCancelsWarning() async throws {
    let events: CriticalState<Array<Event>> = self.events
    patch(
      \OSTrustInsights.beginEvaluation,
      with: always(.recording(.high, into: events))
    )
    patch(
      \NavigationToCoachingWarning.mockPerform,
      with: { (_: Bool, context: CoachingWarningController.Context) in
        events.append(.warningShown)
        context.decide(.cancel)
      }
    )
    patch(
      \NavigationToOperationAuthorization.mockPerform,
      with: { (_: Bool, _: OperationAuthorizationConfiguration) in
        events.append(.authorizationShown)
      }
    )

    let tested: AccountKeyExportMenuViewController = try self.testedInstance()

    await tested.exportPrivateKey()

    XCTAssertEqual(
      self.events.get(),
      [.evaluated, .menuDismissed, .warningShown, .reported(.increasedFriction)]
    )
  }

  func test_exportPrivateKey_showsAuthorization_whenUserProceedsAfterWarning() async throws {
    let events: CriticalState<Array<Event>> = self.events
    patch(
      \OSTrustInsights.beginEvaluation,
      with: always(.recording(.medium, into: events))
    )
    patch(
      \NavigationToCoachingWarning.mockPerform,
      with: { (_: Bool, context: CoachingWarningController.Context) in
        events.append(.warningShown)
        context.decide(.proceed)
      }
    )
    patch(
      \NavigationToOperationAuthorization.mockPerform,
      with: { (_: Bool, _: OperationAuthorizationConfiguration) in
        events.append(.authorizationShown)
      }
    )

    let tested: AccountKeyExportMenuViewController = try self.testedInstance()

    await tested.exportPrivateKey()

    XCTAssertEqual(
      self.events.get(),
      [.evaluated, .menuDismissed, .warningShown, .reported(.increasedFriction), .authorizationShown]
    )
  }

  func test_exportPrivateKey_showsAuthorizationWithoutWarning_whenNoCoachingSignal() async throws {
    let events: CriticalState<Array<Event>> = self.events
    patch(
      \OSTrustInsights.beginEvaluation,
      with: always(.recording(.noSignal, into: events))
    )
    patch(
      \NavigationToOperationAuthorization.mockPerform,
      with: { (_: Bool, _: OperationAuthorizationConfiguration) in
        events.append(.authorizationShown)
      }
    )

    let tested: AccountKeyExportMenuViewController = try self.testedInstance()

    await tested.exportPrivateKey()

    XCTAssertEqual(
      self.events.get(),
      [.evaluated, .menuDismissed, .reported(.unchangedFriction), .authorizationShown]
    )
  }
}

private enum Event: Sendable, Equatable {

  case evaluated
  case menuDismissed
  case warningShown
  case reported(OSTrustInsights.Consumption)
  case authorizationShown
}

extension CriticalState<Array<Event>> {

  fileprivate func append(
    _ event: Event
  ) {
    self.access { (events: inout Array<Event>) in
      events.append(event)
    }
  }
}

extension OSTrustInsights.Evaluation {

  fileprivate static func recording(
    _ risk: OSTrustInsights.CoachingRisk,
    into events: CriticalState<Array<Event>>
  ) -> Self {
    Self(
      risk: { _ in
        events.append(.evaluated)
        return risk
      },
      reportConsumption: { (reported: OSTrustInsights.Consumption) in
        events.append(.reported(reported))
      }
    )
  }
}
