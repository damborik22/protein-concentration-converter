import SwiftUI

struct RecipesView: View {
    @Environment(Store.self) private var store
    @State private var creating: Recipe?

    var body: some View {
        NavigationStack {
            AppList {
                section(.buffer, "Buffers")
                section(.mix, "Master mixes")
            }
            .navigationTitle("Recipes")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UUID.self) { RecipeView(id: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("New buffer") { creating = Recipe(kind: .buffer, volume: 500, unit: .mL) }
                        Button("New master mix") { creating = Recipe(kind: .mix, volume: 50, unit: .uL) }
                    } label: { Label("Add recipe", systemImage: "plus") }
                }
            }
        }
        .sheet(item: $creating) { RecipeEditor(recipe: $0) }
    }

    private func section(_ kind: Recipe.Kind, _ title: String) -> some View {
        Section(title) {
            ForEach(store.recipes.filter { $0.kind == kind }) { recipe in
                NavigationLink(value: recipe.id) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(recipe.name).fontWeight(.semibold)
                        Text(recipe.components.map(\.name).joined(separator: ", ")).font(.caption).foregroundStyle(Color.secondary).lineLimit(1)
                    }
                }
                .swipeActions {
                    Button("Remove", role: .destructive) { store.recipes.removeAll { $0.id == recipe.id } }
                }
                .contextMenu {
                    Button {
                        var copy = recipe
                        copy.id = UUID(); copy.name += " copy"
                        store.recipes.append(copy)
                    } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                    Button(role: .destructive) { store.recipes.removeAll { $0.id == recipe.id } } label: { Label("Remove", systemImage: "trash") }
                }
            }
        }
    }
}

/// What to add, for the volume or number of reactions set here
struct RecipeView: View {
    let id: UUID
    @Environment(Store.self) private var store
    @State private var editing = false
    /// ticked off while working
    @State private var done: Set<UUID> = []
    private static let water = UUID()

    var body: some View {
        if let i = store.recipes.firstIndex(where: { $0.id == id }) { content(store.recipes[i], i) }
    }

    private func content(_ recipe: Recipe, _ i: Int) -> some View {
        let plan = recipe.plan
        let binding = Binding(get: { store.recipes.first { $0.id == id } ?? recipe }, set: { if store.recipes.indices.contains(i) { store.recipes[i] = $0 } })
        return AppList {
            Section {
                HStack {
                    Text(recipe.kind == .buffer ? "Make" : "One reaction")
                    NumberField("Volume", value: binding.volume).multilineTextAlignment(.trailing).font(.title3.weight(.semibold))
                    UnitMenu(name: "Volume unit", unit: recipe.volumeUnit.rawValue, background: .unit) {
                        UnitPicker(units: store.volumeUnits, selection: recipe.volumeUnit) { binding.volumeUnit.wrappedValue = $0 }
                    }
                }
                if recipe.kind == .mix {
                    Stepper(value: binding.reactions, in: 1...960) { LabeledContent("Reactions", value: "\(recipe.reactions)") }
                    Stepper(value: binding.extra, in: 0...50, step: 5) { LabeledContent("Extra", value: "\(Num.plain(recipe.extra)) %") }
                }
            }
            if plan.overfull { warning("The components need more than the final volume. Use stronger stocks or a larger volume.") }
            if plan.incomplete { warning("Something is not filled in. Tap Edit to complete it.") }
            Section {
                ForEach(plan.lines.filter { !$0.separate }) { line in
                    row(line.id, line.name, line.summary, recipe.kind == .mix ? line.mix : line.each, each: recipe.kind == .mix ? line.each : nil)
                }
                if !plan.overfull {
                    row(Self.water, "Water", recipe.kind == .mix ? "" : "Fill up to the final volume, about",
                        .litres(recipe.kind == .mix ? plan.waterInMix : plan.water), each: recipe.kind == .mix ? .litres(plan.water) : nil)
                }
            } header: {
                Text(recipe.kind == .mix ? "Master mix, \(text(.litres(plan.mixTotal)))" : "Add")
            } footer: {
                if !recipe.note.isEmpty { Text(recipe.note) }
            }
            if recipe.kind == .mix {
                Section("Into each tube") {
                    LabeledContent("Master mix", value: text(.litres(plan.perTube)))
                    ForEach(plan.lines.filter(\.separate)) { line in
                        LabeledContent(line.name, value: line.each.map(text) ?? "?")
                    }
                }
            }
        }
        .monospacedDigit()
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle(recipe.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Edit") { editing = true } }
            if !done.isEmpty { ToolbarItem(placement: .topBarTrailing) { Button("Untick") { done = [] } } }
        }
        .sheet(isPresented: $editing) { RecipeEditor(recipe: recipe) }
    }

    private func row(_ id: UUID, _ name: String, _ detail: String, _ amount: Amount?, each: Amount?) -> some View {
        let ticked = done.contains(id)
        return Button { if ticked { done.remove(id) } else { done.insert(id) } } label: {
            HStack {
                Image(systemName: ticked ? "checkmark.circle.fill" : "circle").foregroundStyle(ticked ? Color.accentColor : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).foregroundStyle(Color.primary)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(Color.secondary) }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(amount.map(text) ?? "?").font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
                    if let each { Text("\(text(each)) each").font(.caption).foregroundStyle(Color.secondary) }
                }
            }
            .opacity(ticked ? 0.5 : 1)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(ticked ? .isSelected : [])
    }

    private func text(_ amount: Amount) -> String { amount.text(volumes: store.volumeUnits) }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Color.warning)
    }
}

struct RecipeEditor: View {
    @State var recipe: Recipe
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AppForm {
                Section { TextField(recipe.kind == .buffer ? "Buffer name" : "Master mix name", text: $recipe.name) }
                Section("Components") {
                    ForEach($recipe.components) { $component in
                        NavigationLink {
                            ComponentEditor(component: $component, kind: recipe.kind)
                        } label: {
                            LabeledContent(component.name.isEmpty ? "No name" : component.name, value: component.summary)
                        }
                    }
                    .onMove { recipe.components.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { recipe.components.remove(atOffsets: $0) }
                    Button {
                        recipe.components.append(recipe.kind == .buffer ? Component(name: "Component \(recipe.components.count + 1)")
                            : Component(name: "Component \(recipe.components.count + 1)", stockUnit: .uM, goalUnit: .uM))
                    } label: { Label("Add component", systemImage: "plus") }
                }
                Section("Note") { TextField("pH, storage, …", text: $recipe.note, axis: .vertical) }
            }
            .navigationTitle(recipe.kind == .buffer ? "Buffer" : "Master Mix")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let i = store.recipes.firstIndex(where: { $0.id == recipe.id }) { store.recipes[i] = recipe } else { store.recipes.append(recipe) }
                        dismiss()
                    }
                    .disabled(recipe.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .interactiveDismissDisabled()
    }
}

struct ComponentEditor: View {
    @Binding var component: Component
    let kind: Recipe.Kind
    @Environment(Store.self) private var store

    var body: some View {
        AppForm {
            Section {
                HStack {
                    TextField("Name", text: $component.name).autocorrectionDisabled()
                    Menu {
                        ForEach(Reagent.all, id: \.name) { r in
                            Button("\(r.name), \(Num.plain(r.mw))") { component.name = r.name; component.mw = r.mw }
                        }
                    } label: { Label("Common reagents", systemImage: "books.vertical").labelStyle(.iconOnly) }
                }
                Picker("Added as", selection: $component.kind) {
                    ForEach(kind == .buffer ? [Component.Kind.powder, .stock] : [.stock, .fixed]) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section {
                switch component.kind {
                case .fixed:
                    HStack { Text("Volume per tube"); NumberField("0", value: $component.microlitres).multilineTextAlignment(.trailing); Text("µL") }
                case .powder:
                    amount("Final", $component.goal, $component.goalUnit, store.concUnits.filter { ![.fold, .activity].contains($0.dimension) })
                case .stock:
                    amount("Stock", $component.stock, $component.stockUnit, store.concUnits)
                    amount("Final", $component.goal, $component.goalUnit, store.concUnits)
                }
                if component.needsWeight {
                    HStack { Text("Molecular weight"); NumberField("0", value: $component.mw).multilineTextAlignment(.trailing); Text("g/mol") }
                }
            } footer: {
                if component.needsWeight { Text("Check the molecular weight on your bottle: hydrates and salts differ.") }
            }
            if kind == .mix {
                Section {
                    Toggle("Add to each tube separately", isOn: $component.separate)
                } footer: { Text("For what differs between tubes, such as the template.") }
            }
        }
        .navigationTitle(component.name)
        .navigationBarTitleDisplayMode(.inline)
        // as in the dilution, the final unit follows the stock's
        .onChange(of: component.stockUnit) { component.goalUnit = component.stockUnit }
    }

    private func amount(_ title: String, _ value: Binding<Double?>, _ unit: Binding<ConcUnit>, _ units: [ConcUnit]) -> some View {
        HStack {
            Text(title)
            NumberField("0", value: value).multilineTextAlignment(.trailing)
            UnitMenu(name: "\(title) unit", unit: unit.wrappedValue.rawValue, background: .unit) {
                UnitPicker(units: units, selection: unit.wrappedValue) { unit.wrappedValue = $0 }
            }
        }
    }
}
