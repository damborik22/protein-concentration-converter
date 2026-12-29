import Foundation

/// Every concentration unit the tools know. People choose which of them are shown.
enum ConcUnit: String, Codable, CaseIterable, Identifiable {
    case ngPerUL = "ng/µL", ugPerML = "µg/mL", mgPerML = "mg/mL"
    case pM, nM, uM = "µM", mM, M
    case fold = "×", percent = "%", uPerUL = "U/µL", uPerML = "U/mL"

    enum Dimension: Equatable { case mass, molar, fold, percent, activity }

    var id: String { rawValue }

    var dimension: Dimension {
        switch self {
        case .ngPerUL, .ugPerML, .mgPerML: return .mass
        case .pM, .nM, .uM, .mM, .M: return .molar
        case .fold: return .fold
        case .percent: return .percent
        case .uPerUL, .uPerML: return .activity
        }
    }

    /// g/L, mol/L, ×, % or U/mL in one unit
    var base: Double {
        switch self {
        case .ngPerUL, .ugPerML: return 1e-3
        case .mgPerML, .M, .fold, .percent, .uPerML: return 1
        case .pM: return 1e-12
        case .nM: return 1e-9
        case .uM: return 1e-6
        case .mM: return 1e-3
        case .uPerUL: return 1e3
        }
    }

    /// Whether the two can only be compared with a molecular weight
    func needsWeight(with other: ConcUnit) -> Bool {
        (dimension == .mass && other.dimension == .molar) || (dimension == .molar && other.dimension == .mass)
    }

    /// `value` in this unit, as the base of the other unit's dimension. Nil if they cannot be compared.
    func amount(_ value: Double, in other: ConcUnit, mw: Double?) -> Double? {
        if dimension == other.dimension { return value * base }
        guard needsWeight(with: other), let mw, mw > 0 else { return nil }
        return dimension == .mass ? value * base / mw : value * base * mw
    }
}

enum VolumeUnit: String, Codable, CaseIterable, Identifiable {
    case nL, uL = "µL", mL, L
    var id: String { rawValue }
    var litres: Double {
        switch self {
        case .nL: return 1e-9
        case .uL: return 1e-6
        case .mL: return 1e-3
        case .L: return 1
        }
    }
}

enum Amount: Equatable {
    case grams(Double), litres(Double)

    /// Four digits, in the largest unit that leaves a number above one: "18.75 mL"
    func text(volumes: [VolumeUnit] = VolumeUnit.allCases) -> String {
        switch self {
        case .grams(let g):
            return Self.pick(g, [("g", 1), ("mg", 1e-3), ("µg", 1e-6)])
        case .litres(let l):
            let units = volumes.isEmpty ? VolumeUnit.allCases : volumes
            return Self.pick(l, units.sorted { $0.litres > $1.litres }.map { ($0.rawValue, $0.litres) })
        }
    }

    private static func pick(_ x: Double, _ units: [(String, Double)]) -> String {
        // a hair of tolerance, so that 0.99999999 mL is still 1 mL
        let unit = units.first { x / $0.1 >= 0.99999 } ?? units[units.count - 1]
        return "\(Num.format(x / unit.1, digits: 4)) \(unit.0)"
    }
}

/// What the keypad does to the text of a number
enum Key: Hashable {
    case digit(Int), point, delete, clear

    /// With `replacing`, a digit starts a new number instead of extending the old one.
    func applied(to text: String, replacing: Bool = false) -> String {
        let old = text.filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")
        let start = replacing ? "" : old
        switch self {
        case .digit(let d):
            guard start.count < 12 else { return start }
            return start == "0" ? "\(d)" : start + "\(d)"
        case .point:
            guard start.count < 12, !start.contains(".") else { return start }
            return (start.isEmpty ? "0" : start) + "."
        case .delete: return old.count > 1 ? String(old.dropLast()) : "0"
        case .clear: return "0"
        }
    }
}
