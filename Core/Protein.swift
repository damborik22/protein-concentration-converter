import Foundation

struct Protein: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    /// Da
    var mw: Double

    init(id: UUID = UUID(), name: String, mw: Double) {
        self.id = id
        self.name = Protein.clean(name)
        self.mw = mw
    }

    static func clean(_ name: String) -> String {
        String(name.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(80))
    }

    /// An amino-acid residue is about 110 Da, so a "protein" under 500 Da was most likely typed in kDa.
    static func looksLikeKDa(_ mw: Double) -> Bool { mw > 0 && mw < 500 }

    func isSame(as other: Protein) -> Bool {
        name.caseInsensitiveCompare(other.name) == .orderedSame && abs(mw - other.mw) < 1e-9
    }

    /// What a new installation starts with: only a common standard
    static let defaults = [Protein(name: "BSA", mw: 66430)]
}

/// Reads and writes the same format as the web version, so lists move both ways.
enum ProteinList {
    struct Parsed: Equatable {
        var proteins: [Protein] = []
        /// lines or entries that could not be read
        var skipped = 0
    }

    private struct File: Encodable {
        struct Entry: Encodable { var name: String; var mw: Double }
        var app = "Protein Stock Converter"
        var proteins: [Entry]
    }

    static func export(_ proteins: [Protein]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(File(proteins: proteins.map { .init(name: $0.name, mw: $0.mw) }))
    }

    static func parse(_ text: String) -> Parsed {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}")))
        var out = Parsed()
        if let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)),
           let entries = (json as? [Any]) ?? ((json as? [String: Any])?["proteins"] as? [Any]) {
            for entry in entries {
                if let pair = entry as? [Any], pair.count >= 2 {
                    add(pair[0] as? String, number(pair[1]), to: &out)
                } else if let object = entry as? [String: Any] {
                    add(object["name"] as? String, number(object["mw"]), to: &out)
                } else {
                    out.skipped += 1
                }
            }
            return out
        }
        for line in text.components(separatedBy: .newlines) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let found = split(line)
            add(found?.name, found?.mw, to: &out)
        }
        return out
    }

    private static func add(_ name: String?, _ mw: Double?, to out: inout Parsed) {
        guard let name, let mw, mw > 0, !Protein.clean(name).isEmpty else { out.skipped += 1; return }
        let protein = Protein(name: name, mw: mw)
        if !out.proteins.contains(where: { $0.isSame(as: protein) }) { out.proteins.append(protein) }
    }

    private static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return weight(s) }
        return nil
    }

    /// "42.5 kDa", "28500 Da" or "28500" -> Da
    static func weight(_ text: String) -> Double? {
        var s = text.trimmingCharacters(in: .whitespaces)
        var factor = 1.0
        if s.lowercased().hasSuffix("kda") { factor = 1000; s = String(s.dropLast(3)) }
        else if s.lowercased().hasSuffix("da") { s = String(s.dropLast(2)) }
        guard let v = Num.parse(s) else { return nil }
        // 42.5 * 1000 and the like must not leave digits such as 0.0000000001
        return factor == 1 ? v : (v * factor * 1e4).rounded() / 1e4
    }

    /// A name and a weight parted by a tab, semicolon, comma or space. The first
    /// separator that leaves a readable weight wins, so "Construct, 28,5 kDa" works.
    private static func split(_ line: String) -> (name: String, mw: Double)? {
        for separator in ["\t", ";", ","] as [Character] {
            for i in line.indices where line[i] == separator {
                if let mw = weight(String(line[line.index(after: i)...])) { return (String(line[..<i]), mw) }
            }
        }
        // only spaces: the last number, with its unit if there is one
        guard let r = line.range(of: #"\s[0-9]+([.,][0-9]+)?\s*(k?da)?$"#, options: [.regularExpression, .caseInsensitive]),
              let mw = weight(String(line[r])) else { return nil }
        return (String(line[..<r.lowerBound]), mw)
    }
}
