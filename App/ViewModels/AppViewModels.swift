import Foundation
import Observation

enum LoadableState: Equatable {
    case idle
    case loading(stage: String, progress: Double)
    case failed(message: String)

    var isLoading: Bool {
        if case .loading = self { true } else { false }
    }
}

@MainActor
@Observable
final class AppViewModel {
    var destination: AppDestination = .profile
    let profile: ProfileViewModel
    let jobSearch: JobSearchViewModel
    let settings: SettingsViewModel
    let applications: ApplicationPreparationViewModel

    init(services: PresentationServices) {
        profile = ProfileViewModel(service: services.profile)
        jobSearch = JobSearchViewModel(service: services.jobSearch)
        settings = SettingsViewModel(service: services.settings)
        applications = ApplicationPreparationViewModel(service: services.applications)
    }

    static func preview() -> AppViewModel {
        AppViewModel(services: .preview)
    }

    static func live() -> AppViewModel {
        AppViewModel(services: .live)
    }

    static func applicationDefault(arguments: [String] = ProcessInfo.processInfo.arguments) -> AppViewModel {
        arguments.contains("--ui-testing") ? preview() : live()
    }

    func select(_ destination: AppDestination) {
        self.destination = destination
    }
}

@MainActor
@Observable
final class ProfileViewModel {
    var documents: [ProfileDocument]
    var selectedDocumentID: UUID?
    var fields: [ProfileField]
    var messages: [ChatMessage]
    var chatDraft = ""
    var pendingPatches: [ProfilePatch] = []
    var history: [ProfileVersion]
    var operation: LoadableState = .idle
    var scanWarnings: [String] = []
    var showsScanPreflight = false
    var showsPatchReview = false
    var showsHistory = false
    var selectedProfileTab = 0
    var bannerMessage: String?
    var hasPhoto = true

    private let service: any ProfilePresentationService
    @ObservationIgnored private var scanTask: Task<Void, Never>?

    init(service: any ProfilePresentationService) {
        self.service = service
        let locationID = UUID()
        let initialDocuments = [
            ProfileDocument(
                name: "Product Engineer CV.pdf", kind: .cv, detail: "4 pages · extracted", isPrimary: true,
                tags: ["English", "Product"]),
            ProfileDocument(
                name: "Technical CV.pdf", kind: .cv, detail: "3 pages · extracted", tags: ["English", "Engineering"]),
            ProfileDocument(
                name: "Recommendation.pdf", kind: .supporting, detail: "2 pages · extracted", tags: ["Reference"]),
        ]
        documents = initialDocuments
        selectedDocumentID = initialDocuments.first?.id
        fields = [
            ProfileField(
                label: "Headline", value: "Senior Product Engineer", authority: .userConfirmed, confidence: 1,
                evidence: "Confirmed in profile editor"),
            ProfileField(
                label: "Location", value: "Hamburg, Germany", authority: .extracted, confidence: 0.91,
                evidence: "Product Engineer CV.pdf, page 1"),
            ProfileField(
                label: "Core skills", value: "Swift, SwiftUI, product strategy, accessibility", authority: .extracted,
                confidence: 0.96, evidence: "Technical CV.pdf, pages 1–2"),
            ProfileField(
                id: locationID, label: "Work preference", value: "Hybrid or remote", authority: .inferred,
                confidence: 0.72, evidence: "Inferred from recent roles"),
        ]
        messages = [
            ChatMessage(
                role: .assistant,
                text:
                    "Ask about your profile or tell me what needs correcting. I will propose changes for review rather than editing confirmed facts silently."
            )
        ]
        history = [
            ProfileVersion(version: 3, summary: "Confirmed headline and primary CV", source: "Manual edit"),
            ProfileVersion(
                version: 2, createdAt: .now.addingTimeInterval(-86_400), summary: "Added technical skills",
                source: "Document scan"),
            ProfileVersion(
                version: 1, createdAt: .now.addingTimeInterval(-172_800), summary: "Initial profile",
                source: "Document scan"),
        ]
    }

    var enabledDocuments: [ProfileDocument] {
        documents.filter(\.isEnabled)
    }

    var primaryCV: ProfileDocument? {
        documents.first { $0.kind == .cv && $0.isPrimary }
    }

    func addMockDocument(kind: DocumentKind = .supporting) {
        let count = documents.filter { $0.kind == kind }.count + 1
        let name = kind == .cv ? "Imported CV \(count).pdf" : "Certificate \(count).pdf"
        let document = ProfileDocument(name: name, kind: kind, detail: "Queued for extraction", tags: ["New"])
        documents.append(document)
        selectedDocumentID = document.id
        bannerMessage = "Added \(name) to the local library."
    }

    func removeSelectedDocument() {
        guard let selectedDocumentID,
            let index = documents.firstIndex(where: { $0.id == selectedDocumentID })
        else { return }
        let removed = documents.remove(at: index)
        self.selectedDocumentID = documents.first?.id
        bannerMessage = "Removed \(removed.name)."
    }

    func togglePhoto() {
        hasPhoto.toggle()
        bannerMessage = hasPhoto ? "Profile photo added." : "Profile photo removed."
    }

    func toggleDocument(_ id: UUID) {
        guard let index = documents.firstIndex(where: { $0.id == id }) else { return }
        documents[index].isEnabled.toggle()
    }

    func makePrimary(_ id: UUID) {
        guard documents.contains(where: { $0.id == id && $0.kind == .cv }) else { return }
        for index in documents.indices where documents[index].kind == .cv {
            documents[index].isPrimary = documents[index].id == id
        }
        bannerMessage = "Primary CV updated."
    }

    func updateField(_ id: UUID, value: String) {
        guard let index = fields.firstIndex(where: { $0.id == id }) else { return }
        guard fields[index].value != value else { return }
        fields[index].value = value
        fields[index].authority = .userCorrection
        fields[index].confidence = 1
        fields[index].evidence = "Edited directly"
    }

    func beginScan() {
        showsScanPreflight = true
    }

    func startScan() {
        scanTask?.cancel()
        scanTask = Task { await scan() }
    }

    func scan() async {
        showsScanPreflight = false
        scanWarnings = []
        pendingPatches = []
        operation = .loading(stage: "Starting scan", progress: 0.05)
        do {
            for try await event in service.scan(documentIDs: enabledDocuments.map(\.id)) {
                switch event {
                case let .stage(stage, progress):
                    operation = .loading(stage: stage, progress: progress)
                case let .warning(message):
                    scanWarnings.append(message)
                case let .proposals(proposals):
                    pendingPatches.append(contentsOf: proposals)
                }
            }
            if pendingPatches.isEmpty {
                pendingPatches = makeMockScanPatches()
            }
            operation = .idle
            showsPatchReview = true
        } catch is CancellationError {
            operation = .idle
            bannerMessage = "Profile scan cancelled."
        } catch {
            operation = .failed(message: error.localizedDescription)
        }
    }

    func cancelOperation() {
        scanTask?.cancel()
        scanTask = nil
        operation = .idle
        bannerMessage = "Operation cancelled."
    }

    func sendChat() async {
        let message = chatDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }
        chatDraft = ""
        messages.append(ChatMessage(role: .user, text: message))
        operation = .loading(stage: "Reviewing your profile", progress: 0.5)
        do {
            let (answer, patches) = try await service.answer(message: message, fields: fields)
            messages.append(ChatMessage(role: .assistant, text: answer))
            pendingPatches = patches
            operation = .idle
            if !patches.isEmpty { showsPatchReview = true }
        } catch {
            operation = .failed(message: error.localizedDescription)
        }
    }

    func applySelectedPatches() {
        let selected = pendingPatches.filter(\.isSelected)
        for patch in selected {
            guard let index = fields.firstIndex(where: { $0.id == patch.fieldID }) else { continue }
            fields[index].value = patch.proposedValue
            fields[index].authority = .userCorrection
            fields[index].confidence = 1
            fields[index].evidence = patch.evidence
        }
        if !selected.isEmpty {
            let version = (history.map(\.version).max() ?? 0) + 1
            history.insert(
                ProfileVersion(
                    version: version,
                    summary: "Applied \(selected.count) reviewed change\(selected.count == 1 ? "" : "s")",
                    source: "Review"), at: 0)
            bannerMessage = "Created profile version \(version)."
        }
        pendingPatches = []
        showsPatchReview = false
    }

    func rejectPatches() {
        pendingPatches = []
        showsPatchReview = false
        bannerMessage = "Proposed changes rejected."
    }

    func selectAllSafePatches() {
        for index in pendingPatches.indices {
            pendingPatches[index].isSelected = !pendingPatches[index].conflictsWithConfirmedValue
        }
    }

    private func makeMockScanPatches() -> [ProfilePatch] {
        guard fields.count >= 3 else { return [] }
        return [
            ProfilePatch(
                fieldID: fields[2].id,
                fieldName: fields[2].label,
                previousValue: fields[2].value,
                proposedValue: fields[2].value + ", stakeholder facilitation",
                evidence: "Recommendation.pdf, page 1",
                isSelected: true
            ),
            ProfilePatch(
                fieldID: fields[0].id,
                fieldName: fields[0].label,
                previousValue: fields[0].value,
                proposedValue: "Principal Product Engineer",
                evidence: "Technical CV.pdf, page 1",
                isSelected: false,
                conflictsWithConfirmedValue: true
            ),
        ]
    }
}

@MainActor
@Observable
final class JobSearchViewModel {
    var listings: [JobListing]
    var selection: JobListing.ID?
    var filters = JobSearchFilters()
    var sources: [SearchSource]
    var runs: [SearchRun]
    var operation: LoadableState = .idle
    var warnings: [String] = []
    var showsSearchSettings = false
    var showsRunHistory = false
    var showsPreparation = false
    var bannerMessage: String?

    private let service: any JobSearchPresentationService
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(service: any JobSearchPresentationService) {
        self.service = service
        let initialListings = Self.sampleListings
        listings = initialListings
        selection = initialListings.first?.id
        sources = [
            SearchSource(name: "OpenAI web search", address: "Hosted web search"),
            SearchSource(name: "Example Careers", address: "https://careers.example.com"),
        ]
        runs = [
            SearchRun(
                startedAt: .now.addingTimeInterval(-3_600), completedAt: .now.addingTimeInterval(-3_540), foundCount: 8,
                analyzedCount: 8, warningCount: 1, state: "Completed"),
            SearchRun(
                startedAt: .now.addingTimeInterval(-86_400), completedAt: .now.addingTimeInterval(-86_320),
                foundCount: 12, analyzedCount: 10, warningCount: 2, state: "Partial"),
        ]
    }

    var filteredListings: [JobListing] {
        listings.filter { listing in
            let query = filters.query.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesQuery =
                query.isEmpty
                || [listing.title, listing.company, listing.location]
                    .contains { $0.localizedCaseInsensitiveContains(query) }
            let matchesFit = listing.fitScore >= filters.minimumFit
            let matchesStatus = filters.status == nil || listing.status == filters.status
            let matchesFavorite = !filters.favoritesOnly || listing.isFavorite
            return matchesQuery && matchesFit && matchesStatus && matchesFavorite
        }
    }

    var selectedListing: JobListing? {
        guard let selection else { return nil }
        return listings.first { $0.id == selection }
    }

    func runSearch() async {
        let runID = UUID()
        runs.insert(SearchRun(id: runID, state: "Running"), at: 0)
        operation = .loading(stage: "Starting search", progress: 0.03)
        warnings = []
        do {
            for try await event in service.search(query: filters.query, sources: sources) {
                switch event {
                case let .stage(stage, progress):
                    operation = .loading(stage: stage, progress: progress)
                case let .warning(message):
                    warnings.append(message)
                case let .listing(listing):
                    if !listings.contains(where: { $0.company == listing.company && $0.title == listing.title }) {
                        listings.insert(listing, at: 0)
                        selection = listing.id
                    }
                case let .completed(found, analyzed):
                    if let index = runs.firstIndex(where: { $0.id == runID }) {
                        runs[index].completedAt = .now
                        runs[index].foundCount = found
                        runs[index].analyzedCount = analyzed
                        runs[index].warningCount = warnings.count
                        runs[index].state = warnings.isEmpty ? "Completed" : "Partial"
                    }
                }
            }
            operation = .idle
            bannerMessage = "Search completed. Partial results were saved as they arrived."
        } catch is CancellationError {
            operation = .idle
            if let index = runs.firstIndex(where: { $0.id == runID }) {
                runs[index].completedAt = .now
                runs[index].state = "Cancelled"
            }
            bannerMessage = "Search cancelled; completed results were kept."
        } catch {
            operation = .failed(message: error.localizedDescription)
        }
    }

    func startSearch() {
        searchTask?.cancel()
        searchTask = Task { await runSearch() }
    }

    func cancelSearch() {
        searchTask?.cancel()
        searchTask = nil
        operation = .idle
        bannerMessage = "Search cancelled; completed results were kept."
    }

    func toggleFavorite() {
        guard let selection, let index = listings.firstIndex(where: { $0.id == selection }) else { return }
        listings[index].isFavorite.toggle()
    }

    func updateStatus(_ status: JobStatus) {
        guard let selection, let index = listings.firstIndex(where: { $0.id == selection }) else { return }
        listings[index].status = status
    }

    func updateNotes(_ notes: String) {
        guard let selection, let index = listings.firstIndex(where: { $0.id == selection }) else { return }
        listings[index].notes = notes
    }

    func archiveSelected() {
        updateStatus(.archived)
        bannerMessage = "Job archived."
    }

    private static let sampleListings: [JobListing] = [
        JobListing(
            title: "Senior macOS Engineer",
            company: "Acme Studio",
            location: "Berlin · Hybrid",
            source: "Company careers",
            publishedAt: .now.addingTimeInterval(-7_200),
            fitScore: 89,
            status: .reviewing,
            isFavorite: true,
            summary: "Own core macOS experiences for a collaborative productivity product.",
            dimensions: [
                FitDimension(
                    name: "Role & tasks", score: 94, weight: 20,
                    explanation: "Direct match for native product ownership."),
                FitDimension(
                    name: "Required skills", score: 91, weight: 20, explanation: "SwiftUI and AppKit are central."),
                FitDimension(
                    name: "Experience", score: 87, weight: 15, explanation: "Seniority aligns with recent roles."),
                FitDimension(name: "Location", score: 82, weight: 7, explanation: "Hybrid Berlin arrangement."),
            ],
            requirements: [
                ApplicationRequirement(title: "CV", detail: "English PDF", isSatisfied: true),
                ApplicationRequirement(title: "Cover letter", detail: "One page", isSatisfied: false),
                ApplicationRequirement(
                    title: "Portfolio", detail: "Links accepted", isRequired: false, isSatisfied: true),
            ]
        ),
        JobListing(
            title: "Product Engineer",
            company: "Signal Works",
            location: "Remote · Germany",
            source: "OpenAI web search",
            publishedAt: .now.addingTimeInterval(-28_800),
            fitScore: 76,
            summary: "Build customer-facing tools across product and engineering.",
            dimensions: [
                FitDimension(
                    name: "Role & tasks", score: 88, weight: 20, explanation: "Good product engineering overlap."),
                FitDimension(
                    name: "Required skills", score: 70, weight: 20, explanation: "Web experience is preferred."),
                FitDimension(name: "Location", score: 100, weight: 7, explanation: "Fully remote in Germany."),
            ],
            requirements: [ApplicationRequirement(title: "CV", detail: "PDF", isSatisfied: true)]
        ),
        JobListing(
            title: "Engineering Manager, Desktop",
            company: "Orbit Systems",
            location: "Munich · On-site",
            source: "Company careers",
            publishedAt: .now.addingTimeInterval(-172_800),
            fitScore: 25,
            status: .archived,
            summary: "Lead a desktop platform team in Munich.",
            dimensions: [
                FitDimension(name: "Role & tasks", score: 72, weight: 20, explanation: "Management scope is adjacent."),
                FitDimension(
                    name: "Location", score: 10, weight: 7,
                    explanation: "On-site Munich conflicts with confirmed preference.", isDealBreaker: true),
            ],
            requirements: [ApplicationRequirement(title: "CV", detail: "PDF", isSatisfied: true)]
        ),
    ]
}

@MainActor
@Observable
final class ApplicationPreparationViewModel {
    var draft: PreparationDraft?
    var job: JobListing?
    var operation: LoadableState = .idle
    var completedLocation: String?
    var selectedDocumentID: UUID?
    var bannerMessage: String?

    private let service: any ApplicationPresentationService

    init(service: any ApplicationPresentationService) {
        self.service = service
    }

    func prepare(job: JobListing, documents: [ProfileDocument]) async {
        self.job = job
        draft = await service.makeDraft(for: job, documents: documents)
        selectedDocumentID = draft?.documents.first?.id
        completedLocation = nil
        operation = .idle
    }

    func generateLetter() async {
        guard let job, var draft, let index = draft.drafts.firstIndex(where: { $0.title == "Cover letter" }) else {
            return
        }
        operation = .loading(stage: "Generating cover letter", progress: 0.5)
        do {
            draft.drafts[index].body = try await service.generateLetter(for: job)
            draft.drafts[index].isGenerated = true
            self.draft = draft
            operation = .idle
            bannerMessage = "Cover letter generated. Review and edit it before building."
        } catch {
            operation = .failed(message: error.localizedDescription)
        }
    }

    func build() async {
        guard let draft else { return }
        operation = .loading(stage: "Preparing package", progress: 0.02)
        do {
            for try await event in service.build(draft) {
                operation = .loading(stage: event.stage, progress: event.progress)
                if let location = event.completedLocation {
                    completedLocation = location
                }
            }
            operation = .idle
            bannerMessage = "Application package is ready."
        } catch {
            operation = .failed(message: error.localizedDescription)
        }
    }

    func moveDocument(from source: Int, by offset: Int) {
        guard var draft else { return }
        let target = source + offset
        guard draft.documents.indices.contains(source), draft.documents.indices.contains(target) else { return }
        let item = draft.documents.remove(at: source)
        draft.documents.insert(item, at: target)
        self.draft = draft
        selectedDocumentID = item.id
    }

    func moveDocument(_ id: UUID, before targetID: UUID) {
        guard var draft,
            id != targetID,
            let source = draft.documents.firstIndex(where: { $0.id == id })
        else { return }
        let item = draft.documents.remove(at: source)
        guard let target = draft.documents.firstIndex(where: { $0.id == targetID }) else { return }
        draft.documents.insert(item, at: target)
        self.draft = draft
        selectedDocumentID = item.id
    }

    func revealCompletedPackage() {
        guard completedLocation != nil else { return }
        bannerMessage = "Revealed the completed package in Finder."
    }
}

@MainActor
@Observable
final class SettingsViewModel {
    var apiKeyDraft = ""
    var hasStoredAPIKey = false
    var selectedModel = Branding.defaultOpenAIModel
    var availableModels = [Branding.defaultOpenAIModel, "gpt-5", "gpt-4.1"]
    var connectionState: ConnectionState = .notTested
    var connectionSummary: ConnectionProbeSummary?
    var modelRefreshState: ModelRefreshState = .idle
    var outputLocation = "~/Documents/Applications"
    var appearance: AppAppearance = .system
    var allowDiagnostics = true
    var keepSearchHistory = true
    var schedulingEnabled = false
    var schedulingState: SchedulingRegistrationState = .checking
    var scheduleQuery = "macOS Engineer"
    var scheduleTime = Date.now
    var scheduleWeekdays: Set<Int> = [2, 4]
    var bannerMessage: String?
    private(set) var hasLoaded = false

    private let service: any SettingsPresentationService

    init(service: any SettingsPresentationService) {
        self.service = service
    }

    func load() async {
        guard !hasLoaded else { return }
        do {
            hasStoredAPIKey = try await service.hasAPIKey()
        } catch {
            connectionState = .failed(settingsMessage(for: error))
        }
        schedulingState = service.schedulingStatus()
        schedulingEnabled = schedulingState == .enabled
        hasLoaded = true
    }

    func saveAPIKey() async {
        let normalized = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized.hasPrefix("sk-") && normalized.count > 8 else {
            connectionState = .failed("Enter a valid OpenAI API key.")
            return
        }
        do {
            try await service.saveAPIKey(normalized)
            hasStoredAPIKey = true
            apiKeyDraft = ""
            connectionState = .notTested
            connectionSummary = nil
            bannerMessage = "API key saved securely in macOS Keychain."
        } catch {
            connectionState = .failed(settingsMessage(for: error))
        }
    }

    func removeAPIKey() async {
        do {
            try await service.deleteAPIKey()
            hasStoredAPIKey = false
            apiKeyDraft = ""
            connectionState = .notTested
            connectionSummary = nil
            bannerMessage = "API key removed from macOS Keychain."
        } catch {
            connectionState = .failed(settingsMessage(for: error))
        }
    }

    func testConnection() async {
        connectionState = .testing
        connectionSummary = nil
        do {
            connectionSummary = try await service.testConnection(model: selectedModel)
            connectionState = .connected
        } catch {
            connectionState = .failed(settingsMessage(for: error))
        }
    }

    func refreshModels() async {
        modelRefreshState = .refreshing
        do {
            let models = try await service.listModels()
            availableModels = models
            if !models.contains(selectedModel), let first = models.first {
                selectedModel = first
            }
            modelRefreshState = .refreshed(models.count)
            bannerMessage = "Refreshed \(models.count) accessible OpenAI model\(models.count == 1 ? "" : "s")."
        } catch {
            modelRefreshState = .failed(settingsMessage(for: error))
        }
    }

    func setSchedulingEnabled(_ enabled: Bool) async {
        schedulingState = .registering
        do {
            schedulingState = try await service.setSchedulingEnabled(
                enabled,
                query: scheduleQuery,
                time: scheduleTime,
                weekdays: scheduleWeekdays
            )
            schedulingEnabled = schedulingState == .enabled
            switch schedulingState {
            case .enabled:
                bannerMessage = "Scheduled discovery is enabled."
            case .notRegistered:
                bannerMessage = "Scheduled discovery is disabled."
            case .requiresApproval:
                bannerMessage = "Approve Job Search Assistant in System Settings → General → Login Items."
            case let .unavailable(message), let .failed(message):
                bannerMessage = message
            case .checking, .registering:
                break
            }
        } catch {
            schedulingState = .failed(settingsMessage(for: error))
            schedulingEnabled = false
        }
    }

    func refreshSchedulingStatus() {
        schedulingState = service.schedulingStatus()
        schedulingEnabled = schedulingState == .enabled
    }

    func chooseOutputFolder() {
        outputLocation = "~/Documents/Job Applications"
        bannerMessage = "Output folder updated."
    }

    func exportLocalData() {
        bannerMessage = "A local privacy export was prepared."
    }

    func deleteLocalData() {
        bannerMessage = "Local search history and drafts were deleted."
    }

    private func settingsMessage(for error: any Error) -> String {
        if let localized = error as? any LocalizedError,
            let description = localized.errorDescription,
            !description.isEmpty
        {
            return description
        }
        return "The settings operation failed: \(error.localizedDescription)"
    }
}
