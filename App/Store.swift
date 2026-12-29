import Foundation
import Observation
import SwiftUI

/// Everything the app remembers, kept on this device.
@MainActor @Observable
final class Store {
    private(set) var proteins: [Protein]
    var converter: Converter { didSet { if converter != oldValue { save(converter, Self.converterKey) } } }

    private let defaults: UserDefaults
    private static let proteinsKey = "proteins.v1", converterKey = "converter.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        proteins = Self.load([Protein].self, Self.proteinsKey, from: defaults) ?? Protein.defaults
        converter = Self.load(Converter.self, Self.converterKey, from: defaults) ?? Converter()
    }

    /// The protein whose weight is in the field
    var selected: Protein? {
        guard let mw = converter.mw else { return nil }
        return proteins.first { abs($0.mw - mw) < 1e-9 }
    }

    /// The weight in use when it belongs to no protein in the list
    var otherWeight: Double? { selected == nil ? converter.mw : nil }

    func use(_ protein: Protein) { converter.setMW(Num.plain(protein.mw)) }

    /// Adds the protein, or replaces the one with the same id. False if an equal one is in the list already.
    @discardableResult
    func put(_ protein: Protein) -> Bool {
        if proteins.contains(where: { $0.id != protein.id && $0.isSame(as: protein) }) { return false }
        if let i = proteins.firstIndex(where: { $0.id == protein.id }) { proteins[i] = protein } else { proteins.append(protein) }
        saveProteins()
        return true
    }

    func new(in list: [Protein]) -> [Protein] {
        list.filter { p in !proteins.contains { $0.isSame(as: p) } }
    }

    /// Returns how many were new
    @discardableResult
    func add(_ list: [Protein]) -> Int {
        let fresh = new(in: list)
        proteins += fresh
        saveProteins()
        return fresh.count
    }

    func remove(_ protein: Protein) {
        proteins.removeAll { $0.id == protein.id }
        saveProteins()
    }

    func move(from: IndexSet, to: Int) {
        proteins.move(fromOffsets: from, toOffset: to)
        saveProteins()
    }

    private func saveProteins() { save(proteins, Self.proteinsKey) }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String, from defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}
