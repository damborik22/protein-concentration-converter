import Foundation

enum MassUnit: String, Codable, CaseIterable, Identifiable {
    case ngPerUL = "ng/µL", ugPerML = "µg/mL", mgPerML = "mg/mL"
    var id: String { rawValue }
    /// grams per litre in one unit
    var gramsPerLitre: Double { self == .mgPerML ? 1 : 1e-3 }
}

enum MolarUnit: String, Codable, CaseIterable, Identifiable {
    case pM, nM, uM = "µM", mM, M
    var id: String { rawValue }
    /// mol/L in one unit
    var molar: Double {
        switch self {
        case .pM: return 1e-12
        case .nM: return 1e-9
        case .uM: return 1e-6
        case .mM: return 1e-3
        case .M: return 1
        }
    }
}

enum Num {
    /// Reads what a person types: comma or dot as the decimal mark, spaces ignored.
    /// Zero and positive numbers only; anything else is nil.
    static func parse(_ text: String) -> Double? {
        let s = String(text.filter { !$0.isWhitespace }).replacingOccurrences(of: ",", with: ".")
        guard s.range(of: #"^([0-9]+\.?[0-9]*|\.[0-9]+)([eE]-?[0-9]+)?$"#, options: .regularExpression) != nil,
              let v = Double(s), v.isFinite else { return nil }
        return v
    }

    /// Five significant digits unless told otherwise, never in exponent form.
    static func format(_ x: Double, digits: Int = 5) -> String {
        guard x.isFinite else { return "" }
        return plain(Double(String(format: "%.\(digits - 1)e", x)) ?? x)
    }

    /// All digits of the number, without exponent or trailing ".0".
    static func plain(_ x: Double) -> String {
        if x == 0 { return "0" }
        let s = Decimal(string: String(x), locale: Locale(identifier: "en_US_POSIX")).map { "\($0)" } ?? String(x)
        return s.hasSuffix(".0") ? String(s.dropLast(2)) : s
    }

    /// 12345.67 -> "12 345.67"
    static func grouped(_ x: Double) -> String {
        let parts = plain(x).split(separator: ".", maxSplits: 1)
        var out = ""
        let whole = Array(parts[0])
        for (i, c) in whole.enumerated() {
            if i > 0, (whole.count - i) % 3 == 0 { out.append("\u{00A0}") }
            out.append(c)
        }
        return parts.count > 1 ? out + "." + parts[1] : out
    }
}

/// The two linked fields. The one typed into last is the source; the other follows.
/// The source quantity is kept unrounded, so changing units back and forth loses nothing.
struct Converter: Codable, Equatable {
    enum Source: String, Codable { case mass, molar }

    private(set) var mwText = "66430"
    private(set) var massText = "1"
    private(set) var molarText = ""
    private(set) var massUnit = MassUnit.mgPerML
    private(set) var molarUnit = MolarUnit.uM
    private(set) var source = Source.mass
    /// g/L when the source is mass, mol/L when it is molar
    private var amount: Double? = 1

    init() { refreshOther() }

    /// Molecular weight in Da, nil unless above zero
    var mw: Double? {
        guard let v = Num.parse(mwText), v > 0 else { return nil }
        return v
    }

    mutating func setMW(_ text: String) {
        mwText = text
        refreshOther()
    }

    mutating func setMass(_ text: String) {
        massText = text
        source = .mass
        amount = Num.parse(text).map { $0 * massUnit.gramsPerLitre }
        refreshOther()
    }

    mutating func setMolar(_ text: String) {
        molarText = text
        source = .molar
        amount = Num.parse(text).map { $0 * molarUnit.molar }
        refreshOther()
    }

    mutating func setMassUnit(_ unit: MassUnit) {
        guard unit != massUnit else { return }
        massUnit = unit
        if source == .mass, let amount { massText = Num.format(amount / unit.gramsPerLitre) }
        refreshOther()
    }

    mutating func setMolarUnit(_ unit: MolarUnit) {
        guard unit != molarUnit else { return }
        molarUnit = unit
        if source == .molar, let amount { molarText = Num.format(amount / unit.molar) }
        refreshOther()
    }

    /// The field that was not typed into
    private mutating func refreshOther() {
        switch source {
        case .mass:
            if let mw, let amount { molarText = Num.format(amount / mw / molarUnit.molar) } else { molarText = "" }
        case .molar:
            if let mw, let amount { massText = Num.format(amount * mw / massUnit.gramsPerLitre) } else { massText = "" }
        }
    }

    // MARK: Keypad

    /// Makes the other field the one being typed into. The quantity stays exactly the same.
    mutating func activate(_ side: Source) {
        guard side != source, let mw, let amount else { return }
        self.amount = side == .molar ? amount / mw : amount * mw
        source = side
    }

    mutating func press(_ key: Key, replacing: Bool = false) {
        type(key.applied(to: source == .mass ? massText : molarText, replacing: replacing))
    }

    /// Replaces the number in the active field
    mutating func type(_ text: String) {
        if source == .mass { setMass(text) } else { setMolar(text) }
    }
}
