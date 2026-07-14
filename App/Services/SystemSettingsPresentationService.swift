import Foundation
import JobSearchAI
import JobSearchPlatform
import ServiceManagement

@MainActor
final class SystemSettingsPresentationService: SettingsPresentationService {
    private static let apiKeyAccount = "openai-api-key"

    private let credentialStore: any SecureCredentialStore
    private let provider: any LLMProvider
    private let connectionTester: OpenAIConnectionTester
    private let loginItem: SMAppService
    private let helperURL: URL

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
                  !key.isEmpty else {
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
    }

    func hasAPIKey() async throws -> Bool {
        try await credentialStore.read(account: Self.apiKeyAccount) != nil
    }

    func saveAPIKey(_ key: String) async throws {
        let normalized = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized.hasPrefix("sk-") && normalized.count > 8,
              let data = normalized.data(using: .utf8) else {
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

    func setSchedulingEnabled(_ enabled: Bool) throws -> SchedulingRegistrationState {
        guard FileManager.default.fileExists(atPath: helperURL.path) else {
            return .unavailable("The signed scheduler helper is not embedded in this build.")
        }
        do {
            if enabled {
                try loginItem.register()
            } else {
                try loginItem.unregister()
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
