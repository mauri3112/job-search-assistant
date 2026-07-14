import SwiftUI

@main
@MainActor
struct JobSearchAssistantApp: App {
    @State private var model = AppViewModel.applicationDefault()

    var body: some Scene {
        WindowGroup(Branding.productName) {
            AppShellView(model: model)
                .frame(minWidth: 1_024, minHeight: 700)
        }
        .commands {
            SidebarCommands()
            CommandMenu("Navigate") {
                Button("Profile") { model.select(.profile) }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Job Search") { model.select(.jobSearch) }
                    .keyboardShortcut("2", modifiers: .command)
                Divider()
                Button("Settings") { model.select(.settings) }
                    .keyboardShortcut(",", modifiers: .command)
            }
        }

        Settings {
            SettingsView(model: model.settings)
                .frame(width: 720, height: 650)
        }
    }
}
