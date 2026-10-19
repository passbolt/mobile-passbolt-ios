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
import XCTest

@testable import OSFeatures

// swift-format-ignore: AlwaysUseLowerCamelCase, NeverUseImplicitlyUnwrappedOptionals
final class OSTrustInsightsTests: XCTestCase {

  func test_risk_returnsEvaluatedRisk_andDeliversOnlyFirstReport() async {
    let consumption: CriticalState<Array<OSTrustInsights.Consumption>> = .init(.init())
    let trustInsights: OSTrustInsights = .evaluating(with: { _ in .recording(.high, into: consumption) })
    let evaluation: OSTrustInsights.Evaluation = trustInsights.beginEvaluation(.accountTransfer)

    let risk: OSTrustInsights.CoachingRisk = await evaluation.risk(.seconds(10))
    evaluation.reportConsumption(.increasedFriction)
    evaluation.reportConsumption(.error)

    XCTAssertEqual(risk, .high)
    XCTAssertEqual(consumption.get(), [.increasedFriction])
  }

  func test_risk_returnsNoSignal_afterConsumptionIsReported() async {
    let consumption: CriticalState<Array<OSTrustInsights.Consumption>> = .init(.init())
    let trustInsights: OSTrustInsights = .evaluating(with: { _ in .recording(.medium, into: consumption) })
    let evaluation: OSTrustInsights.Evaluation = trustInsights.beginEvaluation(.accountTransfer)

    _ = await evaluation.risk(.seconds(10))
    evaluation.reportConsumption(.increasedFriction)
    let reusedRisk: OSTrustInsights.CoachingRisk = await evaluation.risk(.seconds(10))

    XCTAssertEqual(reusedRisk, .noSignal, "Evaluation is single use")
    XCTAssertEqual(consumption.get(), [.increasedFriction])
  }

  func test_risk_returnsNoSignal_andReportsError_whenResultArrivesAfterTimeout() async {
    let consumption: CriticalState<Array<OSTrustInsights.Consumption>> = .init(.init())
    let reported: XCTestExpectation = .init(description: "Late result is reported")
    let (gate, openGate): (AsyncStream<Void>, AsyncStream<Void>.Continuation) = AsyncStream<Void>.makeStream()
    let trustInsights: OSTrustInsights = .evaluating(with: { _ in
      for await _ in gate { break }
      return .recording(.high, into: consumption, fulfilling: reported)
    })
    let evaluation: OSTrustInsights.Evaluation = trustInsights.beginEvaluation(.accountTransfer)

    let risk: OSTrustInsights.CoachingRisk = await evaluation.risk(.zero)
    evaluation.reportConsumption(.unchangedFriction)
    openGate.yield(())
    await fulfillment(of: [reported], timeout: 10)

    XCTAssertEqual(risk, .noSignal)
    XCTAssertEqual(consumption.get(), [.error])
  }

  func test_releasingEvaluation_reportsNotNeeded_whenNothingWasReported() async {
    let consumption: CriticalState<Array<OSTrustInsights.Consumption>> = .init(.init())
    let trustInsights: OSTrustInsights = .evaluating(with: { _ in .recording(.high, into: consumption) })

    do {
      let evaluation: OSTrustInsights.Evaluation = trustInsights.beginEvaluation(.privateKeyExport)
      _ = await evaluation.risk(.seconds(10))
    }

    XCTAssertEqual(consumption.get(), [.notNeeded])
  }
}

extension OSTrustInsights.EvaluationResult {

  fileprivate static func recording(
    _ risk: OSTrustInsights.CoachingRisk,
    into consumption: CriticalState<Array<OSTrustInsights.Consumption>>,
    fulfilling expectation: XCTestExpectation? = .none
  ) -> Self {
    Self(
      risk: risk,
      report: { (reported: OSTrustInsights.Consumption) in
        consumption.access { (consumption: inout Array<OSTrustInsights.Consumption>) in
          consumption.append(reported)
        }
        expectation?.fulfill()
      }
    )
  }
}
