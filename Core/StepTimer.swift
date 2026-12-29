import Foundation

/// Timers that belong together, run one after another
struct TimerProtocol: Codable, Identifiable, Hashable {
    struct Step: Codable, Identifiable, Hashable {
        var id = UUID()
        var name = ""
        var seconds = 60
    }

    var id = UUID()
    var name = ""
    var steps: [Step] = []

    static var heatShock: TimerProtocol {
        TimerProtocol(name: "Heat shock", steps: [
            Step(name: "Cells and DNA on ice", seconds: 30 * 60),
            Step(name: "Heat shock, 42 °C", seconds: 45),
            Step(name: "Back on ice", seconds: 2 * 60),
            Step(name: "Recovery, 37 °C", seconds: 60 * 60),
        ])
    }

    static func clock(_ seconds: Int) -> String {
        let s = abs(seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// A protocol in progress. The next step starts when the person says so, because moving the tubes takes a moment.
struct TimerRun: Codable, Equatable {
    /// a copy, so that editing the protocol does not disturb the run
    var plan: TimerProtocol
    private(set) var index = 0
    private(set) var ends: Date

    init?(_ plan: TimerProtocol, now: Date = .now) {
        guard let first = plan.steps.first else { return nil }
        self.plan = plan
        ends = now.addingTimeInterval(Double(first.seconds))
    }

    var step: TimerProtocol.Step { plan.steps[index] }
    var following: TimerProtocol.Step? { index + 1 < plan.steps.count ? plan.steps[index + 1] : nil }

    /// Whole seconds left; negative once the step is over
    func left(at now: Date) -> Int { Int(ends.timeIntervalSince(now).rounded(.up)) }

    mutating func go(to index: Int, now: Date = .now) {
        guard plan.steps.indices.contains(index) else { return }
        self.index = index
        ends = now.addingTimeInterval(Double(step.seconds))
    }
}
