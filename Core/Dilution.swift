import Foundation

/// C1 · V1 = C2 · V2
struct Dilution: Codable, Equatable {
    enum Field: String, Codable, CaseIterable { case stock, target, volume }

    struct Result: Equatable {
        /// litres
        var stock: Double, diluent: Double, total: Double
        /// how many times weaker the target is
        var fold: Double
        /// "dilute the stock 1:10 first, then take this much", when the stock volume is too small to pipette
        var first: Step?
        struct Step: Equatable { var fold: Int; var volume: Double }
        var isTiny: Bool { stock < Dilution.smallest }
    }

    enum Outcome: Equatable { case incomplete, needsWeight, mismatch, tooStrong, ok(Result) }

    /// Below 1 µL pipetting is unreliable
    static let smallest = 0.99999e-6

    var stockText = "10", targetText = "1", volumeText = "100"
    private(set) var stockUnit = ConcUnit.mgPerML
    var targetUnit = ConcUnit.mgPerML
    var volumeUnit = VolumeUnit.uL
    /// the volume is the stock at hand, not the final volume
    var fromStock = false
    var field = Field.stock

    /// The target follows the stock's unit; it can be changed afterwards.
    mutating func setStockUnit(_ unit: ConcUnit) {
        stockUnit = unit
        targetUnit = unit
    }

    subscript(field: Field) -> String {
        get {
            switch field {
            case .stock: return stockText
            case .target: return targetText
            case .volume: return volumeText
            }
        }
        set {
            switch field {
            case .stock: stockText = newValue
            case .target: targetText = newValue
            case .volume: volumeText = newValue
            }
        }
    }

    func outcome(mw: Double?) -> Outcome {
        guard let c1 = Num.parse(stockText), let c2 = Num.parse(targetText), let v = Num.parse(volumeText),
              c1 > 0, c2 > 0, v > 0 else { return .incomplete }
        guard let target = targetUnit.amount(c2, in: stockUnit, mw: mw) else {
            return targetUnit.needsWeight(with: stockUnit) ? .needsWeight : .mismatch
        }
        let fold = c1 * stockUnit.base / target
        guard fold > 1 - 1e-9 else { return .tooStrong }
        let volume = v * volumeUnit.litres
        let stock = fromStock ? volume : volume / fold
        let total = fromStock ? volume * fold : volume
        var result = Result(stock: stock, diluent: max(0, total - stock), total: total, fold: fold)
        if result.isTiny, !fromStock, let f = [10, 100, 1000].first(where: { stock * Double($0) >= Self.smallest && Double($0) <= fold }) {
            result.first = .init(fold: f, volume: stock * Double(f))
        }
        return .ok(result)
    }
}

/// Repeated measurements of one sample
struct Readings: Codable, Equatable {
    var values: [Double] = []
    var unit = ConcUnit.mgPerML
    var entry = "0"

    mutating func add() {
        guard let v = Num.parse(entry), v > 0 else { return }
        values.append(v)
        entry = "0"
    }

    var mean: Double? { values.isEmpty ? nil : values.reduce(0, +) / Double(values.count) }

    /// Sample standard deviation (n − 1)
    var sd: Double? {
        guard let mean, values.count > 1 else { return nil }
        return (values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count - 1)).squareRoot()
    }

    /// SD as a percentage of the mean
    var cv: Double? {
        guard let mean, let sd, mean > 0 else { return nil }
        return sd / mean * 100
    }
}
