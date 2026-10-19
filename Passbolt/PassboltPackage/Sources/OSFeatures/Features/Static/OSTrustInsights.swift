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

#if DEBUG && targetEnvironment(simulator)
import class Foundation.UserDefaults
#endif

#if canImport(TrustInsights)
import TrustInsights
#endif

// MARK: - Interface

public struct OSTrustInsights: Sendable {

  /// Starts evaluating the operation in the background and returns immediately.
  public var beginEvaluation: @Sendable (Operation) -> Evaluation
}

extension OSTrustInsights {

  /// Passbolt operation evaluated with Trust Insights.
  public enum Operation: Sendable, Equatable {

    case accountTransfer
    case privateKeyExport
  }

  /// Coaching risk for an operation.
  /// Every case where the framework gave no usable answer
  /// (unknown outcome, not authorized, unavailable, error, timeout)
  /// is folded into `noSignal`, which is never a "low risk" signal.
  public enum CoachingRisk: Sendable, Equatable {

    case noSignal
    case medium
    case high
  }

  /// How the app used the evaluation result.
  public enum Consumption: Sendable, Equatable {

    case unchangedFriction
    case increasedFriction
    case notNeeded
    case error
  }

  /// Single evaluation started in the background.
  /// Releasing all copies without reporting consumption reports `notNeeded`.
  /// It is single use: once consumption is reported it gives `noSignal`,
  /// so every attempt of an operation needs its own evaluation.
  public struct Evaluation: Sendable {

    /// Coaching risk, waiting at most the given time for a result that is not ready yet.
    /// A result that arrives too late returns `noSignal` and is reported as `error`.
    public var risk: @Sendable (_ timeout: Duration) async -> CoachingRisk
    /// Reports how the result was used. Only the first report is delivered.
    public var reportConsumption: @Sendable (Consumption) -> Void

    public init(
      risk: @escaping @Sendable (_ timeout: Duration) async -> CoachingRisk,
      reportConsumption: @escaping @Sendable (Consumption) -> Void
    ) {
      self.risk = risk
      self.reportConsumption = reportConsumption
    }
  }
}

extension OSTrustInsights: StaticFeature {

  #if DEBUG
  nonisolated public static var placeholder: Self {
    Self(
      beginEvaluation: unimplemented1()
    )
  }
  #endif
}

// MARK: - Implementation

extension OSTrustInsights {

  fileprivate static var live: Self {
    .evaluating(with: OSTrustInsights.evaluate(_:))
  }

  /// Wraps a source of results with the session handling timeouts, consumption reports and logs.
  internal static func evaluating(
    with evaluate: @escaping @Sendable (Operation) async -> EvaluationResult
  ) -> Self {
    @Sendable func beginEvaluation(
      _ operation: Operation
    ) -> Evaluation {
      let session: EvaluationSession = .init(
        operation: operation,
        evaluate: {
          await evaluate(operation)
        }
      )

      return Evaluation(
        risk: session.risk(waitingUpTo:),
        reportConsumption: session.report(_:)
      )
    }

    return Self(
      beginEvaluation: beginEvaluation(_:)
    )
  }

  private static func evaluate(
    _ operation: Operation
  ) async -> EvaluationResult {
    #if canImport(TrustInsights)
    guard #available(iOS 27.0, *)
    else { return .unavailable }

    do {
      let request: InsightEvaluator.InsightRequest = IsLikelyBeingCoachedInsight.request(
        schema: .version1,
        modelVersion: .current
      )
      let context: InsightEvaluator.InsightContext<InsightEvaluator.InsightRequest> = .init(
        operationCategory: .account,
        requestedEvaluations: request
      )

      let evaluator: InsightEvaluator = .init()
      guard try await evaluator.requestAuthorization(for: context) == .authorized
      else { return .unavailable }

      let assessment: CoachingAssessment = .init(
        try await evaluator.requestEvaluation(context: context)
      )

      do {
        return .init(
          risk: try assessment.risk(),
          report: assessment.report(_:)
        )
      }
      catch {
        assessment.report(.error)
        return .unavailable
      }
    }
    catch {
      return .unavailable
    }
    #else
    return .unavailable
    #endif
  }
}

extension OSTrustInsights {

  internal struct EvaluationResult: Sendable {

    internal static var unavailable: Self {
      Self(
        risk: .noSignal,
        report: .none
      )
    }

    internal var risk: CoachingRisk
    internal var report: (@Sendable (Consumption) -> Void)?
  }

  /// Owns one evaluation running in the background and makes sure
  /// that consumption is reported exactly once, whatever happens first:
  /// the result, the user decision or releasing the evaluation.
  fileprivate final class EvaluationSession: Sendable {

    private enum State: Sendable {

      case pending(decision: Consumption?)
      case ready(EvaluationResult)
      case finished
    }

    private let operation: Operation
    private let state: CriticalState<State>
    private let evaluation: Task<Void, Never>

    fileprivate init(
      operation: Operation,
      evaluate: @escaping @Sendable () async -> EvaluationResult
    ) {
      let state: CriticalState<State> = .init(.pending(decision: .none))
      self.operation = operation
      self.state = state
      self.evaluation = Task<Void, Never> {
        let result: EvaluationResult = await evaluate()
        Diagnostics.logger.info(
          """
          Trust Insights \(String(describing: operation), privacy: .private) \
          evaluated: \(String(describing: result.risk), privacy: .private), \
          \(result.report == nil ? "unavailable" : "available", privacy: .private)
          """
        )
        let decision: Consumption? = state.access { (state: inout State) -> Consumption? in
          switch state {
          case .pending(.some(let decision)):
            state = .finished
            return decision

          case .pending(.none):
            state = .ready(result)
            return .none

          case .ready, .finished:
            return .none
          }
        }
        if let decision: Consumption {
          result.report?(decision)
          OSTrustInsights.logConsumption(decision, of: operation, delivered: result.report != nil)
        }
      }
    }

    deinit {
      self.report(.notNeeded)
    }

    @Sendable fileprivate func risk(
      waitingUpTo timeout: Duration
    ) async -> CoachingRisk {
      if case .pending(.none) = self.state.get() {
        await self.waitForEvaluation(upTo: timeout)
      }

      return self.state.access { (state: inout State) -> CoachingRisk in
        switch state {
        case .ready(let result):
          return result.risk

        case .pending(.none):
          // The result came too late to be used, it will be reported as an error once it arrives.
          state = .pending(decision: .error)
          Diagnostics.logger.info(
            "Trust Insights \(String(describing: self.operation), privacy: .private) evaluation timed out"
          )
          return .noSignal

        case .pending(.some), .finished:
          return .noSignal
        }
      }
    }

    @Sendable fileprivate func report(
      _ consumption: Consumption
    ) {
      let report: (@Sendable (Consumption) -> Void)? = self.state.access {
        (state: inout State) -> (@Sendable (Consumption) -> Void)? in
        switch state {
        case .ready(let result):
          state = .finished
          OSTrustInsights.logConsumption(consumption, of: self.operation, delivered: result.report != nil)
          return result.report

        case .pending(.none):
          state = .pending(decision: consumption)
          return .none

        case .pending(.some), .finished:
          return .none
        }
      }
      report?(consumption)
    }

    /// Returns when the evaluation finishes, the timeout passes or the waiting task is cancelled,
    /// whichever comes first. The evaluation itself keeps running, its result is still reported.
    private func waitForEvaluation(
      upTo timeout: Duration
    ) async {
      let evaluation: Task<Void, Never> = self.evaluation
      let waiting: CriticalState<CheckedContinuation<Void, Never>?> = .init(.none)
      let timer: CriticalState<Task<Void, Never>?> = .init(.none)

      @Sendable func finishWaiting() {
        timer.exchange(with: .none)?.cancel()
        waiting.exchange(with: .none)?.resume()
      }

      await withTaskCancellationHandler {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
          waiting.set(continuation)
          timer.set(
            Task<Void, Never> {
              try? await Task.sleep(for: timeout)
              finishWaiting()
            }
          )
          Task<Void, Never> {
            await evaluation.value
            finishWaiting()
          }
          // The cancellation handler runs before the continuation is stored when already cancelled.
          if Task.isCancelled {
            finishWaiting()
          }
        }
      } onCancel: {
        finishWaiting()
      }
    }
  }
}

extension OSTrustInsights {

  /// `delivered` is `false` when there was no system result to report the consumption for.
  fileprivate static func logConsumption(
    _ consumption: Consumption,
    of operation: Operation,
    delivered: Bool
  ) {
    Diagnostics.logger.info(
      """
      Trust Insights \(String(describing: operation), privacy: .private) \
      consumption: \(String(describing: consumption), privacy: .private), \
      \(delivered ? "delivered" : "nothing to deliver", privacy: .private)
      """
    )
  }
}

#if canImport(TrustInsights)
extension OSTrustInsights {

  /// Wraps the system assessment, which is not known to be `Sendable`.
  /// It is only read once and then used to report consumption.
  @available(iOS 27.0, *)
  fileprivate final class CoachingAssessment: @unchecked Sendable {

    private let assessment: InsightEvaluation<IsLikelyBeingCoachedInsight>

    fileprivate init(
      _ assessment: InsightEvaluation<IsLikelyBeingCoachedInsight>
    ) {
      self.assessment = assessment
    }

    fileprivate func risk() throws -> CoachingRisk {
      switch try self.assessment.insight.outcome.get() {
      case .unknown:
        return .noSignal

      case .medium:
        return .medium

      case .high:
        return .high

      @unknown default:
        return .noSignal
      }
    }

    @Sendable fileprivate func report(
      _ consumption: Consumption
    ) {
      switch consumption {
      case .unchangedFriction:
        self.assessment.reportConsumption(.usedUnchangedFriction)

      case .increasedFriction:
        self.assessment.reportConsumption(.usedIncreasedFriction)

      case .notNeeded:
        self.assessment.reportConsumption(.notUsedNotNeeded)

      case .error:
        self.assessment.reportConsumption(.notUsedError)
      }
    }
  }
}
#endif

#if DEBUG && targetEnvironment(simulator)
extension OSTrustInsights {

  /// Trust Insights does not work in the simulator, this implementation stands in for the framework.
  /// The outcome is read from the same launch argument as the system override on a device,
  /// e.g. `-TrustInsights.IsLikelyBeingCoachedValue high`.
  /// Supported values: `high`, `medium`, `unknown` (default) and `unavailable`.
  fileprivate static var simulated: Self {
    .evaluating(with: OSTrustInsights.simulatedEvaluation(_:))
  }

  private static func simulatedEvaluation(
    _ operation: Operation
  ) async -> EvaluationResult {
    Diagnostics.logger.info(
      "Using Trust Insights simulation for evaluation."
    )
    let outcome: String? = UserDefaults.standard.string(forKey: "TrustInsights.IsLikelyBeingCoachedValue")
    let risk: CoachingRisk
    switch outcome {
    case "high":
      risk = .high

    case "medium":
      risk = .medium

    case "unavailable":
      return .unavailable

    case "unknown", .none:
      risk = .noSignal

    case .some(let unsupported):
      Diagnostics.logger.error(
        "Trust Insights simulation does not support \(unsupported, privacy: .private), using unknown"
      )
      risk = .noSignal
    }

    return .init(
      risk: risk,
      // There is no system to deliver to, the session logs the consumption.
      report: { _ in /* NOP */ }
    )
  }
}
#endif

extension FeaturesRegistry {

  internal mutating func useOSTrustInsights() {
    #if DEBUG && targetEnvironment(simulator)
    self.use(
      OSTrustInsights.simulated
    )
    #else
    self.use(
      OSTrustInsights.live
    )
    #endif
  }
}
