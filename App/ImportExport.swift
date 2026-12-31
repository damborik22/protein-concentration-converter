import SwiftUI
import UniformTypeIdentifiers

/// The list as a file for the share sheet
struct ExportedList: Transferable {
    let proteins: [Protein]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try ProteinList.export($0.proteins) }
            .suggestedFileName("protein-list.json")
    }
}

struct ImportView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var picking = false
    @State private var problem: String?

    var body: some View {
        let parsed = ProteinList.parse(text)
        let fresh = store.new(in: parsed.proteins)
        NavigationStack {
            AppForm {
                Section {
                    TextEditor(text: $text)
                        .font(.body.monospaced())
                        .frame(minHeight: 130)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .accessibilityLabel("Proteins to import")
                    Button { picking = true } label: { Label("Choose a file", systemImage: "folder") }
                } footer: {
                    Text("Paste an exported list, or one protein per line:\nMy construct, 28500\nOther protein, 42.5 kDa")
                }
                if !fresh.isEmpty {
                    Section("Will be added") {
                        ForEach(fresh) { protein in
                            LabeledContent(protein.name) {
                                HStack {
                                    if Protein.looksLikeKDa(protein.mw) {
                                        Image(systemName: "exclamationmark.triangle").foregroundStyle(Color.orange)
                                            .accessibilityLabel("Too light for a protein, maybe meant in kDa")
                                    }
                                    Text("\(Num.grouped(protein.mw)) Da").monospacedDigit()
                                }
                            }
                        }
                    }
                }
                let known = parsed.proteins.count - fresh.count
                if known > 0 { Text("Already in the list: \(known)").foregroundStyle(Color.secondary) }
                if parsed.skipped > 0 { Text("Could not be read: \(parsed.skipped)").foregroundStyle(Color.orange) }
            }
            .navigationTitle("Import Proteins")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { store.add(fresh); dismiss() }.disabled(fresh.isEmpty)
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.json, .plainText, .commaSeparatedText, .tabSeparatedText]) { result in
                do {
                    let url = try result.get()
                    let allowed = url.startAccessingSecurityScopedResource()
                    defer { if allowed { url.stopAccessingSecurityScopedResource() } }
                    text = try String(contentsOf: url, encoding: .utf8)
                } catch { problem = error.localizedDescription }
            }
            .alert("The file could not be read", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }
}
