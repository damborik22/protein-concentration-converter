import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    @State private var adding = false
    @State private var importing = false
    @State private var listing = false

    /// iPad: the list stays beside the keypad
    private var isWide: Bool { width == .regular && height != .compact }

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                if isWide { ProteinsView().frame(maxWidth: 380) }
                KeypadView(showsProteins: !isWide)
            }
            .navigationTitle("Stock Converter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .sheet(isPresented: $adding) { ProteinEditor(protein: nil) }
        .sheet(isPresented: $importing) { ImportView() }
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
            } label: { Label("More", systemImage: "ellipsis.circle") }
            Button { adding = true } label: { Label("Add protein", systemImage: "plus") }
        }
    }
}
