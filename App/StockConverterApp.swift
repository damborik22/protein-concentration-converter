import SwiftUI
import UserNotifications

@main
struct StockConverterApp: App {
    @State private var store = Store()

    init() { UNUserNotificationCenter.current().delegate = Alarm.shared }

    var body: some Scene {
        WindowGroup { RootView().environment(store) }
    }
}
