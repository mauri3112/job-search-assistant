import SwiftUI

enum AppDestination: String, CaseIterable, Identifiable {
    case profile = "Profile"
    case jobSearch = "Job Search"
    case settings = "Settings"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .profile: "person.text.rectangle"
        case .jobSearch: "briefcase"
        case .settings: "gearshape"
        }
    }
}

struct AppShellView: View {
    @State private var selection: AppDestination? = .profile

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach([AppDestination.profile, .jobSearch]) { destination in
                        Label(destination.rawValue, systemImage: destination.systemImage)
                            .tag(destination)
                    }
                }
                Divider()
                Button {
                    selection = .settings
                } label: {
                    Label("Settings", systemImage: AppDestination.settings.systemImage)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding()
                .keyboardShortcut(",", modifiers: .command)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 220)
        } detail: {
            destinationView
        }
    }

    @ViewBuilder
    private var destinationView: some View {
        switch selection ?? .profile {
        case .profile:
            ContentUnavailableView(
                "Add your professional documents",
                systemImage: "doc.badge.plus",
                description: Text("Import one or more CVs to build your local profile.")
            )
        case .jobSearch:
            ContentUnavailableView(
                "No searches yet",
                systemImage: "briefcase",
                description: Text("Complete your profile and configure search preferences first.")
            )
        case .settings:
            ContentUnavailableView(
                "Settings",
                systemImage: "gearshape",
                description: Text("Configure OpenAI, output files, privacy, and scheduling.")
            )
        }
    }
}

