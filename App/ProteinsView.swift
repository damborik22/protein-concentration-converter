import SwiftUI

/// The whole list: pick, edit, reorder, remove
struct ProteinsView: View {
    var onUse: () -> Void = {}

    @Environment(Store.self) private var store
    @State private var editing: Protein?
    @State private var adding = false
    @State private var enteringWeight = false

    var body: some View {
        AppList {
            Section {
                ForEach(store.proteins) { protein in
                    Button {
                        store.use(protein)
                        onUse()
                    } label: {
                        ProteinRow(protein: protein, selected: store.selected?.id == protein.id)
                    }
                    .swipeActions {
                        Button("Remove", role: .destructive) { store.remove(protein) }
                        Button("Edit") { editing = protein }.tint(.accentColor)
                    }
                    .contextMenu {
                        Button { editing = protein } label: { Label("Edit", systemImage: "pencil") }
                        Button(role: .destructive) { store.remove(protein) } label: { Label("Remove", systemImage: "trash") }
                    }
                }
                .onMove { store.move(from: $0, to: $1) }
                .onDelete { offsets in offsets.map { store.proteins[$0] }.forEach(store.remove) }
                Button { adding = true } label: { Label("Add protein", systemImage: "plus") }
            } footer: {
                Text("Tap a protein to use its molecular weight. Swipe left to edit or remove it.")
            }
            Section {
                Button { enteringWeight = true } label: {
                    LabeledContent("Other weight", value: store.otherWeight.map { "\(Num.grouped($0)) Da" } ?? "")
                }
            }
        }
        .sheet(isPresented: $adding) { ProteinEditor(protein: nil) }
        .sheet(item: $editing) { ProteinEditor(protein: $0) }
        .sheet(isPresented: $enteringWeight) { WeightEntry() }
    }
}

struct ProteinRow: View {
    let protein: Protein
    let selected: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(protein.name).fontWeight(.semibold).foregroundStyle(Color.primary)
                Text("1 mg/mL = \(Num.format(1e6 / protein.mw)) µM").font(.caption).foregroundStyle(Color.secondary)
            }
            Spacer(minLength: 12)
            Text("\(Num.grouped(protein.mw)) Da")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
            if selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor).accessibilityHidden(true) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
