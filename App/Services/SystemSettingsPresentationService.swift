import Foundation
import JobSearchAI
import JobSearchDomain
import JobSearchPersistence
import JobSearchPlatform
import ServiceManagement
import UserNotifications

@MainActor
final class SystemSettingsPresentationService: SettingsPresentationService {
    private static let apiKeyAccount = "openai-api-key"

    private let credentialStore: any SecureCredentialStore
    private let provider: any LLMProvider
    private let connectionTester: OpenAIConnectionTester
    private let loginItem: SMAppService
    private let helperURL: URL
    private let searchRepository: SearchRepository?
    private let scheduleRepository: ScheduleRepository?
    private let persistenceError: String?

    private static let scheduledConfigurationID = SearchConfigurationID(
        rawValue: UUID(uuidString: "00000000-0000-0000-0000-000000001001")!
    )
    private static let hostedSourceID = SearchSourceID(
        rawValue: UUID(uuidString: "00000000-0000-0000-0000-000000001002")!
    )
    private static let scheduleID = ScheduleID(
        rawValue: UUID(uuidString: "00000000-0000-0000-0000-000000001003")!
    )

    init(bundle: Bundle = .main) {
        let configuredAccessGroup = bundle.object(forInfoDictionaryKey: "JSAKeychainAccessGroup") as? String
        let accessGroup = configuredAccessGroup.flatMap { value in
            value.contains("$(") || value.isEmpty ? nil : value
        }
        let store = KeychainCredentialStore(
            service: Branding.appBundleIdentifier,
            accessGroup: accessGroup
        )
        let client = OpenAIResponsesClient(transport: URLSessionTransport.ephemeral()) {
            guard let data = try await store.read(account: Self.apiKeyAccount),
                let key = String(data: data, encoding: .utf8),
                !key.isEmpty
            else {
                throw PresentationSettingsError.missingAPIKey
            }
            return key
        }

        credentialStore = store
        provider = client
        connectionTester = OpenAIConnectionTester(provider: client)
        loginItem = SMAppService.loginItem(identifier: Branding.helperBundleIdentifier)
        helperURL = bundle.bundleURL
            .appending(path: "Contents/Library/LoginItems")
            .appending(path: "JobSearchAssistantScheduler.app")

        do {
            let appGroup =
                bundle.object(forInfoDictionaryKey: "JSAAppGroupIdentifier") as? String
                ?? Branding.appGroupIdentifier
            let container = try ManagedContainerSelector(
                applicationIdentifier: Branding.appBundleIdentifier,
                appGroupIdentifier: appGroup
            ).select()
            let database = try AppDatabase(
                path: container.rootURL.appending(path: "JobSearchAssistant.sqlite").path
            )
            searchRepository = SearchRepository(database: database)
            scheduleRepository = ScheduleRepository(database: database)
            persistenceError = nil
        } catch {
            searchRepository = nil
            scheduleRepository = nil
            persistenceError = error.localizedDescription
        }
    }

    func hasAPIKey() async throws -> Bool {
        try await credentialStore.read(account: Self.apiKeyAccount) != nil
    }

    func saveAPIKey(_ key: String) async throws {
        let normalized = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized.hasPrefix("sk-") && normalized.count > 8,
            let data = normalized.data(using: .utf8)
        else {
            throw PresentationSettingsError.invalidAPIKey
        }
        try await credentialStore.save(data, account: Self.apiKeyAccount)
    }

    func deleteAPIKey() async throws {
        try await credentialStore.delete(account: Self.apiKeyAccount)
    }

    func listModels() async throws -> [String] {
        try await provider.listModels().map(\.id)
    }

    func testConnection(model: String) async throws -> ConnectionProbeSummary {
        let result = try await connectionTester.test(model: model)
        return ConnectionProbeSummary(
            model: result.model,
            availableModelCount: result.availableModels,
            inputTokens: result.usage.inputTokens,
            outputTokens: result.usage.outputTokens
        )
    }

    func schedulingStatus() -> SchedulingRegistrationState {
        guard FileManager.default.fileExists(atPath: helperURL.path) else {
            return .unavailable("The signed scheduler helper is not embedded in this build.")
        }
        return mappedStatus(loginItem.status)
    }

    func setSchedulingEnabled(
        _ enabled: Bool,
        query: String,
        time: Date,
        weekdays: Set<Int>
    ) async throws -> SchedulingRegistrationState {
        guard FileManager.default.fileExists(atPath: helperURL.path) else {
            return .unavailable("The signed scheduler helper is not embedded in this build.")
        }
        guard let searchRepository, let scheduleRepository else {
            return .failed("The shared schedule database is unavailable: \(persistenceError ?? "unknown error")")
        }
        do {
            if enabled {
                let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !normalizedQuery.isEmpty else {
                    return .failed("Enter a search query before enabling the schedule.")
                }
                let selectedWeekdays = Set(weekdays.compactMap(Weekday.init(rawValue:)))
                guard !selectedWeekdays.isEmpty else {
                    return .failed("Select at least one weekday.")
                }
                let components = Calendar.current.dateComponents([.hour, .minute], from: time)
                let configuration = SearchConfiguration(
                    id: Self.scheduledConfigurationID,
                    name: "Scheduled search",
                    query: normalizedQuery
                )
                try await searchRepository.save(configuration: configuration)
                try await searchRepository.save(
                    source: JobSearchDomain.SearchSource(
                        id: Self.hostedSourceID,
                        configurationID: configuration.id,
                        name: "OpenAI web search",
                        kind: .hostedWebSearch
                    ))
                try await scheduleRepository.save(
                    try SearchSchedule(
                        id: Self.scheduleID,
                        configurationID: configuration.id,
                        weekdays: selectedWeekdays,
                        localTime: LocalTime(
                            hour: components.hour ?? 9,
                            minute: components.minute ?? 0
                        ),
                        timeZoneIdentifier: TimeZone.current.identifier
                    ))
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(
                    options: [.alert, .sound]
                )
                try loginItem.register()
            } else {
                let fallbackQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
                let configuration = SearchConfiguration(
                    id: Self.scheduledConfigurationID,
                    name: "Scheduled search",
                    query: fallbackQuery.isEmpty ? "Jobs" : fallbackQuery,
                    isEnabled: false
                )
                try await searchRepository.save(configuration: configuration)
                let components = Calendar.current.dateComponents([.hour, .minute], from: time)
                let selectedWeekdays = Set(weekdays.compactMap(Weekday.init(rawValue:)))
                try await scheduleRepository.save(
                    try SearchSchedule(
                        id: Self.scheduleID,
                        configurationID: configuration.id,
                        weekdays: selectedWeekdays.isEmpty ? [.monday] : selectedWeekdays,
                        localTime: LocalTime(
                            hour: components.hour ?? 9,
                            minute: components.minute ?? 0
                        ),
                        timeZoneIdentifier: TimeZone.current.identifier,
                        isEnabled: false
                    ))
                try await loginItem.unregister()
            }
            return mappedStatus(loginItem.status)
        } catch {
            return .failed("macOS could not update the scheduler login item: \(error.localizedDescription)")
        }
    }

    private func mappedStatus(_ status: SMAppService.Status) -> SchedulingRegistrationState {
        switch status {
        case .enabled:
            .enabled
        case .notRegistered:
            .notRegistered
        case .requiresApproval:
            .requiresApproval
        case .notFound:
            .unavailable("macOS could not find the embedded scheduler helper.")
        @unknown default:
            .failed("macOS returned an unknown scheduler registration state.")
        }
    }
}
