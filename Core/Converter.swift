import Foundation

enum MassUnit: String, Codable, CaseIterable, Identifiable {
    case ugPerML = "µg/mL", mgPerML = "mg/mL"
    var id: String { rawValue }
    /// grams per litre in one unit
    var gramsPerLitre: Double { self == .ugPerML ? 1e-3 : 1 }
}

enum MolarUnit: String, Codable, CaseIterable, Identifiable {
    case nM, uM = "µM", mM
    var id: String { rawValue }
    /// mol/L in one unit
    var molar: Double {
        switch self {
        case .nM: return 1e-9
        case .uM: return 1e-6
        case .mM: return 1e-3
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

    /// Five significant digits, never in exponent form.
    static func format(_ x: Double) -> String {
        guard x.isFinite else { return "" }
        return plain(Double(String(format: "%.4e", x)) ?? x)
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

    enum Key: Hashable { case digit(Int), point, delete, clear }

    /// Makes the other field the one being typed into. The quantity stays exactly the same.
    mutating func activate(_ side: Source) {
        guard side != source, let mw, let amount else { return }
        self.amount = side == .molar ? amount / mw : amount * mw
        source = side
    }

    /// One key on the keypad. With `replacing`, a digit starts a new number instead of extending the old one.
    mutating func press(_ key: Key, replacing: Bool = false) {
        let old = (source == .mass ? massText : molarText).filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")
        var text = replacing ? "" : old
        switch key {
        case .digit(let d):
            guard text.count < 12 else { return }
            text = text == "0" ? "\(d)" : text + "\(d)"
        case .point:
            guard text.count < 12, !text.contains(".") else { return }
            text = (text.isEmpty ? "0" : text) + "."
        case .delete: text = String(old.dropLast())
        case .clear: text = ""
        }
        type(text.isEmpty ? "0" : text)
    }

    /// Replaces the number in the active field
    mutating func type(_ text: String) {
        if source == .mass { setMass(text) } else { setMolar(text) }
    }
}
