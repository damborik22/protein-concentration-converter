import SwiftUI

/// The same dilution from tube to tube
struct SerialView: View {
    @Environment(Store.self) private var store
    @State private var replacing = true

    private var s: SerialDilution { store.serial }
    private var plan: SerialDilution.Plan? { if case .ok(let plan) = s.outcome { plan } else { nil } }

    var body: some View {
        NavigationStack {
            PadLayout(press: press) {
                card(.start, "Tube 1", s.unit.rawValue) {
                    UnitPicker(units: store.concUnits, selection: s.unit) { store.serial.unit = $0 }
                }
                HStack(spacing: 8) {
                    PlainCard(name: "Dilution factor", hint: "Factor 1 :", text: s.factorText, active: s.field == .factor) { choose(.factor) }
                    PlainCard(name: "Number of tubes", hint: "Tubes", text: s.tubesText, active: s.field == .tubes) { choose(.tubes) }
                }
                card(.volume, "Left in each tube", s.volumeUnit.rawValue) {
                    UnitPicker(units: store.volumeUnits, selection: s.volumeUnit) { store.serial.volumeUnit = $0 }
                }
                result
            }
            .navigationTitle("Serial dilution")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PageSwitch(pages: [.dilute, .serial])
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: plan.map { s.report($0, units: store.concUnits, volumes: store.volumeUnits) } ?? "").disabled(plan == nil)
                }
            }
        }
    }

    private func card(_ field: SerialDilution.Field, _ hint: String, _ unit: String, @ViewBuilder menu: @escaping () -> some View) -> some View {
        NumberCard(name: hint, hint: hint, text: s[field], unit: unit, active: s.field == field, size: 32) {
            choose(field)
        } paste: {
            store.serial[field] = $0
            choose(field)
        } menu: { menu() }
        .modifier(CardHeight())
    }

    private func choose(_ field: SerialDilution.Field) {
        store.serial.field = field
        replacing = true
    }

    private func press(_ key: Key) {
        store.serial[s.field] = key.applied(to: s[s.field], replacing: replacing)
        replacing = false
    }

    // MARK: Result

    private var result: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch s.outcome {
            case .ok(let plan):
                step("Tube 1:", "\(volume(plan.first)) at \(concentration(plan.concentrations[0]))")
                step("Tubes 2 to \(plan.concentrations.count):", "\(volume(plan.buffer)) buffer each")
                step("Move on:", "\(volume(plan.transfer)) from tube to tube")
                if plan.isTiny {
                    Text("Moving under 1 µL is hard to pipette. Raise the volume.")
                        .font(.footnote.weight(.medium)).foregroundStyle(Color.warning)
                }
                tubes(plan)
                Button("Make tube 1 from stock") { makeFirst(plan) }
                    .font(.footnote.weight(.semibold)).foregroundStyle(Color.accentColor).padding(.horizontal, 16)
            case .incomplete: message("Enter all four numbers.")
            case .weakFactor: message("The factor has to be more than 1.")
            case .tubeCount: message("Use 2 to \(SerialDilution.most) tubes.")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
        .padding(.horizontal, 4).padding(.vertical, 8)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func step(_ name: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(name).font(.footnote).foregroundStyle(Color.secondary)
            Text(text).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }

    private func tubes(_ plan: SerialDilution.Plan) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(plan.concentrations.enumerated()), id: \.offset) { i, value in
                    VStack(spacing: 0) {
                        Text("\(i + 1)").font(.caption2).foregroundStyle(Color.secondary)
                        Text(concentration(value)).font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Tube \(i + 1), \(concentration(value))")
                }
            }
        }
    }

    private func makeFirst(_ plan: SerialDilution.Plan) {
        store.dilution.targetUnit = s.unit
        store.dilution.targetText = s.startText
        store.dilution.volumeText = Num.format(plan.first / s.volumeUnit.litres)
        store.dilution.volumeUnit = s.volumeUnit
        store.dilution.fromStock = false
        store.dilution.field = .stock
        store.tab = .dilute
    }

    private func volume(_ litres: Double) -> String { Amount.litres(litres).text(volumes: store.volumeUnits) }
    private func concentration(_ amount: Double) -> String { s.text(amount, units: store.concUnits) }
    private func message(_ text: String) -> some View { Text(text).foregroundStyle(Color.secondary).padding(.horizontal, 16) }
}

/// A number card without a unit, half as wide
private struct PlainCard: View {
    let name: String, hint: String, text: String
    let active: Bool
    let activate: () -> Void

    var body: some View {
        Button(action: activate) {
            HStack(spacing: 4) {
                Text(hint).font(.footnote.weight(.medium)).lineLimit(1)
                Spacer(minLength: 4)
                Text(text).font(.system(size: 26, weight: .semibold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.4)
                if active { Capsule().fill(Color.cursor).frame(width: 3, height: 22) }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(active ? Color.white : Color.primary)
            .background(active ? Color.active : Color.card, in: RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(PressStyle())
        .frame(height: 48)
        .accessibilityLabel(name)
        .accessibilityValue(text)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
