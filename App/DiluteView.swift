import SwiftUI

struct DiluteView: View {
    @Environment(Store.self) private var store
    @State private var replacing = true

    private var d: Dilution { store.dilution }

    var body: some View {
        NavigationStack {
            PadLayout(press: press) {
                card(.stock, "Stock", d.stockUnit.rawValue) {
                    UnitPicker(units: store.concUnits, selection: d.stockUnit) { store.dilution.setStockUnit($0) }
                }
                card(.target, "Target", d.targetUnit.rawValue) {
                    UnitPicker(units: store.concUnits, selection: d.targetUnit) { store.dilution.targetUnit = $0 }
                }
                card(.volume, d.fromStock ? "Stock volume I have" : "Final volume", d.volumeUnit.rawValue) {
                    UnitPicker(units: store.volumeUnits, selection: d.volumeUnit) { store.dilution.volumeUnit = $0 }
                }
                result
            }
            .navigationTitle("Dilution")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { PageSwitch(pages: [.dilute, .serial]) }
        }
    }

    private func card(_ field: Dilution.Field, _ hint: String, _ unit: String, @ViewBuilder menu: @escaping () -> some View) -> some View {
        NumberCard(name: hint, hint: hint, text: d[field], unit: unit, active: d.field == field, size: 32) {
            store.dilution.field = field
            replacing = true
        } paste: {
            store.dilution.field = field
            store.dilution[field] = $0
            replacing = true
        } menu: { menu() }
        .modifier(CardHeight())
    }

    private func press(_ key: Key) {
        store.dilution[d.field] = key.applied(to: d[d.field], replacing: replacing)
        replacing = false
    }

    // MARK: Result

    private var result: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch d.outcome(mw: store.converter.mw) {
            case .ok(let r):
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    part(r.stock, "stock")
                    Text("+").foregroundStyle(Color.secondary)
                    part(r.diluent, "buffer")
                }
                if let first = r.first {
                    warning("Under 1 µL. Dilute the stock 1:\(first.fold) first, then take \(volume(first.volume)) of that and \(volume(r.total - first.volume)) buffer.")
                } else if r.isTiny {
                    warning("Under 1 µL is hard to pipette.")
                }
                HStack {
                    Text("1:\(Num.format(r.fold, digits: 4)), makes \(volume(r.total))")
                    Spacer()
                    flip
                }
                .font(.footnote).foregroundStyle(Color.secondary)
            case .incomplete: message("Enter all three numbers.")
            case .tooStrong: message("The target is stronger than the stock.")
            case .mismatch: message("\(d.stockUnit.rawValue) and \(d.targetUnit.rawValue) can't be compared.")
            case .needsWeight: message("Choose a protein to go between mass and molar units.")
            }
            if d.stockUnit.needsWeight(with: d.targetUnit) { proteinMenu }
        }
        .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
        .padding(.horizontal, 20).padding(.vertical, 8)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func part(_ litres: Double, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(volume(litres)).font(.title.weight(.bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
            Text(name).font(.footnote).foregroundStyle(Color.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var flip: some View {
        Button(d.fromStock ? "Set final volume" : "Use up my stock") {
            store.dilution.fromStock.toggle()
            store.dilution.field = .volume
            replacing = true
        }
        .fontWeight(.semibold)
        .foregroundStyle(Color.accentColor)
    }

    private var proteinMenu: some View {
        Menu {
            ForEach(store.proteins) { p in Button("\(p.name), \(Num.grouped(p.mw)) Da") { store.use(p) } }
        } label: {
            Label(store.converter.mw.map { "\(store.selected?.name ?? "Other weight"), \(Num.grouped($0)) Da" } ?? "Choose a protein",
                  systemImage: "chevron.up.chevron.down")
                .font(.footnote.weight(.semibold))
        }
    }

    private func volume(_ litres: Double) -> String { Amount.litres(litres).text(volumes: store.volumeUnits) }

    private func message(_ text: String) -> some View { Text(text).foregroundStyle(Color.secondary) }

    private func warning(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.medium)).foregroundStyle(Color.warning).fixedSize(horizontal: false, vertical: true)
    }
}
