import SwiftUI
import XCTest
@testable import StockConverter

/// Draws the screens with example data, to be looked at by a person. Fails only if one cannot be drawn.
@MainActor final class ScreenTests: XCTestCase {
    /// iPhone SE, 39 points taller because the test phone has a higher status bar
    private let small = CGSize(width: 375, height: 706), phone = CGSize(width: 402, height: 874)
    private let side = CGSize(width: 874, height: 402)

    /// The same tests run on an iPhone and on an iPad; the iPad draws only what differs there.
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func store(_ tab: AppTab) throws -> Store {
        let name = "screens-\(UUID().uuidString)"
        let store = Store(defaults: try XCTUnwrap(UserDefaults(suiteName: name)))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
        store.add([("GFP", 26900), ("Lysozyme", 14300), ("Trypsin", 23300)].map { Protein(name: $0.0, mw: $0.1) })
        store.readings.values = [1.12, 1.08, 1.15]
        store.tab = tab
        return store
    }

    private func draw(_ name: String, _ view: some View, _ store: Store, _ size: CGSize? = nil, dark: Bool = false) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        if let size { window.frame = CGRect(origin: .zero, size: size) }
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        let host = UIHostingController(rootView: view.environment(store))
        if size == side { host.traitOverrides.verticalSizeClass = .compact }
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1.5))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        // the simulator shares the Mac's disk
        try FileManager.default.createDirectory(atPath: "/tmp/shots", withIntermediateDirectories: true)
        try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: "/tmp/shots/\(name).png"))
    }

    func testDrawTabs() async throws {
        for (tab, name) in [(AppTab.convert, "convert"), (.dilute, "dilute"), (.serial, "serial"), (.average, "average")] {
            let store = try store(tab)
            if isPad { try await draw("pad-\(name)", RootView(), store); continue }
            try await draw("small-\(name)", RootView(), store, small)
            try await draw("side-\(name)", RootView(), store, side)
        }
        if isPad { return }
        try await draw("dark-average", RootView(), try store(.average), phone, dark: true)
        try await draw("dark-convert", RootView(), try store(.convert), phone, dark: true)
        try await draw("phone-timers", RootView(), try store(.timer), phone)
        try await draw("dark-timers", RootView(), try store(.timer), phone, dark: true)
        let running = try store(.timer)
        running.run = TimerRun(.heatShock)
        try await draw("dark-timer", RootView(), running, phone, dark: true)
        try await draw("dark-dilute", RootView(), try store(.dilute), phone, dark: true)
        let lists = try store(.recipes)
        try await draw("dark-recipes", RootView(), lists, phone, dark: true)
        try await draw("dark-buffer", NavigationStack { RecipeView(id: lists.recipes[0].id) }, lists, phone, dark: true)
        try await draw("dark-buffer-edit", RecipeEditor(recipe: lists.recipes[0]), lists, phone, dark: true)
        try await draw("dark-proteins", NavigationStack { ProteinsView() }, lists, phone, dark: true)
        try await draw("dark-more", RootView(), try store(.more), phone, dark: true)
        try await draw("dark-units", UnitsView(), lists, phone, dark: true)
        try await draw("dark-about", AboutView(), lists, phone, dark: true)
        try await draw("phone-dilute", RootView(), try store(.dilute), phone)
    }

    func testDrawSequence() async throws {
        let store = try store(.sequence)
        if !isPad { try await draw("small-sequence-empty", RootView(), store, small) }
        store.sequence.text = """
        >Lysozyme with a His-tag
        MHHHHHHENLYFQGKVFGRCELAAAMKRHGLDNYRGYSLGNWVCAAKFESNFNTQATNRNTDGSTDYGILQINSRWWCNDGRTPGSRNLCNIPCSALLSSDITASVNCAKKIVSDGNGMNAWVAWRNRCKGTDVQAWIRGCRL
        """
        if isPad { return try await draw("pad-sequence", RootView(), store) }
        try await draw("small-sequence", RootView(), store, small)
        try await draw("dark-sequence", RootView(), store, phone, dark: true)
        // tall, to see the whole list
        try await draw("tall-sequence", RootView(), store, CGSize(width: 402, height: 1700), dark: true)
        store.sequence.first = 14
        try await draw("tall-sequence-cut", RootView(), store, CGSize(width: 402, height: 1700))
        store.sequence.text = "MKXR"
        try await draw("phone-sequence-wrong", RootView(), store, phone)
        try await draw("dark-serial", RootView(), try self.store(.serial), phone, dark: true)
    }

    func testDrawDilutionWithWarning() async throws {
        if isPad { return }
        let store = try store(.dilute)
        store.dilution.targetText = "0.5"
        store.dilution.targetUnit = .uM
        store.dilution.volumeText = "50"
        try await draw("phone-dilute-warning", RootView(), store, phone)
        try await draw("small-dilute-warning", RootView(), store, small)
    }

    func testDrawRecipesAndTimer() async throws {
        let store = try store(.recipes)
        if isPad { return try await draw("pad-buffer", NavigationStack { RecipeView(id: store.recipes[0].id) }, store) }
        for (recipe, name) in zip(store.recipes, ["buffer", "mix"]) {
            try await draw("phone-\(name)", NavigationStack { RecipeView(id: recipe.id) }, store, phone)
            try await draw("phone-\(name)-edit", RecipeEditor(recipe: recipe), store, phone)
        }
        let component = store.recipes[0].components[2]
        try await draw("phone-component", NavigationStack { ComponentEditor(component: .constant(component), kind: .buffer) }, store, phone)
        store.run = TimerRun(.heatShock)
        try await draw("phone-timer", TimerView(), store, phone)
        try await draw("phone-timer-edit", ProtocolEditor(plan: .heatShock), store, phone)
        try await draw("phone-units", UnitsView(), store, phone)
        try await draw("phone-about", AboutView(), store, phone)
    }
}
