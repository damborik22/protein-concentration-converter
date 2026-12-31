import SwiftUI
import UIKit

/// A large number to tap and type into, with its unit
struct NumberCard<Units: View>: View {
    let name: String, hint: String, text: String, unit: String
    let active: Bool
    var size: CGFloat = 46
    let activate: () -> Void
    let paste: (String) -> Void
    @ViewBuilder let menu: () -> Units
    @Environment(\.lowCards) private var low

    var body: some View {
        HStack(spacing: 8) {
            Button(action: activate) {
                // smaller digits where the card is low, as on a small phone
                Group {
                    if low { line } else {
                        ViewThatFits(in: .vertical) {
                            number(size)
                            number(size * 0.8)
                            number(size * 0.65)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(name)
            .accessibilityValue("\(text) \(unit)")
            .accessibilityAddTraits(active ? .isSelected : [])
            .contextMenu {
                Button { UIPasteboard.general.string = "\(text) \(unit)" } label: { Label("Copy", systemImage: "doc.on.doc") }
                Button {
                    if let value = UIPasteboard.general.string.flatMap(Num.parse) { paste(Num.plain(value)) }
                } label: { Label("Paste number", systemImage: "doc.on.clipboard") }
            }
            UnitMenu(name: "\(name) unit", unit: unit, background: active ? .activeUnit : .unit, menu: menu)
        }
        .buttonStyle(PressStyle())
        .padding(.leading, 20).padding(.trailing, 12).padding(.vertical, low ? 2 : 4)
        .foregroundStyle(active ? Color.white : Color.primary)
        .background(active ? Color.active : Color.card, in: RoundedRectangle(cornerRadius: 24))
    }

    private func number(_ size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(hint).font(.footnote.weight(.medium)).lineLimit(1)
            HStack(spacing: 4) {
                Text(text.isEmpty ? "–" : text)
                    .font(.system(size: size, weight: .semibold).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.4)
                cursor(size)
            }
        }
        .padding(.vertical, 5)
    }

    /// Shows where the keys type
    @ViewBuilder private func cursor(_ size: CGFloat) -> some View {
        if active { Capsule().fill(Color.cursor).frame(width: 3, height: size * 0.86) }
    }

    /// Everything in one line
    private var line: some View {
        HStack {
            Text(hint).font(.footnote.weight(.medium)).lineLimit(1)
            Spacer(minLength: 8)
            Text(text.isEmpty ? "–" : text)
                .font(.system(size: 26, weight: .semibold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.4)
            cursor(26).padding(.leading, -4)
        }
    }
}

private struct LowCardsKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Set where the cards have to be as low as possible
    var lowCards: Bool {
        get { self[LowCardsKey.self] }
        set { self[LowCardsKey.self] = newValue }
    }
}

/// The height of a card in a PadLayout
struct CardHeight: ViewModifier {
    @Environment(\.lowCards) private var low
    func body(content: Content) -> some View { content.frame(minHeight: low ? 44 : 54, maxHeight: low ? 44 : 84) }
}

/// The unit button. Its menu ends with a way to the unit chooser.
struct UnitMenu<Units: View>: View {
    let name: String, unit: String
    let background: Color
    @ViewBuilder let menu: () -> Units
    @State private var editing = false

    var body: some View {
        Menu {
            menu()
            Divider()
            Button { editing = true } label: { Label("Choose units…", systemImage: "checklist") }
        } label: {
            HStack(spacing: 6) {
                Text(unit).lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }
            .font(.body.weight(.semibold))
            .frame(width: 96)
            .frame(minHeight: 40, maxHeight: 52)
            .background(background, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .menuStyle(.button)
        .buttonStyle(PressStyle())
        .accessibilityLabel(name)
        .accessibilityValue(unit)
        .sheet(isPresented: $editing) { UnitsView() }
    }
}

/// The units of a menu, with a tick at the one in use
struct UnitPicker<Unit: Hashable & Identifiable & RawRepresentable>: View where Unit.RawValue == String {
    let units: [Unit]
    let selection: Unit
    let choose: (Unit) -> Void

    var body: some View {
        Picker("Unit", selection: Binding(get: { selection }, set: choose)) {
            // a hidden unit that is still in use stays in the menu
            ForEach(units.contains(selection) ? units : [selection] + units) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }
}

/// Big keys that are always visible
struct NumberPad: View {
    let press: (Key) -> Void
    @State private var presses = 0

    var body: some View {
        VStack(spacing: 8) {
            ForEach([[7, 8, 9], [4, 5, 6], [1, 2, 3]], id: \.self) { row in
                HStack(spacing: 8) { ForEach(row, id: \.self) { digit($0) } }
            }
            HStack(spacing: 8) {
                key(.point, "Decimal point", quiet: true) { Text(".") }
                    .keyboardShortcut(".", modifiers: [])
                digit(0)
                key(.delete, "Delete", quiet: true) { Image(systemName: "delete.left").font(.title2) }
                    .keyboardShortcut(.delete, modifiers: [])
                    .contextMenu { Button("Clear", role: .destructive) { tap(.clear) } }
                    .accessibilityAction(named: "Clear") { tap(.clear) }
            }
        }
        .sensoryFeedback(.selection, trigger: presses)
    }

    private func digit(_ d: Int) -> some View {
        key(.digit(d), "\(d)", quiet: false) { Text("\(d)") }
            .keyboardShortcut(KeyEquivalent(Character("\(d)")), modifiers: [])
    }

    private func key(_ key: Key, _ name: String, quiet: Bool, @ViewBuilder label: () -> some View) -> some View {
        Button { tap(key) } label: {
            label()
                .font(.system(size: 28, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 70)
                .background(quiet ? Color.quietKey : Color.card, in: RoundedRectangle(cornerRadius: 20))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(Color.primary)
        .accessibilityLabel(name)
    }

    private func tap(_ key: Key) {
        presses += 1
        press(key)
    }
}

/// Numbers and results above, keys below; side by side on a phone on its side
struct PadLayout<Content: View>: View {
    let press: (Key) -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        Group {
            if height == .compact {
                HStack(spacing: 12) {
                    ScrollView { VStack(spacing: 8, content: content) }
                    NumberPad(press: press)
                }
            } else {
                ViewThatFits(in: .vertical) {
                    stack
                    stack.environment(\.lowCards, true)
                    // no room for a long result either: the keys stay, the rest scrolls
                    VStack(spacing: 8) {
                        ScrollView { VStack(spacing: 8, content: content) }
                        NumberPad(press: press).padding(.top, 4).fixedSize(horizontal: false, vertical: true)
                    }
                    .environment(\.lowCards, true)
                }
                .frame(maxWidth: 560)
            }
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.page)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var stack: some View {
        VStack(spacing: 8) {
            content()
            NumberPad(press: press).padding(.top, 4).layoutPriority(-1)
        }
    }
}

/// A form field for a number; comma and dot both work
struct NumberField: View {
    let title: String
    @Binding var value: Double?
    @State private var text: String

    init(_ title: String, value: Binding<Double?>) {
        self.title = title
        _value = value
        _text = State(initialValue: value.wrappedValue.map(Num.plain) ?? "")
    }

    var body: some View {
        TextField(title, text: $text)
            .keyboardType(.decimalPad)
            .onChange(of: text) { value = Num.parse(text) }
            .onChange(of: value) { if Num.parse(text) != value { text = value.map(Num.plain) ?? "" } }
    }
}

/// Which units the menus offer
struct UnitsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AppList {
                section("Mass concentration", ConcUnit.allCases.filter { $0.dimension == .mass }.map(\.rawValue))
                section("Molar concentration", ConcUnit.allCases.filter { $0.dimension == .molar }.map(\.rawValue))
                section("Other concentration", ["×", "%", "U/µL", "U/mL"])
                Section {
                    ForEach(VolumeUnit.allCases) { row($0.rawValue) }
                } header: { Text("Volume") } footer: {
                    Text("Only ticked units appear in the menus. Mass, molar and volume each keep at least one.")
                }
            }
            .navigationTitle("Units")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func section(_ title: String, _ units: [String]) -> some View {
        Section(title) { ForEach(units, id: \.self) { row($0) } }
    }

    private func row(_ unit: String) -> some View {
        let on = store.units.contains(unit)
        return Button { store.toggle(unit) } label: {
            HStack {
                Text(unit).foregroundStyle(Color.primary)
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.accentColor : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .disabled(on && !store.canHide(unit))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A list in the colors of the keypad screens
struct AppList<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View { List { Group(content: content).listRowBackground(Color.card) }.onPage() }
}

/// A form in the colors of the keypad screens
struct AppForm<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View { Form { Group(content: content).listRowBackground(Color.card) }.onPage() }
}

private extension View {
    func onPage() -> some View { scrollContentBackground(.hidden).background(Color.page) }
}

/// Dims while pressed, at once, so every tap is seen
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension Color {
    static let page = Color(light: 0xE9EEF4, dark: 0x081320)
    static let card = Color(light: 0xFFFFFF, dark: 0x1B2838)
    static let quietKey = Color(light: 0xD3DDE8, dark: 0x2C3C4F)
    static let unit = Color(light: 0xE9EEF4, dark: 0x2C3C4F)
    // the midnight and the red of the app icon; red only shows where you are and what to press
    static let active = Color(light: 0x0A3157, dark: 0x164A7E)
    static let activeUnit = Color(light: 0x294B70, dark: 0x2F6296)
    /// Behind white text. The icon's own red is too light for that.
    static let mainButton = Color(light: 0xCB2640, dark: 0xD0304A)
    /// Red text and symbols
    static let current = Color(light: 0xC4203A, dark: 0xFF8092)
    /// On an active card
    static let cursor = Color(light: 0xF5495F, dark: 0xFF7285)
    static let warning = Color(light: 0xA34A00, dark: 0xFFB266)

    private init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}
