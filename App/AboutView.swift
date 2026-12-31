import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"
    }

    var body: some View {
        NavigationStack {
            AppList {
                Section {
                    Text("Protein Lab Tools").font(.title2.weight(.bold))
                    LabeledContent("Version", value: version)
                } footer: {
                    Text("Made at Loschmidt Laboratories, Masaryk University.")
                }
                Section("Sequence") {
                    Text("Computed with the methods of ProtParam (Gasteiger et al., 2005) at ExPASy.")
                }
                Section("Your data") {
                    Text("Proteins, sequences, recipes and timers stay on this device. The app sends nothing anywhere.")
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
