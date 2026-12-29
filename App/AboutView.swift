import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("LabProt").font(.title2.weight(.bold))
                        Text("Protein lab tools").foregroundStyle(Color.secondary)
                    }
                    LabeledContent("Version", value: version)
                } footer: {
                    Text("Made at Loschmidt Laboratories, Masaryk University.")
                }
                Section("Your data") {
                    Text("Proteins, recipes and timers stay on this device. The app sends nothing anywhere.")
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
