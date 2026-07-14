import SwiftUI

struct AppShellView: View {
    @Bindable var model: AppViewModel

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                List(selection: $model.destination) {
                    ForEach([AppDestination.profile, .jobSearch]) { destination in
                        Label(destination.rawValue, systemImage: destination.systemImage)
                            .tag(destination)
                            .accessibilityIdentifier("sidebar.\(destination.rawValue)")
                    }
                }
                .listStyle(.sidebar)
                Divider()
                Button {
                    model.select(.settings)
                } label: {
                    HStack {
                        Label("Settings", systemImage: AppDestination.settings.systemImage)
                        Spacer()
                        Text("⌘,")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    model.destination == .settings ? Color.accentColor.opacity(0.14) : .clear,
                    in: RoundedRectangle(cornerRadius: 7)
                )
                .padding(8)
                .keyboardShortcut(",", modifiers: .command)
                .help("Open Settings")
                .accessibilityIdentifier("sidebar.Settings")
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 280)
        } detail: {
            destinationView
                .id(model.destination)
        }
        .preferredColorScheme(preferredColorScheme)
    }

    @ViewBuilder
    private var destinationView: some View {
        switch model.destination {
        case .profile:
            ProfileView(model: model.profile)
        case .jobSearch:
            JobSearchView(
                model: model.jobSearch,
                profile: model.profile,
                applications: model.applications
            )
        case .settings:
            SettingsView(model: model.settings)
        }
    }

    private var preferredColorScheme: ColorScheme? {
        switch model.settings.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
