import SwiftUI
import UIKit

struct ConverterSection: View {
    enum Field: Hashable { case mw, mass, molar }

    @Environment(Store.self) private var store
    @FocusState.Binding var focus: Field?

    private var converter: Converter { store.converter }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    label("Molecular weight")
                    Spacer()
                    Text(store.selected?.name ?? (converter.mw == nil ? "Enter a weight" : "Custom"))
                        .font(.footnote.weight(.semibold)).lineLimit(1)
                        .foregroundStyle(store.selected == nil ? Color.secondary : Color.accentColor)
                }
                field(converter.mwText, .mw, "Molecular weight in daltons", unit: "Da") { store.converter.setMW($0) }
                if let mw = converter.mw, Protein.looksLikeKDa(mw) {
                    KDaHint(mw: mw) { store.converter.setMW(Num.plain($0)) }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                label("Mass concentration")
                Picker("Mass unit", selection: Binding(get: { converter.massUnit }, set: { store.converter.setMassUnit($0) })) {
                    ForEach(MassUnit.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                field(converter.massText, .mass, "Mass concentration", unit: converter.massUnit.rawValue) { store.converter.setMass($0) }
            }
            VStack(alignment: .leading, spacing: 8) {
                label("Molar concentration")
                Picker("Molar unit", selection: Binding(get: { converter.molarUnit }, set: { store.converter.setMolarUnit($0) })) {
                    ForEach(MolarUnit.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                field(converter.molarText, .molar, "Molar concentration", unit: converter.molarUnit.rawValue) { store.converter.setMolar($0) }
            }
        } footer: {
            if let factor = converter.unitFactor {
                Text("1 \(converter.massUnit.rawValue) of \(store.selected?.name ?? "this protein") = \(factor) \(converter.molarUnit.rawValue)")
                    .monospacedDigit()
            } else {
                Text("Enter the molecular weight in daltons to convert.")
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Color.secondary).accessibilityHidden(true)
    }

    private func field(_ text: String, _ id: Field, _ name: String, unit: String, set: @escaping (String) -> Void) -> some View {
        HStack(alignment: .firstTextBaseline) {
            TextField("0", text: Binding(
                get: { text },
                // SwiftUI also calls this without a change, which must not make this field the source
                set: { if $0 != text { set($0) } }
            ))
            .font(.title.weight(.semibold).monospacedDigit())
            .keyboardType(.decimalPad)
            .focused($focus, equals: id)
            .accessibilityLabel(name)
            // tapping a field selects the old value, so typing replaces it
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
                guard let field = note.object as? UITextField, field.keyboardType == .decimalPad else { return }
                DispatchQueue.main.async { field.selectAll(nil) }
            }
            Text(unit).foregroundStyle(Color.secondary)
            if id != .mw, !text.isEmpty {
                Button { UIPasteboard.general.string = "\(text) \(unit)" } label: {
                    Label("Copy \(name.lowercased())", systemImage: "doc.on.doc").labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
            }
        }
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
