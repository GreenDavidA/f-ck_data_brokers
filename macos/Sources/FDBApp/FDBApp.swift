// The app itself: one window, one settings pane, and the two objects everything else is built from.

import SwiftUI

@main
struct FDBApp: App {
    @StateObject private var config = Config()

    var body: some Scene {
        WindowGroup("Fuck Data Brokers") {
            ContentView(config: config)
        }
        Settings {
            SettingsView(config: config)
        }
    }
}
