import Foundation

struct Component: Codable, Identifiable, Hashable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case powder = "Powder", stock = "Stock", fixed = "Fixed volume"
        var id: String { rawValue }
    }

    var id = UUID()
    var name = ""
    var kind = Kind.stock
    /// g/mol
    var mw: Double?
    var stock: Double?
    var stockUnit = ConcUnit.M
    var goal: Double?
    var goalUnit = ConcUnit.mM
    /// µL per reaction, for a fixed volume
    var microlitres: Double?
    /// goes into each tube on its own, not into the master mix
    var separate = false

    var needsWeight: Bool {
        switch kind {
        case .powder: return goalUnit.dimension == .molar
        case .stock: return stockUnit.needsWeight(with: goalUnit)
        case .fixed: return false
        }
    }

    /// What goes into `litres` of the finished solution
    func amount(in litres: Double) -> Amount? {
        switch kind {
        case .fixed:
            return microlitres.map { .litres($0 * 1e-6) }
        case .stock:
            guard let stock, stock > 0, let goal, let wanted = goalUnit.amount(goal, in: stockUnit, mw: mw) else { return nil }
            return .litres(litres * wanted / (stock * stockUnit.base))
        case .powder:
            guard let goal else { return nil }
            // 1 % w/v is 10 g/L
            if goalUnit == .percent { return .grams(goal * 10 * litres) }
            return goalUnit.amount(goal, in: .mgPerML, mw: mw).map { .grams($0 * litres) }
        }
    }

    /// "4 M → 150 mM"
    var summary: String {
        func text(_ x: Double?, _ unit: ConcUnit) -> String { "\(x.map(Num.plain) ?? "?") \(unit.rawValue)" }
        switch kind {
        case .fixed: return "\(microlitres.map(Num.plain) ?? "?") µL each"
        case .stock: return "\(text(stock, stockUnit)) → \(text(goal, goalUnit))"
        case .powder: return "Powder → \(text(goal, goalUnit))"
        }
    }
}

/// A buffer, or a master mix
struct Recipe: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case buffer, mix }

    var id = UUID()
    var kind: Kind
    var name = ""
    var note = ""
    /// the whole buffer, or one reaction
    var volume: Double?
    var volumeUnit: VolumeUnit
    var reactions = 1
    /// percent on top, for what stays in the tips
    var extra = 0.0
    var components: [Component] = []

    init(kind: Kind, name: String = "", volume: Double, unit: VolumeUnit) {
        self.kind = kind
        self.name = name
        self.volume = volume
        volumeUnit = unit
        if kind == .mix { reactions = 8; extra = 10 }
    }

    struct Line: Identifiable, Equatable {
        var id: UUID
        var name: String, summary: String
        /// for the buffer or for one reaction; nil if something is not filled in
        var each: Amount?
        /// for the whole master mix; nil if added to each tube on its own
        var mix: Amount?
        var separate = false
    }

    struct Plan: Equatable {
        var lines: [Line] = []
        /// litres for the buffer or for one reaction
        var water = 0.0
        var waterInMix = 0.0
        /// litres of master mix into each tube
        var perTube = 0.0
        var mixTotal = 0.0
        var incomplete = false
        /// the components alone need more than the volume
        var overfull = false
    }

    /// How many reactions the master mix is made for
    var factor: Double { kind == .mix ? Double(max(reactions, 1)) * (1 + extra / 100) : 1 }

    var plan: Plan {
        var plan = Plan()
        guard let volume, volume > 0 else { plan.incomplete = true; return plan }
        let litres = volume * volumeUnit.litres
        var used = 0.0, apart = 0.0
        for c in components {
            let each = c.amount(in: litres)
            var mix: Amount?
            let separate = kind == .mix && c.separate
            switch each {
            case .litres(let l)?:
                used += l
                if separate { apart += l } else { mix = .litres(l * factor) }
            case .grams(let g)?: mix = separate ? nil : .grams(g * factor)
            case nil: plan.incomplete = true
            }
            plan.lines.append(Line(id: c.id, name: c.name, summary: c.summary, each: each, mix: mix, separate: separate))
        }
        plan.overfull = used > litres * (1 + 1e-9)
        plan.water = max(0, litres - used)
        plan.waterInMix = plan.water * factor
        plan.perTube = max(0, litres - apart)
        plan.mixTotal = plan.perTube * factor
        return plan
    }

    /// Examples to start from
    static var examples: [Recipe] {
        var buffer = Recipe(kind: .buffer, name: "Example HEPES buffer", volume: 500, unit: .mL)
        buffer.note = "Set the pH before filling up to the final volume."
        buffer.components = [
            Component(name: "HEPES", stock: 1, goal: 20),
            Component(name: "NaCl", stock: 4, goal: 150),
            Component(name: "TCEP·HCl", kind: .powder, mw: 286.65, goal: 1),
        ]
        var mix = Recipe(kind: .mix, name: "Example PCR", volume: 50, unit: .uL)
        mix.components = [
            Component(name: "Polymerase mix 2×", stock: 2, stockUnit: .fold, goal: 1, goalUnit: .fold),
            Component(name: "Forward primer", stock: 10, stockUnit: .uM, goal: 0.5, goalUnit: .uM),
            Component(name: "Reverse primer", stock: 10, stockUnit: .uM, goal: 0.5, goalUnit: .uM),
            Component(name: "Template", kind: .fixed, microlitres: 1, separate: true),
        ]
        return [buffer, mix]
    }
}

/// Common powders with their molecular weights in g/mol
enum Reagent {
    static let all: [(name: String, mw: Double)] = [
        ("CaCl₂·2H₂O", 147.01), ("DTT", 154.25), ("EDTA·Na₂·2H₂O", 372.24), ("Glycine", 75.07), ("HEPES", 238.30),
        ("Imidazole", 68.08), ("KCl", 74.55), ("KH₂PO₄", 136.09), ("MgCl₂·6H₂O", 203.30), ("Na₂HPO₄", 141.96),
        ("NaCl", 58.44), ("NaH₂PO₄·H₂O", 137.99), ("Sucrose", 342.30), ("TCEP·HCl", 286.65), ("Tris base", 121.14), ("Urea", 60.06),
    ]
}
