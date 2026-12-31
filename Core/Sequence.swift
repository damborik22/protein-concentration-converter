import Foundation

/// A protein sequence as pasted, and what ExPASy's ProtParam computes from it.
/// Methods: https://web.expasy.org/protparam/protparam-doc.html
struct ProteinSequence: Equatable {
    /// one-letter codes, capitals, only the 20 standard amino acids
    let residues: [Character]

    var count: Int { residues.count }
    var text: String { String(residues) }

    // MARK: Reading

    struct Input: Equatable {
        /// from the FASTA line, if there is one
        var name: String?
        var residues: [Character] = []
        /// the first letters that are no standard amino acid, with their position from 1
        var unknown: [Unknown] = []
        /// another FASTA entry follows; only the first is read
        var hasMore = false
        struct Unknown: Equatable { var letter: Character; var position: Int }

        var sequence: ProteinSequence? {
            unknown.isEmpty && !residues.isEmpty ? ProteinSequence(residues: residues) : nil
        }

        /// Only A, C, G and T: most likely a gene
        var looksLikeDNA: Bool { residues.count >= 20 && residues.allSatisfy { "ACGT".contains($0) } }
    }

    /// Reads plain or FASTA text. Spaces, numbers and a stop at the end are left out.
    static func read(_ text: String) -> Input {
        var out = Input()
        var body = ""
        for line in text.components(separatedBy: .newlines) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix(">") {
                if out.name != nil || !body.isEmpty { out.hasMore = true; break }
                out.name = title(String(line.dropFirst()))
            } else {
                body += line
            }
        }
        body = body.filter { !$0.isWhitespace && !"0123456789-.".contains($0) }.uppercased()
        while body.hasSuffix("*") { body.removeLast() }
        for letter in body {
            if table[letter] == nil { out.unknown.append(.init(letter: letter, position: out.residues.count + 1)) }
            out.residues.append(letter)
        }
        return out
    }

    /// "sp|P00698|LYSC_CHICK Lysozyme C OS=Gallus gallus" -> "Lysozyme C"
    private static func title(_ line: String) -> String {
        var s = line.trimmingCharacters(in: .whitespaces)
        if let r = s.range(of: " OS=") { s = String(s[..<r.lowerBound]) }
        let parts = s.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
        if parts.count == 3, ["sp", "tr"].contains(parts[0]) {
            let last = String(parts[2])
            s = last.firstIndex(of: " ").map { String(last[last.index(after: $0)...]) } ?? last
        }
        return Protein.clean(s)
    }

    // MARK: Parts

    /// Residues first...last, counted from 1
    func part(_ first: Int, _ last: Int) -> ProteinSequence? {
        guard first >= 1, last <= count, first <= last else { return nil }
        return ProteinSequence(residues: Array(residues[(first - 1)..<last]))
    }

    struct Site: Equatable, Hashable {
        var protease: String
        /// the last residue before the cut, from 1
        var after: Int
    }

    private static let proteases: [(name: String, pattern: String, cut: Int)] = [
        ("TEV", "ENLYFQ", 6), ("HRV 3C", "LEVLFQGP", 6), ("Thrombin", "LVPRG", 4),
        ("Factor Xa", "I[ED]GR", 4), ("Enterokinase", "DDDDK", 5), ("SUMO (Ulp1)", "EQIGG", 5),
    ]

    /// Where the proteases that remove tags cut, in order
    var sites: [Site] {
        let text = self.text
        var out: [Site] = []
        for p in Self.proteases {
            var from = text.startIndex
            while let r = text.range(of: p.pattern, options: .regularExpression, range: from..<text.endIndex) {
                let after = text.distance(from: text.startIndex, to: r.lowerBound) + p.cut
                if after < count { out.append(Site(protease: p.name, after: after)) }
                from = text.index(after: r.lowerBound)
            }
        }
        return out.sorted { $0.after < $1.after }
    }

    /// The longer side of a cut, which is the protein without its tag
    func kept(_ site: Site) -> ClosedRange<Int> {
        site.after * 2 > count ? 1...site.after : (site.after + 1)...count
    }

    // MARK: Results

    func number(of letters: String) -> Int { residues.reduce(0) { $0 + (letters.contains($1) ? 1 : 0) } }

    /// Average mass, Da
    var weight: Double { residues.reduce(18.01524) { $0 + Self.table[$1]!.mass } }

    /// M⁻¹ cm⁻¹ at 280 nm in water. With every pair of cysteines bridged, or with none.
    func extinction(bridged: Bool) -> Double {
        Double(number(of: "Y") * 1490 + number(of: "W") * 5500 + (bridged ? number(of: "C") / 2 * 125 : 0))
    }

    /// Absorbance of 1 mg/mL in 1 cm
    func absorbance(bridged: Bool) -> Double { extinction(bridged: bridged) / weight }

    /// Net charge, with the pK values of Bjellqvist
    func charge(pH: Double) -> Double {
        let nTerm: [Character: Double] = ["A": 7.59, "M": 7.0, "S": 6.93, "P": 8.36, "T": 6.82, "V": 7.44, "E": 7.7]
        let cTerm: [Character: Double] = ["D": 4.55, "E": 4.75]
        func plus(_ pK: Double) -> Double { 1 / (1 + pow(10, pH - pK)) }
        func minus(_ pK: Double) -> Double { 1 / (1 + pow(10, pK - pH)) }
        let n = { Double(number(of: $0)) }
        let positive = plus(nTerm[residues[0]] ?? 7.5) + n("K") * plus(10) + n("R") * plus(12) + n("H") * plus(5.98)
        let negative = minus(cTerm[residues[count - 1]] ?? 3.55) + n("D") * minus(4.05) + n("E") * minus(4.45)
            + n("C") * minus(9) + n("Y") * minus(10)
        return positive - negative
    }

    var isoelectricPoint: Double {
        var low = 0.0, high = 14.0
        for _ in 0..<40 {
            let middle = (low + high) / 2
            if charge(pH: middle) > 0 { low = middle } else { high = middle }
        }
        return (low + high) / 2
    }

    /// Under 40 is predicted to be stable. Nil for a single residue.
    var instability: Double? {
        guard count > 1 else { return nil }
        let index = residues.map { Self.table[$0]!.index }
        return 10 / Double(count) * zip(index, index.dropFirst()).reduce(0) { $0 + Self.pairs[$1.0 * 20 + $1.1] }
    }

    var aliphatic: Double {
        let n = { Double(number(of: $0)) }
        return 100 * (n("A") + 2.9 * n("V") + 3.9 * n("IL")) / Double(count)
    }

    /// Grand average of hydropathy (Kyte and Doolittle)
    var gravy: Double { residues.reduce(0) { $0 + Self.table[$1]!.hydropathy } / Double(count) }

    /// "C613H959N193O185S10"
    var formula: String {
        var sum = [0, 2, 0, 1, 0]
        for r in residues { for (i, n) in Self.table[r]!.atoms.enumerated() { sum[i] += n } }
        return zip(["C", "H", "N", "O", "S"], sum).filter { $0.1 > 0 }.map { "\($0)\($1)" }.joined()
    }

    struct HalfLife: Equatable { var mammal, yeast, coli: String }

    /// N-end rule, by the first residue
    var halfLife: HalfLife {
        let t = Self.table[residues[0]]!.halfLife
        return .init(mammal: t.0, yeast: t.1, coli: t.2)
    }

    struct Share: Equatable, Identifiable {
        var letter: Character, name: String, count: Int, percent: Double
        var id: Character { letter }
    }

    var composition: [Share] {
        Self.order.map { letter in
            let n = residues.filter { $0 == letter }.count
            return Share(letter: letter, name: Self.table[letter]!.name, count: n, percent: 100 * Double(n) / Double(count))
        }
    }

    /// For a lab book
    func report(name: String?) -> String {
        let e = [true, false].map { Num.plain(extinction(bridged: $0)) }
        return """
        \(name.map { $0 + "\n" } ?? "")Amino acids: \(count)
        Molecular weight: \(String(format: "%.1f", weight)) Da
        Theoretical pI: \(String(format: "%.2f", isoelectricPoint))
        Extinction coefficient at 280 nm: \(e[1]) M-1 cm-1 (reduced), \(e[0]) M-1 cm-1 (cystines)
        Abs 0.1 %: \(String(format: "%.3f", absorbance(bridged: false))) (reduced), \(String(format: "%.3f", absorbance(bridged: true))) (cystines)
        Instability index: \(instability.map { String(format: "%.2f", $0) } ?? "-")
        Aliphatic index: \(String(format: "%.2f", aliphatic))
        GRAVY: \(String(format: "%.3f", gravy))
        Formula: \(formula)

        \(text)
        """
    }

    // MARK: Tables

    private struct Residue {
        var index: Int, name: String, mass: Double, hydropathy: Double
        /// C, H, N, O, S without the water lost in the bond
        var atoms: [Int]
        /// mammal, yeast, E. coli
        var halfLife: (String, String, String)
    }

    private static let order: [Character] = Array("ACDEFGHIKLMNPQRSTVWY")

    private static let table: [Character: Residue] = {
        let long = "> 20 h", ten = "> 10 h"
        let rows: [(String, Double, Double, [Int], (String, String, String))] = [
            ("Ala", 71.0788, 1.8, [3, 5, 1, 1, 0], ("4.4 h", long, ten)),
            ("Cys", 103.1388, 2.5, [3, 5, 1, 1, 1], ("1.2 h", long, ten)),
            ("Asp", 115.0886, -3.5, [4, 5, 1, 3, 0], ("1.1 h", "3 min", ten)),
            ("Glu", 129.1155, -3.5, [5, 7, 1, 3, 0], ("1 h", "30 min", ten)),
            ("Phe", 147.1766, 2.8, [9, 9, 1, 1, 0], ("1.1 h", "3 min", "2 min")),
            ("Gly", 57.0519, -0.4, [2, 3, 1, 1, 0], ("30 h", long, ten)),
            ("His", 137.1411, -3.2, [6, 7, 3, 1, 0], ("3.5 h", "10 min", ten)),
            ("Ile", 113.1594, 4.5, [6, 11, 1, 1, 0], ("20 h", "30 min", ten)),
            ("Lys", 128.1741, -3.9, [6, 12, 2, 1, 0], ("1.3 h", "3 min", "2 min")),
            ("Leu", 113.1594, 3.8, [6, 11, 1, 1, 0], ("5.5 h", "3 min", "2 min")),
            ("Met", 131.1926, 1.9, [5, 9, 1, 1, 1], ("30 h", long, ten)),
            ("Asn", 114.1038, -3.5, [4, 6, 2, 2, 0], ("1.4 h", "3 min", ten)),
            ("Pro", 97.1167, -1.6, [5, 7, 1, 1, 0], (long, long, "unknown")),
            ("Gln", 128.1307, -3.5, [5, 8, 2, 2, 0], ("0.8 h", "10 min", ten)),
            ("Arg", 156.1875, -4.5, [6, 12, 4, 1, 0], ("1 h", "2 min", "2 min")),
            ("Ser", 87.0782, -0.8, [3, 5, 1, 2, 0], ("1.9 h", long, ten)),
            ("Thr", 101.1051, -0.7, [4, 7, 1, 2, 0], ("7.2 h", long, ten)),
            ("Val", 99.1326, 4.2, [5, 9, 1, 1, 0], ("100 h", long, ten)),
            ("Trp", 186.2132, -0.9, [11, 10, 2, 1, 0], ("2.8 h", "3 min", "2 min")),
            ("Tyr", 163.1760, -1.3, [9, 9, 1, 2, 0], ("2.8 h", "10 min", "2 min")),
        ]
        return Dictionary(uniqueKeysWithValues: zip(order, rows).enumerated().map { i, pair in
            let r = pair.1
            return (pair.0, Residue(index: i, name: r.0, mass: r.1, hydropathy: r.2, atoms: r.3, halfLife: r.4))
        })
    }()

    /// Instability weights of Guruprasad for each pair: first residue down, second across, both in `order`
    private static let pairs: [Double] = [
        1, 44.94, -7.49, 1, 1, 1, -7.49, 1, 1, 1, 1, 1, 20.26, 1, 1, 1, 1, 1, 1, 1, // A
        1, 1, 20.26, 1, 1, 1, 33.6, 1, 1, 20.26, 33.6, 1, 20.26, -6.54, 1, 1, 33.6, -6.54, 24.68, 1, // C
        1, 1, 1, 1, -6.54, 1, 1, 1, -7.49, 1, 1, 1, 1, 1, -6.54, 20.26, -14.03, 1, 1, 1, // D
        1, 44.94, 20.26, 33.6, 1, 1, -6.54, 20.26, 1, 1, 1, 1, 20.26, 20.26, 1, 20.26, 1, 1, -14.03, 1, // E
        1, 1, 13.34, 1, 1, 1, 1, 1, -14.03, 1, 1, 1, 20.26, 1, 1, 1, 1, 1, 1, 33.6, // F
        -7.49, 1, 1, -6.54, 1, 13.34, 1, -7.49, -7.49, 1, 1, -7.49, 1, 1, 1, 1, -7.49, 1, 13.34, -7.49, // G
        1, 1, 1, 1, -9.37, -9.37, 1, 44.94, 24.68, 1, 1, 24.68, -1.88, 1, 1, 1, -6.54, 1, -1.88, 44.94, // H
        1, 1, 1, 44.94, 1, 1, 13.34, 1, -7.49, 20.26, 1, 1, -1.88, 1, 1, 1, 1, -7.49, 1, 1, // I
        1, 1, 1, 1, 1, -7.49, 1, -7.49, 1, -7.49, 33.6, 1, -6.54, 24.64, 33.6, 1, 1, -7.49, 1, 1, // K
        1, 1, 1, 1, 1, 1, 1, 1, -7.49, 1, 1, 1, 20.26, 33.6, 20.26, 1, 1, 1, 24.68, 1, // L
        13.34, 1, 1, 1, 1, 1, 58.28, 1, 1, 1, -1.88, 1, 44.94, -6.54, -6.54, 44.94, -1.88, 1, 1, 24.68, // M
        1, -1.88, 1, 1, -14.03, -14.03, 1, 44.94, 24.68, 1, 1, 1, -1.88, -6.54, 1, 1, -7.49, 1, -9.37, 1, // N
        20.26, -6.54, -6.54, 18.38, 20.26, 1, 1, 1, 1, 1, -6.54, 1, 20.26, 20.26, -6.54, 20.26, 1, 20.26, -1.88, 1, // P
        1, -6.54, 20.26, 20.26, -6.54, 1, 1, 1, 1, 1, 1, 1, 20.26, 20.26, 1, 44.94, 1, -6.54, 1, -6.54, // Q
        1, 1, 1, 1, 1, -7.49, 20.26, 1, 1, 1, 1, 13.34, 20.26, 20.26, 58.28, 44.94, 1, 1, 58.28, -6.54, // R
        1, 33.6, 1, 20.26, 1, 1, 1, 1, 1, 1, 1, 1, 44.94, 20.26, 20.26, 20.26, 1, 1, 1, 1, // S
        1, 1, 1, 20.26, 13.34, -7.49, 1, 1, 1, 1, 1, -14.03, 1, -6.54, 1, 1, 1, 1, -14.03, 1, // T
        1, 1, -14.03, 1, 1, -7.49, 1, 1, -1.88, 1, 1, 1, 20.26, 1, 1, 1, -7.49, 1, 1, -6.54, // V
        -14.03, 1, 1, 1, 1, -9.37, 24.68, 1, 1, 13.34, 24.68, 13.34, 1, 1, 1, 1, -14.03, -7.49, 1, 1, // W
        24.68, 1, 24.68, -6.54, 1, -7.49, 13.34, 1, 1, 1, 44.94, 1, 13.34, 1, -15.91, 1, -7.49, 1, -9.37, 13.34, // Y
    ]
}

/// What the sequence screen remembers
struct SequenceEntry: Codable, Equatable {
    var text = "" { didSet { if text != oldValue { first = nil; last = nil } } }
    /// Only this part counts, from 1. Nil is the start and the end.
    var first: Int?, last: Int?
}
