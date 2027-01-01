import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        TabView(selection: $store.group) {
            ConvertView().tint(Color("AccentColor")).tabItem { Label("Convert", systemImage: "arrow.left.arrow.right") }.tag(AppTab.convert)
            Group { if store.page(in: .dilute) == .serial { SerialView() } else { DiluteView() } }
                .tint(Color("AccentColor")).tabItem { Label("Dilute", systemImage: "drop") }.tag(AppTab.dilute)
            AverageView().tint(Color("AccentColor")).tabItem { Label("Average", systemImage: "plusminus") }.tag(AppTab.average)
            TimerView().tint(Color("AccentColor")).tabItem { Label("Timers", systemImage: "timer") }.tag(AppTab.timer)
            MoreView(page: store.tab).tint(Color("AccentColor")).tabItem { Label("More", systemImage: "ellipsis") }.tag(AppTab.more)
        }
        .tint(.current) // the open tab; the screens set their own tint back
    }
}

/// Goes between the two pages of a tab, in the middle of the navigation bar
struct PageSwitch: ToolbarContent {
    let pages: [AppTab]
    @Environment(Store.self) private var store

    var body: some ToolbarContent {
        @Bindable var store = store
        ToolbarItem(placement: .principal) {
            Picker("Page", selection: $store.tab) { ForEach(pages) { Text($0.title).tag($0) } }
                .pickerStyle(.segmented)
                .frame(width: 176)
        }
    }
}

struct ConvertView: View {
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    @State private var adding = false
    @State private var importing = false
    @State private var listing = false
    @State private var choosingUnits = false

    /// iPad: the list stays beside the keypad
    private var isWide: Bool { width == .regular && height != .compact }

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                if isWide { ProteinsView().frame(maxWidth: 380) }
                KeypadView(showsProteins: !isWide)
            }
            .navigationTitle("Convert")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .sheet(isPresented: $adding) { ProteinEditor(protein: nil) }
        .sheet(isPresented: $importing) { ImportView() }
        .sheet(isPresented: $choosingUnits) { UnitsView() }
        .sheet(isPresented: $listing) {
            NavigationStack {
                ProteinsView { listing = false }
                    .navigationTitle("Proteins")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { EditButton() }
                        ToolbarItem(placement: .confirmationAction) { Button("Close") { listing = false } }
                    }
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if isWide { EditButton() } else {
                Button { listing = true } label: { Label("Proteins", systemImage: "list.bullet") }
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                ShareLink(item: ExportedList(proteins: store.proteins), preview: SharePreview("Protein list")) {
                    Label("Export list", systemImage: "square.and.arrow.up")
                }
                Button { importing = true } label: { Label("Import proteins", systemImage: "square.and.arrow.down") }
                Button { choosingUnits = true } label: { Label("Choose units", systemImage: "checklist") }
            } label: { Label("More", systemImage: "ellipsis.circle") }
            Button { adding = true } label: { Label("Add protein", systemImage: "plus") }
        }
    }
}
