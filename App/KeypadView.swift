import SwiftUI

/// The converter: proteins to pick, the two linked numbers, and keys that are always visible.
struct KeypadView: View {
    /// false where the full list is on screen anyway
    let showsProteins: Bool

    @Environment(Store.self) private var store
    @Environment(\.verticalSizeClass) private var height
    /// the next digit starts a new number
    @State private var replacing = true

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
                NumberPad(press: press).layoutPriority(height == .compact ? 0 : 1)
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: height == .compact ? .infinity : 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.page)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onChange(of: store.selected?.id) { replacing = true }
    }

    private func card(_ side: Converter.Source) -> some View {
        let active = converter.source == side
        let text = side == .mass ? converter.massText : converter.molarText
        return NumberCard(name: side == .mass ? "Mass concentration" : "Molar concentration", hint: active ? "You type" : "Equals",
                          text: text, unit: side == .mass ? converter.massUnit.rawValue : converter.molarUnit.rawValue, active: active) {
            store.converter.activate(side)
            replacing = true
        } paste: { value in
            store.converter.activate(side)
            store.converter.type(value)
            replacing = true
        } menu: {
            if side == .mass {
                UnitPicker(units: store.massUnits, selection: converter.massUnit) { store.converter.setMassUnit($0); unitChanged(side) }
            } else {
                UnitPicker(units: store.molarUnits, selection: converter.molarUnit) { store.converter.setMolarUnit($0); unitChanged(side) }
            }
        }
        .frame(minHeight: 72, maxHeight: 180)
    }

    /// The typed number was recalculated for the new unit
    private func unitChanged(_ side: Converter.Source) {
        if converter.source == side { replacing = true }
    }

    private func press(_ key: Key) {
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
            AppForm {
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
