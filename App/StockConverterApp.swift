import SwiftUI

@main
struct StockConverterApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup { RootView().environment(store) }
    }
}
