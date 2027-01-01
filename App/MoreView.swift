import SwiftUI

/// The tools used less often, and the settings
struct MoreView: View {
    @Environment(Store.self) private var store
    @State private var path: NavigationPath
    @State private var choosingUnits = false
    @State private var showingAbout = false

    /// `page` is open at the start if it is one of these tools
    init(page: AppTab) {
        _path = State(initialValue: page.group == .more && page != .more ? NavigationPath([page]) : NavigationPath())
    }

    var body: some View {
        @Bindable var store = store
        NavigationStack(path: $path) {
            AppList {
                Section("Tools") {
                    tool(.sequence, "textformat.abc", "Weight, pI and more from a protein sequence")
                    tool(.recipes, "testtube.2", "Buffers and master mixes")
                }
                Section("Settings") {
                    Picker("Open app with", selection: $store.startTab) {
                        Text("Last used").tag(AppTab?.none)
                        ForEach(AppTab.allCases.filter { $0 != .more }) { Text($0.title).tag(AppTab?.some($0)) }
                    }
                    Button("Choose units") { choosingUnits = true }
                    Button("About") { showingAbout = true }
                }
            }
            .navigationTitle("More")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: AppTab.self) { page in
                Group { if page == .sequence { SequenceView() } else { RecipesView() } }
                    .onAppear { if store.group == .more { store.tab = page } }
            }
            .navigationDestination(for: UUID.self) { RecipeView(id: $0) }
        }
        .onChange(of: path.isEmpty) { if path.isEmpty, store.group == .more { store.tab = .more } }
        .sheet(isPresented: $choosingUnits) { UnitsView() }
        .sheet(isPresented: $showingAbout) { AboutView() }
    }

    private func tool(_ page: AppTab, _ image: String, _ text: String) -> some View {
        NavigationLink(value: page) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(page.title).fontWeight(.semibold)
                    Text(text).font(.footnote).foregroundStyle(Color.secondary)
                }
            } icon: { Image(systemName: image) }
        }
    }
}
