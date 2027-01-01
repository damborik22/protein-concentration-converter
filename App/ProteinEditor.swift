import SwiftUI

/// Adds a protein, or changes one
struct ProteinEditor: View {
    let protein: Protein?

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var weight: String
    @State private var duplicate = false
    @FocusState private var nameFocused: Bool

    /// `name` and `mw` fill in a new protein
    init(protein: Protein?, name: String = "", mw: Double? = nil) {
        self.protein = protein
        _name = State(initialValue: protein?.name ?? name)
        _weight = State(initialValue: (protein?.mw ?? mw).map(Num.plain) ?? "")
    }

    private var mw: Double? {
        guard let v = Num.parse(weight), v > 0 else { return nil }
        return v
    }

    var body: some View {
        NavigationStack {
            AppForm {
                Section {
                    TextField("Protein name", text: $name)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .focused($nameFocused)
                    HStack {
                        TextField("Molecular weight", text: $weight).keyboardType(.decimalPad)
                        Text("Da").foregroundStyle(Color.secondary)
                    }
                    if let mw, Protein.looksLikeKDa(mw) { KDaHint(mw: mw) { weight = Num.plain($0) } }
                } footer: {
                    Text("A comma or a dot both work as the decimal mark.")
                }
            }
            .navigationTitle(protein == nil ? "Add Protein" : "Edit Protein")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(mw == nil || Protein.clean(name).isEmpty)
                }
            }
            .alert("Already in the list", isPresented: $duplicate) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("A protein with this name and weight is already there.")
            }
            .onAppear { nameFocused = protein == nil }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let mw else { return }
        // an edited protein that is in use stays in use, with its new weight
        let inUse = protein != nil && store.selected?.id == protein?.id
        let result = Protein(id: protein?.id ?? UUID(), name: name, mw: mw)
        guard store.put(result) else { duplicate = true; return }
        if protein == nil || inUse { store.use(result) }
        dismiss()
    }
}
