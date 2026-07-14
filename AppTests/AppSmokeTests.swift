import XCTest
@testable import JobSearchAssistant

@MainActor
final class AppSmokeTests: XCTestCase {
    func testBrandingIsCentralized() {
        XCTAssertEqual(Branding.productName, "Job Search Assistant")
    }

    func testTypedNavigationChangesDestination() {
        let model = AppViewModel.preview()

        model.select(.jobSearch)
        XCTAssertEqual(model.destination, .jobSearch)

        model.select(.settings)
        XCTAssertEqual(model.destination, .settings)
    }

    func testJobFiltersComposeWithoutMutatingStoredListings() {
        let model = AppViewModel.preview().jobSearch
        let storedCount = model.listings.count

        model.filters.query = "Acme"
        model.filters.minimumFit = 80
        model.filters.favoritesOnly = true

        XCTAssertEqual(model.filteredListings.map(\.company), ["Acme Studio"])
        XCTAssertEqual(model.listings.count, storedCount)
    }

    func testConfirmedProfileConflictIsNotAutomaticallySelected() {
        let model = AppViewModel.preview().profile
        let confirmedField = try! XCTUnwrap(model.fields.first)
        model.pendingPatches = [
            ProfilePatch(
                fieldID: confirmedField.id,
                fieldName: confirmedField.label,
                previousValue: confirmedField.value,
                proposedValue: "Conflicting value",
                evidence: "A lower-authority source",
                isSelected: true,
                conflictsWithConfirmedValue: true
            ),
        ]

        model.selectAllSafePatches()

        XCTAssertFalse(model.pendingPatches[0].isSelected)
    }

    func testApplyingSelectedPatchCreatesImmutableHistoryEntry() {
        let model = AppViewModel.preview().profile
        let field = model.fields[1]
        let oldVersion = model.history.first?.version
        model.pendingPatches = [
            ProfilePatch(
                fieldID: field.id,
                fieldName: field.label,
                previousValue: field.value,
                proposedValue: "Berlin, Germany",
                evidence: "Explicit user correction",
                isSelected: true
            ),
        ]

        model.applySelectedPatches()

        XCTAssertEqual(model.fields[1].value, "Berlin, Germany")
        XCTAssertEqual(model.fields[1].authority, .userCorrection)
        XCTAssertEqual(model.history.first?.version, (oldVersion ?? 0) + 1)
    }

    func testSettingsRejectsMalformedAPIKeyAndNeverKeepsDraftAfterSave() async {
        let model = AppViewModel.preview().settings
        model.apiKeyDraft = "not-a-key"
        await model.saveAPIKey()
        XCTAssertFalse(model.hasStoredAPIKey)
        guard case .failed = model.connectionState else {
            return XCTFail("Expected invalid key state")
        }

        model.apiKeyDraft = "sk-test-only-value"
        await model.saveAPIKey()
        XCTAssertTrue(model.hasStoredAPIKey)
        XCTAssertTrue(model.apiKeyDraft.isEmpty)
    }

    func testPreviewSchedulingRegistrationTracksToggle() async {
        let model = AppViewModel.preview().settings
        await model.load()
        XCTAssertEqual(model.schedulingState, .notRegistered)

        await model.setSchedulingEnabled(true)
        XCTAssertTrue(model.schedulingEnabled)
        XCTAssertEqual(model.schedulingState, .enabled)

        await model.setSchedulingEnabled(false)
        XCTAssertFalse(model.schedulingEnabled)
        XCTAssertEqual(model.schedulingState, .notRegistered)
    }

    func testPreviewModelRefreshAndStructuredProbeUseInjectedService() async {
        let model = AppViewModel.preview().settings
        model.apiKeyDraft = "sk-test-only-value"
        await model.saveAPIKey()

        await model.refreshModels()
        XCTAssertEqual(model.modelRefreshState, .refreshed(4))
        XCTAssertTrue(model.availableModels.contains("gpt-5-mini"))

        await model.testConnection()
        XCTAssertEqual(model.connectionState, .connected)
        XCTAssertEqual(model.connectionSummary?.model, Branding.defaultOpenAIModel)
        XCTAssertEqual(model.connectionSummary?.availableModelCount, 4)
    }

    func testDocumentControlsMutateMockLibrary() {
        let model = AppViewModel.preview().profile
        let count = model.documents.count

        model.addMockDocument(kind: .cv)
        XCTAssertEqual(model.documents.count, count + 1)
        XCTAssertEqual(model.selectedDocumentID, model.documents.last?.id)

        model.removeSelectedDocument()
        XCTAssertEqual(model.documents.count, count)
    }

    func testSearchServiceAddsResultAndPersistsRun() async {
        let model = AppViewModel.preview().jobSearch
        model.filters.query = "Platform Engineer"

        await model.runSearch()

        XCTAssertTrue(model.listings.contains { $0.title == "Platform Engineer" })
        XCTAssertEqual(model.runs.first?.state, "Partial")
        XCTAssertEqual(model.runs.first?.analyzedCount, 1)
    }

    func testApplicationDraftSupportsReorderingAndBuild() async {
        let app = AppViewModel.preview()
        let job = try! XCTUnwrap(app.jobSearch.listings.first)
        let model = app.applications
        await model.prepare(job: job, documents: app.profile.documents)
        let originalFirst = try! XCTUnwrap(model.draft?.documents.first?.id)

        model.moveDocument(from: 0, by: 1)
        XCTAssertNotEqual(model.draft?.documents.first?.id, originalFirst)

        await model.build()
        XCTAssertNotNil(model.completedLocation)
    }
}
