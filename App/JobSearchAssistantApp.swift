import SwiftUI

@main
struct JobSearchAssistantApp: App {
    var body: some Scene {
        WindowGroup(Branding.productName) {
            AppShellView()
                .frame(minWidth: 1_024, minHeight: 700)
        }
        .commands {
            SidebarCommands()
        }

        Settings {
            Text("Settings")
                .frame(width: 520, height: 420)
        }
    }
}

