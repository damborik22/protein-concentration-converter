import SwiftUI

/// What ProtParam tells about a pasted sequence
struct SequenceView: View {
    @Environment(Store.self) private var store
    @State private var adding = false
    @FocusState private var typing: Bool

    private var input: ProteinSequence.Input { ProteinSequence.read(store.sequence.text) }

    var body: some View {
        let input = input
        let whole = input.sequence
        let part = whole.flatMap { $0.part(store.sequence.first ?? 1, store.sequence.last ?? $0.count) }
        NavigationStack {
            AppForm {
                entry(input)
                if let whole { cut(whole) }
                if let part {
                    main(part)
                    more(part)
                    composition(part)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Sequence")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear") { store.sequence.text = "" }.disabled(store.sequence.text.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: part?.report(name: input.name) ?? "").disabled(part == nil)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { typing = false }
                }
            }
            .sheet(isPresented: $adding) {
                ProteinEditor(protein: nil, name: input.name ?? "", mw: part.map { ($0.weight * 10).rounded() / 10 })
            }
        }
    }

    // MARK: Entry

    private func entry(_ input: ProteinSequence.Input) -> some View {
        @Bindable var store = store
        return Section {
            TextField("Paste a sequence, plain or FASTA", text: $store.sequence.text, axis: .vertical)
                .lineLimit(2...6)
                .font(.callout.monospaced())
                .autocorrectionDisabled().textInputAutocapitalization(.characters)
                .focused($typing)
            PasteButton(payloadType: String.self) { texts in
                guard let text = texts.first else { return }
                Task { @MainActor in store.sequence.text = text }
            }
            .buttonBorderShape(.capsule)
        } footer: {
            if let bad = input.unknown.first {
                Text("\(String(bad.letter)) at position \(bad.position) is not an amino acid. Correct it to see the results.").foregroundStyle(Color.warning)
            } else if input.looksLikeDNA {
                Text("This looks like DNA. Paste the protein sequence.").foregroundStyle(Color.warning)
            } else if input.hasMore {
                Text("Only the first of the pasted sequences is used.")
            }
        }
    }

    // MARK: Part

    private func cut(_ whole: ProteinSequence) -> some View {
        @Bindable var store = store
        let first = store.sequence.first ?? 1, last = store.sequence.last ?? whole.count
        return Section {
            ForEach(whole.sites, id: \.self) { site in
                let kept = whole.kept(site)
                let on = kept == first...max(first, last)
                Button {
                    store.sequence.first = on ? nil : kept.lowerBound
                    store.sequence.last = on ? nil : kept.upperBound
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Cut with \(site.protease)").foregroundStyle(Color.primary)
                            Text("Keeps \(kept.lowerBound) to \(kept.upperBound)").font(.footnote).foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.accentColor : Color.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            HStack {
                Text("Residues")
                Spacer()
                number("First", $store.sequence.first, 1)
                Text("to").foregroundStyle(Color.secondary)
                number("Last", $store.sequence.last, whole.count)
            }
        } header: { Text("Part to use") } footer: {
            if whole.part(first, last) == nil {
                Text("Choose residues between 1 and \(whole.count).").foregroundStyle(Color.warning)
            }
        }
    }

    private func number(_ name: String, _ value: Binding<Int?>, _ usual: Int) -> some View {
        TextField(name, value: value, format: .number.grouping(.never), prompt: Text("\(usual)"))
            .keyboardType(.numberPad).multilineTextAlignment(.trailing).monospacedDigit()
            .focused($typing)
            .frame(width: 64)
    }

    // MARK: Results

    private func main(_ s: ProteinSequence) -> some View {
        Section {
            row("Molecular weight", "\(Num.grouped((s.weight * 10).rounded() / 10)) Da")
            row("Theoretical pI", decimals(s.isoelectricPoint, 2))
            row("ε at 280 nm", "\(Num.grouped(s.extinction(bridged: false))) M⁻¹ cm⁻¹")
            row("Abs of 1 mg/mL", decimals(s.absorbance(bridged: false), 3))
            if s.number(of: "C") > 1 {
                row("ε with disulfides", "\(Num.grouped(s.extinction(bridged: true))) M⁻¹ cm⁻¹")
                row("Abs with disulfides", decimals(s.absorbance(bridged: true), 3))
            }
            Button { typing = false; adding = true } label: {
                Label("Add to my proteins", systemImage: "plus").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(Color.white)
                    .background(Color.mainButton, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(PressStyle())
            .listRowInsets(EdgeInsets())
        } header: { Text("\(s.count) amino acids") } footer: {
            if s.number(of: "W") == 0 {
                Text("There is no Trp, so the real ε can differ by more than 10 %.")
            }
        }
    }

    private func more(_ s: ProteinSequence) -> some View {
        Section("Properties") {
            if let index = s.instability {
                row("Instability index", "\(decimals(index, 2)), \(index < 40 ? "stable" : "unstable")")
            }
            row("Aliphatic index", decimals(s.aliphatic, 2))
            row("GRAVY", decimals(s.gravy, 3))
            row("Charge at pH 7.4", decimals(s.charge(pH: 7.4), 1))
            row("Asp + Glu", "\(s.number(of: "DE"))")
            row("Arg + Lys", "\(s.number(of: "RK"))")
            row("Half-life in E. coli", s.halfLife.coli)
            row("Half-life in yeast", s.halfLife.yeast)
            row("Half-life in mammals", s.halfLife.mammal)
            row("Formula", s.formula)
        }
    }

    private func composition(_ s: ProteinSequence) -> some View {
        Section {
            DisclosureGroup("Amino acid composition") {
                ForEach(s.composition) { share in
                    HStack {
                        Text("\(share.name) (\(String(share.letter)))")
                        Spacer()
                        Text("\(share.count)").frame(width: 50, alignment: .trailing)
                        Text("\(decimals(share.percent, 1)) %").foregroundStyle(Color.secondary).frame(width: 80, alignment: .trailing)
                    }
                    .monospacedDigit()
                    .accessibilityElement(children: .combine)
                }
            }
        } footer: { Text("Same methods as ProtParam at ExPASy. Predictions, not measurements.") }
    }

    private func row(_ name: String, _ value: String) -> some View {
        LabeledContent(name) { Text(value).monospacedDigit().foregroundStyle(Color.primary).textSelection(.enabled) }
    }

    private func decimals(_ x: Double, _ digits: Int) -> String { String(format: "%.\(digits)f", x) }
}
