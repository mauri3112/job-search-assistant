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
        .task { await model.load() }
    }

    private var openAISection: some View {
        SettingsCard(title: "OpenAI", systemImage: "sparkles") {
            VStack(alignment: .leading, spacing: 12) {
                if model.hasStoredAPIKey {
                    HStack {
                        Label("API key stored in Keychain", systemImage: "checkmark.shield.fill")
                            .foregroundStyle(.green)
                        Spacer()
                        Button("Remove", role: .destructive) {
                            Task { await model.removeAPIKey() }
                        }
                    }
                } else {
                    HStack {
                        SecureField("OpenAI API key", text: $model.apiKeyDraft)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("settings.apiKey")
                        Button("Save") {
                            Task { await model.saveAPIKey() }
                        }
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
                    Button {
                        Task { await model.refreshModels() }
                    } label: {
                        if model.modelRefreshState == .refreshing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("Refresh models")
                        }
                    }
                    .disabled(!model.hasStoredAPIKey || model.modelRefreshState == .refreshing)
                    .help("Refresh model identifiers available to this API key")
                    .accessibilityIdentifier("settings.models.refresh")
                    Button("Test Connection") {
                        Task { await model.testConnection() }
                    }
                    .disabled(model.connectionState == .testing)
                    .accessibilityIdentifier("settings.connection.test")
                }
                modelRefreshLabel
            }
        }
    }

    @ViewBuilder
    private var modelRefreshLabel: some View {
        switch model.modelRefreshState {
        case .idle, .refreshing:
            EmptyView()
        case let .refreshed(count):
            Label("Loaded \(count) model identifiers from OpenAI", systemImage: "arrow.clockwise.circle.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
        case let .failed(message):
            Label(message, systemImage: "xmark.octagon.fill")
                .font(.callout)
                .foregroundStyle(.red)
                .accessibilityIdentifier("settings.models.error")
        }
    }

    @ViewBuilder
    private var connectionLabel: some View {
        switch model.connectionState {
        case .notTested:
            Label("Connection not tested", systemImage: "circle.dashed")
                .foregroundStyle(.secondary)
        case .testing:
            HStack {
                ProgressView().controlSize(.small)
                Text("Testing authentication and structured output…")
            }
        case .connected:
            if let summary = model.connectionSummary {
                Label(
                    "Connected with \(summary.model) · \(summary.availableModelCount) models · \(summary.inputTokens + summary.outputTokens) probe tokens",
                    systemImage: "checkmark.circle.fill"
                )
                .foregroundStyle(.green)
            } else {
                Label("Authentication and structured output available", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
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
                Text(
                    "Original documents are copied into managed local storage. Package creation uses temporary folders and never overwrites existing output."
                )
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
                TextField("Job search query", text: $model.scheduleQuery)
                    .textFieldStyle(.roundedBorder)
                    .disabled(model.schedulingState.isBusy)
                    .accessibilityIdentifier("settings.schedule.query")
                Toggle("Run scheduled discovery and analysis", isOn: schedulingBinding)
                    .disabled(model.schedulingState.isBusy || !canConfigureScheduling)
                    .accessibilityIdentifier("settings.schedule.enabled")
                schedulingStatusLabel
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
                if model.schedulingEnabled {
                    Button("Save schedule changes") {
                        Task { await model.setSchedulingEnabled(true) }
                    }
                    .disabled(model.scheduleQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("settings.schedule.save")
                }
                InlineBanner(
                    message:
                        "Background scheduling uses the signed login helper and remains best-effort when macOS is asleep or conserving energy.",
                    systemImage: "info.circle.fill",
                    tint: .blue
                )
                Text(
                    "Scheduled work is limited to public job discovery and fit analysis. It never generates letters, prepares folders, or submits applications."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    private var schedulingBinding: Binding<Bool> {
        Binding(
            get: { model.schedulingEnabled },
            set: { enabled in Task { await model.setSchedulingEnabled(enabled) } }
        )
    }

    private var canConfigureScheduling: Bool {
        if case .unavailable = model.schedulingState { return false }
        return true
    }

    @ViewBuilder
    private var schedulingStatusLabel: some View {
        switch model.schedulingState {
        case .checking:
            HStack {
                ProgressView().controlSize(.small)
                Text("Checking embedded scheduler helper…")
            }
            .foregroundStyle(.secondary)
        case .registering:
            HStack {
                ProgressView().controlSize(.small)
                Text("Updating Login Items…")
            }
        case .enabled:
            Label("Scheduler login item enabled", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .notRegistered:
            Label("Scheduler login item is not registered", systemImage: "circle")
                .foregroundStyle(.secondary)
        case .requiresApproval:
            VStack(alignment: .leading, spacing: 6) {
                Label(
                    "Approval required in System Settings → General → Login Items",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .foregroundStyle(.orange)
                Button("Refresh approval status") { model.refreshSchedulingStatus() }
                    .controlSize(.small)
            }
        case let .unavailable(message):
            Label(message, systemImage: "nosign")
                .foregroundStyle(.secondary)
        case let .failed(message):
            VStack(alignment: .leading, spacing: 6) {
                Label(message, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                Button("Retry status check") { model.refreshSchedulingStatus() }
                    .controlSize(.small)
            }
        }
    }

    private var privacySection: some View {
        SettingsCard(title: "Privacy", systemImage: "hand.raised") {
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Keep local search history", isOn: $model.keepSearchHistory)
                Toggle("Include redacted diagnostics in exports", isOn: $model.allowDiagnostics)
                Text(
                    "Profiles, chat history, documents, and application drafts stay on this Mac. OpenAI requests use store: false. Managed data relies on the macOS sandbox and FileVault rather than app-level encryption."
                )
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
