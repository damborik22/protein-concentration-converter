import SwiftUI
import UserNotifications

/// Rings when a step is over, also with the phone locked
final class Alarm: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Alarm()
    private let center = UNUserNotificationCenter.current()
    private static let id = "step"

    /// False if notifications are turned off for the app
    @MainActor func set(for run: TimerRun) async -> Bool {
        cancel()
        let allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        let seconds = run.ends.timeIntervalSinceNow
        guard allowed, seconds > 0 else { return allowed }
        let content = UNMutableNotificationContent()
        content.title = "\(run.step.name) is done"
        content.body = run.following.map { "Next: \($0.name)" } ?? "\(run.plan.name) is finished"
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: Self.id, content: content,
                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
        return true
    }

    func cancel() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.id])
        center.removeDeliveredNotifications(withIdentifiers: [Self.id])
    }

    // also ring while the app is open
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

struct TimerView: View {
    @Environment(Store.self) private var store
    @State private var editing: TimerProtocol?
    @State private var silent = false

    var body: some View {
        NavigationStack {
            Group {
                if let run = store.run { running(run) } else { list }
            }
            .navigationTitle(store.run?.plan.name ?? "Timers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if store.run == nil {
                        Button { editing = TimerProtocol(steps: [.init(name: "Step 1")]) } label: { Label("Add protocol", systemImage: "plus") }
                    } else {
                        Button("Stop", role: .destructive, action: stop)
                    }
                }
            }
        }
        .sheet(item: $editing) { ProtocolEditor(plan: $0) }
    }

    private var list: some View {
        AppList {
            ForEach(store.protocols) { plan in
                Section {
                    ForEach(plan.steps) { step in
                        LabeledContent(step.name, value: TimerProtocol.clock(step.seconds)).monospacedDigit()
                    }
                    HStack {
                        Button { start(plan) } label: {
                            // a list would draw the symbol in the accent color
                            Label { Text("Start") } icon: { Image(systemName: "play.fill").foregroundStyle(Color.white) }
                                .frame(maxWidth: .infinity, minHeight: 36)
                        }
                            .buttonStyle(.borderedProminent).tint(.mainButton).disabled(plan.steps.isEmpty)
                        Button { editing = plan } label: { Text("Edit").frame(minWidth: 60, minHeight: 36) }.buttonStyle(.bordered)
                    }
                } header: { Text(plan.name) }
            }
        }
    }

    private func running(_ run: TimerRun) -> some View {
        AppList {
            Section {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    let left = run.left(at: context.date)
                    VStack(spacing: 6) {
                        Text(run.step.name).font(.headline)
                        Text(left > 0 ? TimerProtocol.clock(left) : "+" + TimerProtocol.clock(left))
                            .font(.system(size: 76, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
                            .foregroundStyle(left > 0 ? Color.primary : Color.warning)
                        Text(left > 0 ? "left" : "over time").foregroundStyle(Color.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
                Button {
                    if run.following == nil { stop() } else { go(to: run.index + 1) }
                } label: {
                    Text(run.following.map { "Start: \($0.name)" } ?? "Finish").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent).tint(.mainButton)
            } footer: {
                Text(silent ? "Notifications are off for this app, so it can't ring. Turn them on in Settings."
                     : "The next step starts when you tap, so moving the tubes doesn't cost time. In silent mode the phone won't make a sound.")
            }
            Section("Steps") {
                ForEach(Array(run.plan.steps.enumerated()), id: \.element.id) { i, step in
                    Button { go(to: i) } label: {
                        HStack {
                            Image(systemName: i < run.index ? "checkmark.circle.fill" : i == run.index ? "timer" : "circle")
                                .foregroundStyle(i == run.index ? Color.current : i < run.index ? Color.accentColor : Color.secondary)
                            Text(step.name).foregroundStyle(Color.primary).fontWeight(i == run.index ? .semibold : .regular)
                            Spacer()
                            Text(TimerProtocol.clock(step.seconds)).monospacedDigit().foregroundStyle(Color.secondary)
                        }
                    }
                    .accessibilityHint("Starts this step")
                }
            }
        }
    }

    private func start(_ plan: TimerProtocol) {
        store.run = TimerRun(plan)
        ring()
    }

    private func go(to index: Int) {
        store.run?.go(to: index)
        ring()
    }

    private func ring() {
        guard let run = store.run else { return }
        Task { silent = !(await Alarm.shared.set(for: run)) }
    }

    private func stop() {
        store.run = nil
        Alarm.shared.cancel()
    }
}

struct ProtocolEditor: View {
    @State var plan: TimerProtocol
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var exists: Bool { store.protocols.contains { $0.id == plan.id } }

    var body: some View {
        NavigationStack {
            AppForm {
                Section { TextField("Protocol name", text: $plan.name) }
                Section {
                    ForEach($plan.steps) { $step in
                        VStack(alignment: .leading) {
                            TextField("Step name", text: $step.name)
                            HStack {
                                number($step.seconds, unit: 60, "min")
                                number($step.seconds, unit: 1, "s")
                            }
                        }
                    }
                    .onMove { plan.steps.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { plan.steps.remove(atOffsets: $0) }
                    Button { plan.steps.append(.init(name: "Step \(plan.steps.count + 1)")) } label: { Label("Add step", systemImage: "plus") }
                } header: { Text("Steps") } footer: { Text("Swipe a step to remove it, hold and drag to move it.") }
                if exists {
                    Button("Remove protocol", role: .destructive) { store.protocols.removeAll { $0.id == plan.id }; dismiss() }
                }
            }
            .navigationTitle("Timers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let i = store.protocols.firstIndex(where: { $0.id == plan.id }) { store.protocols[i] = plan } else { store.protocols.append(plan) }
                        dismiss()
                    }
                    .disabled(plan.name.trimmingCharacters(in: .whitespaces).isEmpty || plan.steps.isEmpty || plan.steps.contains { $0.seconds < 1 })
                }
            }
        }
        .interactiveDismissDisabled()
    }

    /// The minutes or the seconds of a step
    private func number(_ seconds: Binding<Int>, unit: Int, _ label: String) -> some View {
        let value = Binding<Double?>(
            get: { Double(unit == 60 ? seconds.wrappedValue / 60 : seconds.wrappedValue % 60) },
            set: {
                let n = Int(min($0 ?? 0, 999))
                seconds.wrappedValue = unit == 60 ? n * 60 + seconds.wrappedValue % 60 : seconds.wrappedValue / 60 * 60 + min(n, 59)
            })
        return HStack {
            NumberField("0", value: value).multilineTextAlignment(.trailing).frame(width: 60).textFieldStyle(.roundedBorder)
            Text(label).foregroundStyle(Color.secondary)
        }
    }
}
