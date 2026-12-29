import SwiftUI
import UIKit

/// The converter: proteins to pick, the two linked numbers, and keys that are always visible.
struct KeypadView: View {
    /// false where the full list is on screen anyway
    let showsProteins: Bool

    @Environment(Store.self) private var store
    @Environment(\.verticalSizeClass) private var height
    /// the next digit starts a new number
    @State private var replacing = true
    @State private var presses = 0

    private var converter: Converter { store.converter }

    var body: some View {
        VStack(spacing: 14) {
            if showsProteins { ProteinChips() }
            // a phone on its side has no room for the keys below the numbers
            let layout = height == .compact ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 14))
            layout {
                VStack(spacing: 8) {
                    card(.mass)
                    card(.molar)
                }
                keys.layoutPriority(height == .compact ? 0 : 1)
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: height == .compact ? .infinity : 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.page)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .sensoryFeedback(.selection, trigger: presses)
        .onChange(of: store.selected?.id) { replacing = true }
    }

    // MARK: Numbers

    private func card(_ side: Converter.Source) -> some View {
        let active = converter.source == side
        let name = side == .mass ? "Mass concentration" : "Molar concentration"
        let text = side == .mass ? converter.massText : converter.molarText
        let unit = side == .mass ? converter.massUnit.rawValue : converter.molarUnit.rawValue
        return HStack(spacing: 8) {
            Button {
                store.converter.activate(side)
                replacing = true
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(active ? "You type" : "Equals").font(.footnote.weight(.medium))
                    Text(text.isEmpty ? "–" : text)
                        .font(.system(size: 46, weight: .semibold).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(name)
            .accessibilityValue("\(text) \(unit)")
            .accessibilityAddTraits(active ? .isSelected : [])
            .contextMenu {
                Button { UIPasteboard.general.string = "\(text) \(unit)" } label: { Label("Copy", systemImage: "doc.on.doc") }
                Button { paste(into: side) } label: { Label("Paste number", systemImage: "doc.on.clipboard") }
            }
            Button { nextUnit(side) } label: {
                HStack(spacing: 6) {
                    Text(unit).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .font(.body.weight(.semibold))
                .frame(width: 96, height: 52)
                .background(active ? Color.activeUnit : Color.unit, in: RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
            }
            .accessibilityLabel("\(name) unit")
            .accessibilityValue(unit)
            .accessibilityHint("Changes to the next unit")
        }
        .buttonStyle(PressStyle())
        .padding(.leading, 20).padding(.trailing, 12)
        .frame(minHeight: 72, maxHeight: 180)
        .foregroundStyle(active ? Color.white : Color.primary)
        .background(active ? Color.active : Color.card, in: RoundedRectangle(cornerRadius: 24))
    }

    private func nextUnit(_ side: Converter.Source) {
        presses += 1
        if side == .mass { store.converter.setMassUnit(converter.massUnit.next) } else { store.converter.setMolarUnit(converter.molarUnit.next) }
        // the typed number was recalculated for the new unit
        if converter.source == side { replacing = true }
    }

    private func paste(into side: Converter.Source) {
        guard let value = UIPasteboard.general.string.flatMap(Num.parse) else { return }
        store.converter.activate(side)
        store.converter.type(Num.plain(value))
        replacing = true
    }

    // MARK: Keys

    private var keys: some View {
        VStack(spacing: 8) {
            ForEach([[7, 8, 9], [4, 5, 6], [1, 2, 3]], id: \.self) { row in
                HStack(spacing: 8) { ForEach(row, id: \.self) { digit($0) } }
            }
            HStack(spacing: 8) {
                key(.point, "Decimal point", quiet: true) { Text(".") }
                    .keyboardShortcut(".", modifiers: [])
                digit(0)
                key(.delete, "Delete", quiet: true) { Image(systemName: "delete.left").font(.title2) }
                    .keyboardShortcut(.delete, modifiers: [])
                    .contextMenu { Button("Clear", role: .destructive) { press(.clear) } }
                    .accessibilityAction(named: "Clear") { press(.clear) }
            }
        }
    }

    private func digit(_ d: Int) -> some View {
        key(.digit(d), "\(d)", quiet: false) { Text("\(d)") }
            .keyboardShortcut(KeyEquivalent(Character("\(d)")), modifiers: [])
    }

    private func key(_ key: Converter.Key, _ name: String, quiet: Bool, @ViewBuilder label: () -> some View) -> some View {
        Button { press(key) } label: {
            label()
                .font(.system(size: 28, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 70)
                .background(quiet ? Color.quietKey : Color.card, in: RoundedRectangle(cornerRadius: 20))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(Color.primary)
        .accessibilityLabel(name)
    }

    private func press(_ key: Converter.Key) {
        presses += 1
        store.converter.press(key, replacing: replacing)
        replacing = false
    }
}

/// The proteins in one row that scrolls sideways
private struct ProteinChips: View {
    @Environment(Store.self) private var store
    @State private var editing: Protein?
    @State private var enteringWeight = false

    private static let other = "other"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.proteins) { protein in
                        chip(protein.name, "\(Num.grouped(protein.mw)) Da", on: store.selected?.id == protein.id) { store.use(protein) }
                            .contextMenu {
                                Button { editing = protein } label: { Label("Edit", systemImage: "pencil") }
                                Button(role: .destructive) { store.remove(protein) } label: { Label("Remove", systemImage: "trash") }
                            }
                            .id(protein.id.uuidString)
                    }
                    chip("Other", store.otherWeight.map { "\(Num.grouped($0)) Da" } ?? "Enter weight", on: store.otherWeight != nil) { enteringWeight = true }
                        .id(Self.other)
                }
                .padding(.horizontal, 16)
            }
            .fixedSize(horizontal: false, vertical: true)
            .onAppear { proxy.scrollTo(current, anchor: .center) }
            .onChange(of: current) { withAnimation { proxy.scrollTo(current, anchor: .center) } }
        }
        .sheet(item: $editing) { ProteinEditor(protein: $0) }
        .sheet(isPresented: $enteringWeight) { WeightEntry() }
    }

    private var current: String { store.selected?.id.uuidString ?? Self.other }

    private func chip(_ title: String, _ detail: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption.monospacedDigit())
            }
            .lineLimit(1)
            .frame(maxWidth: 220, alignment: .leading)
            .fixedSize()
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .foregroundStyle(on ? Color.white : Color.primary)
            .background(on ? Color.active : Color.card, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// A molecular weight for one conversion, without saving a protein
struct WeightEntry: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var weight = ""
    @FocusState private var focused: Bool

    private var mw: Double? {
        guard let v = Num.parse(weight), v > 0 else { return nil }
        return v
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Molecular weight", text: $weight).keyboardType(.decimalPad).focused($focused)
                        Text("Da").foregroundStyle(Color.secondary)
                    }
                    if let mw, Protein.looksLikeKDa(mw) { KDaHint(mw: mw) { weight = Num.plain($0) } }
                } footer: {
                    Text("Used until you pick a protein. To keep it, add a protein instead.")
                }
            }
            .navigationTitle("Other Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use") {
                        if let mw { store.converter.setMW(Num.plain(mw)) }
                        dismiss()
                    }
                    .disabled(mw == nil)
                }
            }
            .onAppear {
                weight = store.otherWeight.map(Num.plain) ?? ""
                focused = true
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// "42.5 Da is too light for a protein" with a button that fixes it
struct KDaHint: View {
    let mw: Double
    let use: (Double) -> Void

    private var daltons: Double { (mw * 1000 * 1e4).rounded() / 1e4 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("\(Num.plain(mw)) Da is too light for a protein. Did you mean kDa?", systemImage: "exclamationmark.triangle")
                .font(.footnote)
            Button("Use \(Num.grouped(daltons)) Da") { use(daltons) }
                .buttonStyle(.bordered)
        }
        .foregroundStyle(Color.orange)
        .tint(.orange)
    }
}

/// Dims while pressed, at once, so every tap is seen
private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension CaseIterable where Self: Equatable, AllCases.Index == Int {
    /// The case after this one; after the last comes the first
    var next: Self {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

extension Color {
    static let page = Color(light: 0xE9EEF4, dark: 0x0B1219)
    static let card = Color(light: 0xFFFFFF, dark: 0x1D2935)
    static let quietKey = Color(light: 0xD3DDE8, dark: 0x2F3F4F)
    static let unit = Color(light: 0xE9EEF4, dark: 0x2F3F4F)
    static let active = Color(light: 0x0F4C81, dark: 0x1A568C)
    static let activeUnit = Color(light: 0x2B6397, dark: 0x34719F)

    private init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}
