import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var width
    @FocusState private var focus: ConverterSection.Field?
    @State private var editing: Protein?
    @State private var adding = false
    @State private var importing = false

    private static let top = "converter"

    var body: some View {
        NavigationStack {
            Group {
                if width == .regular {
                    // iPad: the converter stays put while the list scrolls
                    HStack(spacing: 0) {
                        List { ConverterSection(focus: $focus) }
                        List { proteinSection(scroll: nil) }
                    }
                } else {
                    ScrollViewReader { proxy in
                        List {
                            ConverterSection(focus: $focus).id(Self.top)
                            proteinSection(scroll: proxy)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Stock Converter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .sheet(isPresented: $adding) { ProteinEditor(protein: nil) }
        .sheet(item: $editing) { ProteinEditor(protein: $0) }
        .sheet(isPresented: $importing) { ImportView() }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { EditButton() }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                ShareLink(item: ExportedList(proteins: store.proteins), preview: SharePreview("Protein list")) {
                    Label("Export list", systemImage: "square.and.arrow.up")
                }
                Button { importing = true } label: { Label("Import proteins", systemImage: "square.and.arrow.down") }
            } label: { Label("More", systemImage: "ellipsis.circle") }
            Button { adding = true } label: { Label("Add protein", systemImage: "plus") }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { focus = nil }
        }
    }

    private func proteinSection(scroll: ScrollViewProxy?) -> some View {
        Section {
            ForEach(store.proteins) { protein in
                Button {
                    focus = nil
                    store.use(protein)
                    if let scroll { withAnimation { scroll.scrollTo(Self.top, anchor: .top) } }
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
        } header: {
            Text("Proteins")
        } footer: {
            Text("Tap a protein to use its molecular weight. Swipe left to edit or remove it.")
        }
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
