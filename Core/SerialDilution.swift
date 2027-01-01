import Foundation

/// The same dilution from tube to tube
struct SerialDilution: Codable, Equatable {
    enum Field: String, Codable { case start, factor, tubes, volume }

    struct Plan: Equatable {
        /// litres carried from each tube to the next
        var transfer: Double
        /// litres of buffer in every tube but the first
        var buffer: Double
        /// litres of the strongest solution in tube 1
        var first: Double
        /// of each tube, in the base of the unit
        var concentrations: [Double]
        var isTiny: Bool { transfer < Dilution.smallest }
        var bufferTotal: Double { buffer * Double(concentrations.count - 1) }
    }

    enum Outcome: Equatable { case incomplete, weakFactor, tubeCount, ok(Plan) }

    static let most = 24

    var startText = "10", factorText = "2", tubesText = "8", volumeText = "100"
    var unit = ConcUnit.uM
    var volumeUnit = VolumeUnit.uL
    var field = Field.start

    subscript(field: Field) -> String {
        get {
            switch field {
            case .start: return startText
            case .factor: return factorText
            case .tubes: return tubesText
            case .volume: return volumeText
            }
        }
        set {
            switch field {
            case .start: startText = newValue
            case .factor: factorText = newValue
            case .tubes: tubesText = newValue
            case .volume: volumeText = newValue
            }
        }
    }

    /// `volume` is what stays in each tube; the last one keeps the transfer on top of it.
    var outcome: Outcome {
        guard let start = Num.parse(startText), let factor = Num.parse(factorText), let tubes = Num.parse(tubesText),
              let v = Num.parse(volumeText), start > 0, factor > 0, tubes > 0, v > 0 else { return .incomplete }
        guard factor > 1 else { return .weakFactor }
        guard tubes == tubes.rounded(), tubes >= 2, tubes <= Double(Self.most) else { return .tubeCount }
        let volume = v * volumeUnit.litres
        let transfer = volume / (factor - 1)
        return .ok(Plan(transfer: transfer, buffer: volume, first: volume + transfer,
                        concentrations: (0..<Int(tubes)).map { start * unit.base / pow(factor, Double($0)) }))
    }

    /// "78.13 nM": four digits, in the largest unit no larger than the chosen one that leaves a number above one
    func text(_ amount: Double, units: [ConcUnit]) -> String {
        let usable = (units.filter { $0.dimension == unit.dimension && $0.base < unit.base } + [unit]).sorted { $0.base > $1.base }
        let best = usable.first { amount / $0.base >= 0.99999 } ?? usable[usable.count - 1]
        return "\(Num.format(amount / best.base, digits: 4)) \(best.rawValue)"
    }

    /// For a lab book
    func report(_ plan: Plan, units: [ConcUnit], volumes: [VolumeUnit]) -> String {
        let volume = { Amount.litres($0).text(volumes: volumes) }
        let steps = "Tube 1: \(volume(plan.first)) at \(text(plan.concentrations[0], units: units)). "
            + "Tubes 2 to \(plan.concentrations.count): \(volume(plan.buffer)) buffer. Move \(volume(plan.transfer)) from tube to tube."
        return ([steps] + plan.concentrations.enumerated().map { "\($0.offset + 1)\t\(text($0.element, units: units))" }).joined(separator: "\n")
    }
}
