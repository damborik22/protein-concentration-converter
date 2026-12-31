import SwiftUI

struct AverageView: View {
    @Environment(Store.self) private var store
    @State private var replacing = true

    private var r: Readings { store.readings }

    var body: some View {
        NavigationStack {
            PadLayout(press: press) {
                result
                readings
                NumberCard(name: "Reading", hint: "Reading \(r.values.count + 1)", text: r.entry, unit: r.unit.rawValue, active: true, size: 32,
                           activate: { replacing = true }, paste: { store.readings.entry = $0; replacing = true }) {
                    UnitPicker(units: store.concUnits, selection: r.unit) { store.readings.unit = $0 }
                }
                .modifier(CardHeight())
                Button(action: add) {
                    Label("Add reading", systemImage: "plus").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(Color.white)
                        .background(Color.mainButton, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(PressStyle())
                .keyboardShortcut(.return, modifiers: [])
            }
            .navigationTitle("Average")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PageSwitch(pages: [.convert, .average])
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear") { store.readings.values = []; store.readings.entry = "0" }.disabled(r.values.isEmpty)
                }
            }
        }
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let mean = r.mean {
                Text("\(Num.format(mean, digits: 4)) \(r.unit.rawValue)").font(.largeTitle.weight(.bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
                Text(spread).font(.footnote).foregroundStyle(Color.secondary)
                HStack {
                    Button("Dilute this") {
                        store.dilution.stockText = Num.format(mean, digits: 4)
                        store.dilution.setStockUnit(r.unit)
                        store.tab = .dilute
                    }
                    if MassUnit(rawValue: r.unit.rawValue) != nil || MolarUnit(rawValue: r.unit.rawValue) != nil {
                        Button("Convert this") { convert(mean) }
                    }
                }
                .buttonStyle(.bordered).font(.subheadline.weight(.semibold))
            } else {
                Text("Type each reading and add it. The average appears here.").foregroundStyle(Color.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private var spread: String {
        guard let sd = r.sd, let cv = r.cv else { return "1 reading" }
        return "\(r.values.count) readings, ± \(Num.format(sd, digits: 2)) SD (\(String(format: "%.1f", cv)) %)"
    }

    private var readings: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(r.values.enumerated()), id: \.offset) { i, value in
                    Button { store.readings.values.remove(at: i) } label: {
                        HStack(spacing: 6) {
                            Text(Num.plain(value)).monospacedDigit()
                            Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                        }
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(Color.card, in: Capsule())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("Remove reading \(Num.plain(value))")
                }
            }
        }
        .frame(height: 44)
    }

    private func press(_ key: Key) {
        store.readings.entry = key.applied(to: r.entry, replacing: replacing)
        replacing = false
    }

    private func add() {
        store.readings.add()
        replacing = true
    }

    private func convert(_ mean: Double) {
        let text = Num.format(mean, digits: 4)
        if let unit = MassUnit(rawValue: r.unit.rawValue) {
            store.converter.setMassUnit(unit); store.converter.setMass(text)
        } else if let unit = MolarUnit(rawValue: r.unit.rawValue) {
            store.converter.setMolarUnit(unit); store.converter.setMolar(text)
        }
        store.tab = .convert
    }
}
