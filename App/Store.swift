import Foundation
import Observation
import SwiftUI

/// Everything the app remembers, kept on this device.
@MainActor @Observable
final class Store {
    private(set) var proteins: [Protein]
    var converter: Converter { didSet { if converter != oldValue { save(converter, Self.converterKey) } } }

    var dilution: Dilution { didSet { if dilution != oldValue { save(dilution, "dilution.v1") } } }
    var serial: SerialDilution { didSet { if serial != oldValue { save(serial, "serial.v1") } } }
    var sequence: SequenceEntry { didSet { if sequence != oldValue { save(sequence, "sequence.v1") } } }
    var readings: Readings { didSet { if readings != oldValue { save(readings, "readings.v1") } } }
    var recipes: [Recipe] { didSet { if recipes != oldValue { save(recipes, "recipes.v1") } } }
    var protocols: [TimerProtocol] { didSet { if protocols != oldValue { save(protocols, "protocols.v1") } } }
    var run: TimerRun? { didSet { if run != oldValue { save(run, "run.v1") } } }
    /// the units shown in menus, by name
    private(set) var units: Set<String> { didSet { save(units, "units.v1") } }
    var tab: AppTab { didSet { defaults.set(tab.rawValue, forKey: "tab"); lastPage[tab.group] = tab } }
    /// The page to open the app with. Nil is the one that was open last.
    var startTab: AppTab? { didSet { defaults.set(startTab?.rawValue, forKey: "startTab") } }
    /// Tabs with two pages come back to the one that was open
    private var lastPage: [AppTab: AppTab] = [:]

    private let defaults: UserDefaults
    private static let proteinsKey = "proteins.v1", converterKey = "converter.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        proteins = Self.load([Protein].self, Self.proteinsKey, from: defaults) ?? Protein.defaults
        converter = Self.load(Converter.self, Self.converterKey, from: defaults) ?? Converter()
        dilution = Self.load(Dilution.self, "dilution.v1", from: defaults) ?? Dilution()
        serial = Self.load(SerialDilution.self, "serial.v1", from: defaults) ?? SerialDilution()
        sequence = Self.load(SequenceEntry.self, "sequence.v1", from: defaults) ?? SequenceEntry()
        readings = Self.load(Readings.self, "readings.v1", from: defaults) ?? Readings()
        recipes = Self.load([Recipe].self, "recipes.v1", from: defaults) ?? Recipe.examples
        protocols = Self.load([TimerProtocol].self, "protocols.v1", from: defaults) ?? [.heatShock]
        run = Self.load(TimerRun?.self, "run.v1", from: defaults) ?? nil
        units = Self.load(Set<String>.self, "units.v1", from: defaults) ?? Self.usualUnits
        let start = defaults.string(forKey: "startTab").flatMap { AppTab(rawValue: $0) }
        let page = start ?? defaults.string(forKey: "tab").flatMap { AppTab(rawValue: $0) } ?? .convert
        startTab = start
        tab = page
        lastPage[page.group] = page
    }

    /// The page to show in a tab that has several, also while another tab is open
    func page(in group: AppTab) -> AppTab { lastPage[group] ?? group }

    /// The open tab of the tab bar
    var group: AppTab {
        get { tab.group }
        set { if newValue != tab.group { tab = page(in: newValue) } }
    }

    // MARK: Units

    private static let usualUnits: Set<String> = ["µg/mL", "mg/mL", "nM", "µM", "mM", "M", "×", "%", "µL", "mL", "L"]

    var concUnits: [ConcUnit] { ConcUnit.allCases.filter { units.contains($0.rawValue) } }
    var massUnits: [MassUnit] { MassUnit.allCases.filter { units.contains($0.rawValue) } }
    var molarUnits: [MolarUnit] { MolarUnit.allCases.filter { units.contains($0.rawValue) } }
    var volumeUnits: [VolumeUnit] { VolumeUnit.allCases.filter { units.contains($0.rawValue) } }

    /// The converter needs a mass and a molar unit, and everything needs a volume
    func canHide(_ unit: String) -> Bool {
        massUnits.map(\.rawValue) != [unit] && molarUnits.map(\.rawValue) != [unit] && volumeUnits.map(\.rawValue) != [unit]
    }

    func toggle(_ unit: String) {
        if !units.contains(unit) { units.insert(unit) } else if canHide(unit) { units.remove(unit) }
    }

    // MARK: Proteins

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

/// Every page. An iPhone shows five tabs, so serial dilution shares the Dilute tab and the tools used less are under More.
enum AppTab: String, CaseIterable, Identifiable {
    case convert, dilute, serial, average, timer, sequence, recipes, more
    var id: String { rawValue }

    var group: AppTab {
        switch self {
        case .serial: return .dilute
        case .sequence, .recipes: return .more
        default: return self
        }
    }

    var title: String {
        switch self {
        case .convert: return "Convert"
        case .average: return "Average"
        case .dilute: return "Dilute"
        case .serial: return "Serial"
        case .sequence: return "Sequence"
        case .recipes: return "Recipes"
        case .timer: return "Timers"
        case .more: return "More"
        }
    }
}
