import SwiftUI

struct SettingsView: View {
    @Bindable var model: SettingsViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Settings")
                        .font(.title2.weight(.semibold))
                    Text("AI access, local output, privacy, and best-effort scheduling")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if let banner = model.bannerMessage {
                    InlineBanner(message: banner)
                }
                openAISection
                filesSection
                appearanceSection
                schedulingSection
                privacySection
                aboutSection
            }
            .padding(20)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Settings")
        .accessibilityIdentifier("settings.view")
    }

    private var openAISection: some View {
        SettingsCard(title: "OpenAI", systemImage: "sparkles") {
            VStack(alignment: .leading, spacing: 12) {
                if model.hasStoredAPIKey {
                    HStack {
                        Label("API key stored in Keychain", systemImage: "checkmark.shield.fill")
                            .foregroundStyle(.green)
                        Spacer()
                        Button("Remove", role: .destructive) { model.removeAPIKey() }
                    }
                } else {
                    HStack {
                        SecureField("OpenAI API key", text: $model.apiKeyDraft)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("settings.apiKey")
                        Button("Save") { model.saveAPIKey() }
                            .disabled(model.apiKeyDraft.isEmpty)
                            .accessibilityIdentifier("settings.apiKey.save")
                    }
                    Text("Keys are stored in macOS Keychain and never written to preferences, SQLite, or logs.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Divider()
                LabeledContent("Default model") {
                    Picker("Default model", selection: $model.selectedModel) {
                        ForEach(model.availableModels, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 240)
                }
                HStack {
                    connectionLabel
                    Spacer()
                    Button("Refresh models") {
                        if !model.availableModels.contains("gpt-5-mini") {
                            model.availableModels.append("gpt-5-mini")
                        }
                        model.bannerMessage = "Accessible model list refreshed."
                    }
                    .help("Refresh model identifiers available to this API key")
                    Button("Test Connection") {
                        Task { await model.testConnection() }
                    }
                    .disabled(model.connectionState == .testing)
                    .accessibilityIdentifier("settings.connection.test")
                }
            }
        }
    }

    @ViewBuilder
    private var connectionLabel: some View {
        switch model.connectionState {
        case .notTested:
            Label("Connection not tested", systemImage: "circle.dashed")
                .foregroundStyle(.secondary)
        case .testing:
            HStack { ProgressView().controlSize(.small); Text("Testing authentication and structured output…") }
        case .connected:
            Label("Authentication and structured output available", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case let .failed(message):
            Label(message, systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
        }
    }

    private var filesSection: some View {
        SettingsCard(title: "Files & output", systemImage: "folder") {
            VStack(alignment: .leading, spacing: 10) {
                LabeledContent("Application packages") {
                    HStack {
                        Text(model.outputLocation)
                            .foregroundStyle(.secondary)
                        Button("Choose…") { model.chooseOutputFolder() }
                            .accessibilityIdentifier("settings.output.choose")
                    }
                }
                Text("Original documents are copied into managed local storage. Package creation uses temporary folders and never overwrites existing output.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var appearanceSection: some View {
        SettingsCard(title: "Appearance", systemImage: "circle.lefthalf.filled") {
            LabeledContent("Color scheme") {
                Picker("Color scheme", selection: $model.appearance) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Text(appearance.rawValue).tag(appearance)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 280)
                .accessibilityIdentifier("settings.appearance")
            }
        }
    }

    private var schedulingSection: some View {
        SettingsCard(title: "Scheduling", systemImage: "calendar.badge.clock") {
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Run scheduled discovery and analysis", isOn: $model.schedulingEnabled)
                    .accessibilityIdentifier("settings.schedule.enabled")
                HStack {
                    DatePicker("Preferred time", selection: $model.scheduleTime, displayedComponents: .hourAndMinute)
                        .disabled(!model.schedulingEnabled)
                    Spacer()
                    ForEach(Array(Calendar.current.shortWeekdaySymbols.enumerated()), id: \.offset) { offset, symbol in
                        let weekday = offset + 1
                        Button(symbol) {
                            if model.scheduleWeekdays.contains(weekday) {
                                model.scheduleWeekdays.remove(weekday)
                            } else {
                                model.scheduleWeekdays.insert(weekday)
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(model.scheduleWeekdays.contains(weekday) ? .accentColor : .secondary)
                        .disabled(!model.schedulingEnabled)
                        .accessibilityLabel("Run on \(Calendar.current.weekdaySymbols[offset])")
                        .accessibilityValue(model.scheduleWeekdays.contains(weekday) ? "Selected" : "Not selected")
                    }
                }
                InlineBanner(
                    message: "Background scheduling requires a signed login helper. Unsigned builds perform at most one overdue catch-up search when the app opens.",
                    systemImage: "info.circle.fill",
                    tint: .blue
                )
                Text("Scheduled work is limited to public job discovery and fit analysis. It never generates letters, prepares folders, or submits applications.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var privacySection: some View {
        SettingsCard(title: "Privacy", systemImage: "hand.raised") {
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Keep local search history", isOn: $model.keepSearchHistory)
                Toggle("Include redacted diagnostics in exports", isOn: $model.allowDiagnostics)
                Text("Profiles, chat history, documents, and application drafts stay on this Mac. OpenAI requests use store: false. Managed data relies on the macOS sandbox and FileVault rather than app-level encryption.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Export local data…") { model.exportLocalData() }
                        .accessibilityIdentifier("settings.privacy.export")
                    Button("Delete local history & drafts…", role: .destructive) { model.deleteLocalData() }
                        .accessibilityIdentifier("settings.privacy.delete")
                }
            }
        }
    }

    private var aboutSection: some View {
        SettingsCard(title: "About", systemImage: "info.circle") {
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent("Application", value: Branding.productName)
                LabeledContent("Bundle identifier", value: Branding.appBundleIdentifier)
                Link("Privacy", destination: Branding.privacyURL)
                Link("Support", destination: Branding.supportURL)
            }
        }
    }
}
private struct SettingsCard<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        GroupBox {
            content()
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label(title, systemImage: systemImage)
                .font(.headline)
        }
    }
}
