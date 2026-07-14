import Foundation
import GRDB
import JobSearchDomain

public actor DocumentRepository: DocumentPersisting {
    private let database: AppDatabase

    public init(database: AppDatabase) { self.database = database }

    public func save(_ document: Document) throws {
        try database.pool.write { db in
            if document.isPrimary && document.kind == .curriculumVitae {
                try db.execute(
                    sql: "UPDATE documents SET is_primary = 0, updated_at = ? WHERE kind = ? AND id <> ?",
                    arguments: [
                        document.updatedAt.databaseTimestamp, DocumentKind.curriculumVitae.rawValue,
                        document.id.description,
                    ]
                )
            }
            try db.execute(
                sql: """
                    INSERT INTO documents (
                        id, display_name, stored_filename, content_type, kind, sha256, byte_count,
                        is_enabled, is_primary, extraction_status, extraction_error, created_at, updated_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET
                        display_name = excluded.display_name,
                        stored_filename = excluded.stored_filename,
                        content_type = excluded.content_type,
                        kind = excluded.kind,
                        sha256 = excluded.sha256,
                        byte_count = excluded.byte_count,
                        is_enabled = excluded.is_enabled,
                        is_primary = excluded.is_primary,
                        extraction_status = excluded.extraction_status,
                        extraction_error = excluded.extraction_error,
                        updated_at = excluded.updated_at
                    """,
                arguments: [
                    document.id.description, document.displayName, document.storedFilename,
                    document.contentType.rawValue, document.kind.rawValue, document.sha256,
                    document.byteCount, document.isEnabled, document.isPrimary,
                    document.extractionStatus.rawValue, document.extractionError,
                    document.createdAt.databaseTimestamp, document.updatedAt.databaseTimestamp,
                ])
        }
    }

    public func document(id: DocumentID) throws -> Document? {
        try database.pool.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM documents WHERE id = ?", arguments: [id.description])
                .map(Self.decodeDocument)
        }
    }

    public func allDocuments() throws -> [Document] {
        try database.pool.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM documents ORDER BY is_primary DESC, updated_at DESC")
                .map(Self.decodeDocument)
        }
    }

    public func replacePages(_ pages: [DocumentPage], for documentID: DocumentID) throws {
        try database.pool.write { db in
            try db.execute(sql: "DELETE FROM document_pages WHERE document_id = ?", arguments: [documentID.description])
            for page in pages.sorted(by: { $0.pageNumber < $1.pageNumber }) {
                guard page.documentID == documentID else {
                    throw DomainError.invalidValue(field: "documentID", reason: "page belongs to another document")
                }
                try db.execute(
                    sql: """
                        INSERT INTO document_pages
                            (id, document_id, page_number, text, used_ocr, confidence)
                        VALUES (?, ?, ?, ?, ?, ?)
                        """,
                    arguments: [
                        page.id.description, page.documentID.description, page.pageNumber,
                        page.text, page.usedOCR, page.confidence,
                    ])
            }
        }
    }

    public func pages(for documentID: DocumentID) throws -> [DocumentPage] {
        try database.pool.read { db in
            try Row.fetchAll(
                db, sql: "SELECT * FROM document_pages WHERE document_id = ? ORDER BY page_number",
                arguments: [documentID.description]
            ).compactMap { row in
                guard let id = DocumentPageID(row["id"]), let owner = DocumentID(row["document_id"]) else { return nil }
                return DocumentPage(
                    id: id, documentID: owner, pageNumber: row["page_number"], text: row["text"],
                    usedOCR: row["used_ocr"], confidence: row["confidence"]
                )
            }
        }
    }

    private static func decodeDocument(_ row: Row) -> Document {
        Document(
            id: DocumentID(row["id"])!, displayName: row["display_name"],
            storedFilename: row["stored_filename"],
            contentType: DocumentContentType(rawValue: row["content_type"])!,
            kind: DocumentKind(rawValue: row["kind"])!, sha256: row["sha256"],
            byteCount: row["byte_count"], isEnabled: row["is_enabled"], isPrimary: row["is_primary"],
            extractionStatus: ExtractionStatus(rawValue: row["extraction_status"])!,
            extractionError: row["extraction_error"],
            createdAt: Date(timeIntervalSince1970: row["created_at"]),
            updatedAt: Date(timeIntervalSince1970: row["updated_at"])
        )
    }
}

public actor ProfileRepository: ProfilePersisting {
    private let database: AppDatabase

    public init(database: AppDatabase) { self.database = database }

    public func saveVersion(_ version: ProfileVersion) throws {
        try database.pool.write { db in try Self.insert(version, in: db) }
    }

    public func currentVersion() throws -> ProfileVersion? {
        try database.pool.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM profile_versions ORDER BY created_at DESC, rowid DESC LIMIT 1")
                .map(Self.decodeVersion)
        }
    }

    public func version(id: ProfileVersionID) throws -> ProfileVersion? {
        try database.pool.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM profile_versions WHERE id = ?", arguments: [id.description])
                .map(Self.decodeVersion)
        }
    }

    public func history() throws -> [ProfileVersion] {
        try database.pool.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM profile_versions ORDER BY created_at DESC, rowid DESC")
                .map(Self.decodeVersion)
        }
    }

    public func saveEvidence(_ evidence: ProfileEvidence) throws {
        try database.pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO profile_evidence (id, document_id, page_number, excerpt, created_at)
                    VALUES (?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET document_id = excluded.document_id,
                        page_number = excluded.page_number, excerpt = excluded.excerpt
                    """,
                arguments: [
                    evidence.id.description, evidence.documentID?.description, evidence.pageNumber,
                    evidence.excerpt, evidence.createdAt.databaseTimestamp,
                ])
        }
    }

    public func saveProposal(_ proposal: ProfilePatchProposal) throws {
        let proposalData = try PersistenceCoding.encode(proposal)
        try database.pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO patch_proposals
                        (id, base_version_id, status, proposal_json, created_at, resolved_at)
                    VALUES (?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET status = excluded.status,
                        proposal_json = excluded.proposal_json, resolved_at = excluded.resolved_at
                    """,
                arguments: [
                    proposal.id.description, proposal.baseVersionID.description, proposal.status.rawValue,
                    proposalData, proposal.createdAt.databaseTimestamp,
                    proposal.resolvedAt?.databaseTimestamp,
                ])
            try db.execute(
                sql: "DELETE FROM patch_operations WHERE proposal_id = ?", arguments: [proposal.id.description])
            for (index, operation) in proposal.operations.enumerated() {
                try db.execute(
                    sql: """
                        INSERT INTO patch_operations
                            (id, proposal_id, sort_order, field_key, operation_json)
                        VALUES (?, ?, ?, ?, ?)
                        """,
                    arguments: [
                        operation.id.description, proposal.id.description, index,
                        operation.fieldKey, try PersistenceCoding.encode(operation),
                    ])
            }
        }
    }

    public func proposal(id: PatchProposalID) throws -> ProfilePatchProposal? {
        try database.pool.read { db in
            guard
                let data: Data = try Data.fetchOne(
                    db, sql: "SELECT proposal_json FROM patch_proposals WHERE id = ?", arguments: [id.description]
                )
            else { return nil }
            return try PersistenceCoding.decode(ProfilePatchProposal.self, from: data)
        }
    }

    public func apply(
        proposalID: PatchProposalID,
        selectedOperationIDs: Set<PatchOperationID>,
        confirmedConflictOperationIDs: Set<PatchOperationID> = [],
        changeSummary: String? = nil
    ) throws -> ProfileVersion {
        try database.pool.write { db in
            guard
                let proposalData: Data = try Data.fetchOne(
                    db, sql: "SELECT proposal_json FROM patch_proposals WHERE id = ?",
                    arguments: [proposalID.description]
                )
            else {
                throw DomainError.notFound(entity: "Patch proposal", id: proposalID.description)
            }
            let proposal = try PersistenceCoding.decode(ProfilePatchProposal.self, from: proposalData)
            guard proposal.status == .pending else {
                throw DomainError.invalidState("Only pending proposals can be applied.")
            }
            guard
                let currentRow = try Row.fetchOne(
                    db, sql: "SELECT * FROM profile_versions ORDER BY created_at DESC, rowid DESC LIMIT 1"
                )
            else {
                throw DomainError.notFound(entity: "Profile", id: proposal.baseVersionID.description)
            }
            let current = try Self.decodeVersion(currentRow)
            let version = try ProfilePatchEngine.apply(
                proposal: proposal, to: current,
                selectedOperationIDs: selectedOperationIDs,
                confirmedConflictOperationIDs: confirmedConflictOperationIDs,
                changeSummary: changeSummary
            )
            try Self.insert(version, in: db)
            var resolved = proposal
            resolved.status = .applied
            resolved.resolvedAt = version.createdAt
            try db.execute(
                sql: "UPDATE patch_proposals SET status = ?, proposal_json = ?, resolved_at = ? WHERE id = ?",
                arguments: [
                    PatchProposalStatus.applied.rawValue, try PersistenceCoding.encode(resolved),
                    version.createdAt.databaseTimestamp, proposal.id.description,
                ]
            )
            return version
        }
    }

    public func reject(proposalID: PatchProposalID, at date: Date = .now) throws {
        try database.pool.write { db in
            guard
                let data: Data = try Data.fetchOne(
                    db, sql: "SELECT proposal_json FROM patch_proposals WHERE id = ?",
                    arguments: [proposalID.description]
                )
            else { throw DomainError.notFound(entity: "Patch proposal", id: proposalID.description) }
            var proposal = try PersistenceCoding.decode(ProfilePatchProposal.self, from: data)
            guard proposal.status == .pending else { return }
            proposal.status = .rejected
            proposal.resolvedAt = date
            try db.execute(
                sql: "UPDATE patch_proposals SET status = ?, proposal_json = ?, resolved_at = ? WHERE id = ?",
                arguments: [
                    proposal.status.rawValue, try PersistenceCoding.encode(proposal), date.databaseTimestamp,
                    proposalID.description,
                ]
            )
        }
    }

    private static func insert(_ version: ProfileVersion, in db: Database) throws {
        let snapshot = try PersistenceCoding.encode(version.snapshot)
        try db.execute(
            sql: """
                INSERT INTO profile_versions
                    (id, parent_id, schema_version, snapshot_json, change_summary, created_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                version.id.description, version.parentID?.description, version.snapshot.schemaVersion,
                snapshot, version.changeSummary, version.createdAt.databaseTimestamp,
            ])
        for (key, value) in version.snapshot.fields {
            try db.execute(
                sql: """
                    INSERT INTO profile_field_values
                        (profile_version_id, field_key, value_json, authority, confidence, is_confirmed, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [
                    version.id.description, key, try PersistenceCoding.encode(value.value),
                    value.authority.rawValue, value.confidence, value.isConfirmed,
                    value.updatedAt.databaseTimestamp,
                ])
            for evidenceID in value.evidenceIDs {
                try db.execute(
                    sql: """
                        INSERT OR IGNORE INTO profile_field_evidence
                            (profile_version_id, field_key, evidence_id) VALUES (?, ?, ?)
                        """, arguments: [version.id.description, key, evidenceID.description])
            }
        }
    }

    private static func decodeVersion(_ row: Row) throws -> ProfileVersion {
        let data: Data = row["snapshot_json"]
        return ProfileVersion(
            id: ProfileVersionID(row["id"])!, parentID: (row["parent_id"] as String?).flatMap(ProfileVersionID.init),
            snapshot: try PersistenceCoding.decode(ProfileSnapshot.self, from: data),
            changeSummary: row["change_summary"],
            createdAt: Date(timeIntervalSince1970: row["created_at"])
        )
    }
}

public actor JobRepository: JobPersisting {
    private let database: AppDatabase

    public init(database: AppDatabase) { self.database = database }

    public func upsert(_ listing: JobListing) throws -> JobListing {
        try database.pool.write { db in
            let existingID = try Self.findExistingID(for: listing, in: db)
            if let existingID {
                try db.execute(
                    sql: """
                        UPDATE jobs SET source_id = COALESCE(?, source_id),
                            external_id = COALESCE(?, external_id), title = ?, company = ?, location = ?,
                            normalized_fingerprint = ?, summary = ?, content_hash = ?, posted_at = ?, updated_at = ?
                        WHERE id = ?
                        """,
                    arguments: [
                        listing.sourceID?.description, listing.externalID, listing.title, listing.company,
                        listing.location, listing.normalizedFingerprint, listing.summary, listing.contentHash,
                        listing.postedAt?.databaseTimestamp, listing.updatedAt.databaseTimestamp, existingID,
                    ])
                try db.execute(
                    sql: "INSERT OR IGNORE INTO job_url_aliases (url, job_id) VALUES (?, ?)",
                    arguments: [listing.canonicalURL.absoluteString, existingID]
                )
                return try Self.fetch(id: existingID, in: db)!
            }
            try db.execute(
                sql: """
                    INSERT INTO jobs (
                        id, canonical_url, source_id, external_id, title, company, location,
                        normalized_fingerprint, summary, content_hash, posted_at, discovered_at,
                        updated_at, status, is_favorite, notes
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [
                    listing.id.description, listing.canonicalURL.absoluteString,
                    listing.sourceID?.description, listing.externalID, listing.title, listing.company,
                    listing.location, listing.normalizedFingerprint, listing.summary, listing.contentHash,
                    listing.postedAt?.databaseTimestamp, listing.discoveredAt.databaseTimestamp,
                    listing.updatedAt.databaseTimestamp, listing.status.rawValue,
                    listing.isFavorite, listing.notes,
                ])
            return listing
        }
    }

    public func job(id: JobID) throws -> JobListing? {
        try database.pool.read { db in try Self.fetch(id: id.description, in: db) }
    }

    public func allJobs() throws -> [JobListing] {
        try database.pool.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM jobs ORDER BY updated_at DESC").map(Self.decode)
        }
    }

    public func updateUserState(
        id: JobID, status: JobStatus, isFavorite: Bool, notes: String, updatedAt: Date = .now
    ) throws {
        try database.pool.write { db in
            try db.execute(
                sql: "UPDATE jobs SET status = ?, is_favorite = ?, notes = ?, updated_at = ? WHERE id = ?",
                arguments: [status.rawValue, isFavorite, notes, updatedAt.databaseTimestamp, id.description]
            )
        }
    }

    private static func findExistingID(for job: JobListing, in db: Database) throws -> String? {
        if let id: String = try String.fetchOne(
            db, sql: "SELECT id FROM jobs WHERE canonical_url = ?", arguments: [job.canonicalURL.absoluteString]
        ) {
            return id
        }
        if let source = job.sourceID, let external = job.externalID,
            let id: String = try String.fetchOne(
                db, sql: "SELECT id FROM jobs WHERE source_id = ? AND external_id = ?",
                arguments: [source.description, external]
            )
        {
            return id
        }
        if let id: String = try String.fetchOne(
            db, sql: "SELECT id FROM jobs WHERE normalized_fingerprint = ?", arguments: [job.normalizedFingerprint]
        ) {
            return id
        }
        if let hash = job.contentHash,
            let id: String = try String.fetchOne(
                db, sql: "SELECT id FROM jobs WHERE content_hash = ?", arguments: [hash]
            )
        {
            return id
        }
        return nil
    }

    private static func fetch(id: String, in db: Database) throws -> JobListing? {
        try Row.fetchOne(db, sql: "SELECT * FROM jobs WHERE id = ?", arguments: [id]).map(Self.decode)
    }

    private static func decode(_ row: Row) -> JobListing {
        JobListing(
            id: JobID(row["id"])!, canonicalURL: URL(string: row["canonical_url"])!,
            sourceID: (row["source_id"] as String?).flatMap(SearchSourceID.init),
            externalID: row["external_id"], title: row["title"], company: row["company"],
            location: row["location"], summary: row["summary"], contentHash: row["content_hash"],
            postedAt: (row["posted_at"] as Double?).map(Date.init(timeIntervalSince1970:)),
            discoveredAt: Date(timeIntervalSince1970: row["discovered_at"]),
            updatedAt: Date(timeIntervalSince1970: row["updated_at"]),
            status: JobStatus(rawValue: row["status"])!, isFavorite: row["is_favorite"], notes: row["notes"]
        )
    }
}

public actor SearchRepository {
    private let database: AppDatabase

    public init(database: AppDatabase) { self.database = database }

    public func save(configuration: SearchConfiguration) throws {
        try database.pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO search_configurations
                        (id, name, query, locations_json, remote_only, is_enabled, created_at, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET name = excluded.name, query = excluded.query,
                        locations_json = excluded.locations_json, remote_only = excluded.remote_only,
                        is_enabled = excluded.is_enabled, updated_at = excluded.updated_at
                    """,
                arguments: [
                    configuration.id.description, configuration.name, configuration.query,
                    try PersistenceCoding.encode(configuration.locations), configuration.remoteOnly,
                    configuration.isEnabled, configuration.createdAt.databaseTimestamp,
                    configuration.updatedAt.databaseTimestamp,
                ])
        }
    }

    public func configurations() throws -> [SearchConfiguration] {
        try database.pool.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM search_configurations ORDER BY name COLLATE NOCASE").map { row in
                let locations: [String] = try PersistenceCoding.decode([String].self, from: row["locations_json"])
                return SearchConfiguration(
                    id: SearchConfigurationID(row["id"])!, name: row["name"], query: row["query"],
                    locations: locations, remoteOnly: row["remote_only"], isEnabled: row["is_enabled"],
                    createdAt: Date(timeIntervalSince1970: row["created_at"]),
                    updatedAt: Date(timeIntervalSince1970: row["updated_at"])
                )
            }
        }
    }

    public func configuration(id: SearchConfigurationID) throws -> SearchConfiguration? {
        try database.pool.read { db in
            guard
                let row = try Row.fetchOne(
                    db,
                    sql: "SELECT * FROM search_configurations WHERE id = ?",
                    arguments: [id.description]
                )
            else { return nil }
            let locations: [String] = try PersistenceCoding.decode(
                [String].self,
                from: row["locations_json"]
            )
            return SearchConfiguration(
                id: SearchConfigurationID(row["id"])!,
                name: row["name"],
                query: row["query"],
                locations: locations,
                remoteOnly: row["remote_only"],
                isEnabled: row["is_enabled"],
                createdAt: Date(timeIntervalSince1970: row["created_at"]),
                updatedAt: Date(timeIntervalSince1970: row["updated_at"])
            )
        }
    }

    public func sources(configurationID: SearchConfigurationID) throws -> [SearchSource] {
        try database.pool.read { db in
            try Row.fetchAll(
                db,
                sql: """
                    SELECT * FROM search_sources
                    WHERE is_enabled = 1 AND (configuration_id = ? OR configuration_id IS NULL)
                    ORDER BY created_at
                    """,
                arguments: [configurationID.description]
            ).compactMap { row in
                guard let id = SearchSourceID(row["id"]),
                    let kind = SearchSourceKind(rawValue: row["kind"])
                else { return nil }
                return SearchSource(
                    id: id,
                    configurationID: (row["configuration_id"] as String?).flatMap(SearchConfigurationID.init),
                    name: row["name"],
                    kind: kind,
                    baseURL: (row["base_url"] as String?).flatMap(URL.init(string:)),
                    isEnabled: row["is_enabled"],
                    createdAt: Date(timeIntervalSince1970: row["created_at"])
                )
            }
        }
    }

    public func save(source: SearchSource) throws {
        try database.pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO search_sources
                        (id, configuration_id, name, kind, base_url, is_enabled, created_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET configuration_id = excluded.configuration_id,
                        name = excluded.name, kind = excluded.kind, base_url = excluded.base_url,
                        is_enabled = excluded.is_enabled
                    """,
                arguments: [
                    source.id.description, source.configurationID?.description, source.name,
                    source.kind.rawValue, source.baseURL?.absoluteString, source.isEnabled,
                    source.createdAt.databaseTimestamp,
                ])
        }
    }

    public func save(run: SearchRun) throws {
        try database.pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO search_runs
                        (id, configuration_id, trigger, status, started_at, finished_at,
                         discovered_count, analyzed_count, error_summary)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET status = excluded.status,
                        finished_at = excluded.finished_at, discovered_count = excluded.discovered_count,
                        analyzed_count = excluded.analyzed_count, error_summary = excluded.error_summary
                    """,
                arguments: [
                    run.id.description, run.configurationID.description, run.trigger.rawValue,
                    run.status.rawValue, run.startedAt.databaseTimestamp, run.finishedAt?.databaseTimestamp,
                    run.discoveredCount, run.analyzedCount, run.errorSummary,
                ])
        }
    }

    public func checkpoint(candidate: SearchCandidate, normalizedURL: String) throws {
        try database.pool.write { db in
            try db.execute(
                sql: """
                    INSERT OR IGNORE INTO search_candidates
                        (id, run_id, source_id, url, normalized_url, title, company, provenance, discovered_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [
                    candidate.id.description, candidate.runID.description, candidate.sourceID?.description,
                    candidate.url.absoluteString, normalizedURL, candidate.title, candidate.company,
                    candidate.provenance, candidate.discoveredAt.databaseTimestamp,
                ])
        }
    }

    public func recordSourceError(
        runID: SearchRunID, sourceID: SearchSourceID?, code: String,
        message: String, occurredAt: Date = .now
    ) throws {
        try database.pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO search_source_errors
                        (id, run_id, source_id, code, message, occurred_at) VALUES (?, ?, ?, ?, ?, ?)
                    """,
                arguments: [
                    UUID().uuidString.lowercased(), runID.description, sourceID?.description,
                    code, message, occurredAt.databaseTimestamp,
                ])
        }
    }
}

public actor AnalysisRepository {
    private let database: AppDatabase

    public init(database: AppDatabase) { self.database = database }

    public func save(_ analysis: JobAnalysis) throws {
        try database.pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO job_analyses (
                        id, job_id, profile_version_id, overall_score, rubric_version,
                        selected_document_id, selection_rationale, model, prompt_version,
                        schema_version, usage_json, created_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [
                    analysis.id.description, analysis.jobID.description, analysis.profileVersionID.description,
                    analysis.fit.overall, analysis.fit.rubricVersion, analysis.selectedDocumentID?.description,
                    analysis.selectionRationale, analysis.model, analysis.promptVersion, analysis.schemaVersion,
                    try PersistenceCoding.encode(analysis.tokenUsage), analysis.createdAt.databaseTimestamp,
                ])
            for dimension in analysis.fit.dimensions {
                try db.execute(
                    sql: """
                        INSERT INTO fit_dimensions
                            (analysis_id, kind, score, status, rationale, is_confirmed_hard_conflict)
                        VALUES (?, ?, ?, ?, ?, ?)
                        """,
                    arguments: [
                        analysis.id.description, dimension.kind.rawValue, dimension.score,
                        dimension.status.rawValue, dimension.rationale, dimension.isConfirmedHardConflict,
                    ])
            }
            for requirement in analysis.requirements {
                try db.execute(
                    sql: """
                        INSERT INTO requirements
                            (id, analysis_id, job_id, kind, label, is_required, source_text, sort_order)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                    arguments: [
                        requirement.id.description, analysis.id.description, requirement.jobID.description,
                        requirement.kind.rawValue, requirement.label, requirement.isRequired,
                        requirement.sourceText, requirement.sortOrder,
                    ])
            }
        }
    }
}

public actor ApplicationRepository {
    private let database: AppDatabase

    public init(database: AppDatabase) { self.database = database }

    public func save(
        package: ApplicationPackage,
        items: [ApplicationPackageItem],
        drafts: [GeneratedDraft]
    ) throws {
        try database.pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO application_packages
                        (id, job_id, status, output_mode, output_folder_name, created_at, completed_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET status = excluded.status,
                        output_mode = excluded.output_mode, output_folder_name = excluded.output_folder_name,
                        completed_at = excluded.completed_at
                    """,
                arguments: [
                    package.id.description, package.jobID.description, package.status.rawValue,
                    package.outputMode.rawValue, package.outputFolderName,
                    package.createdAt.databaseTimestamp, package.completedAt?.databaseTimestamp,
                ])
            try db.execute(
                sql: "DELETE FROM application_package_items WHERE package_id = ?", arguments: [package.id.description])
            for item in items.sorted(by: { $0.sortOrder < $1.sortOrder }) {
                guard item.packageID == package.id else {
                    throw DomainError.invalidValue(field: "packageID", reason: "item belongs to another package")
                }
                try db.execute(
                    sql: """
                        INSERT INTO application_package_items
                            (id, package_id, kind, document_id, draft_id, filename, sort_order, is_included)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                    arguments: [
                        item.id.description, item.packageID.description, item.kind.rawValue,
                        item.documentID?.description, item.draftID?.description, item.filename,
                        item.sortOrder, item.isIncluded,
                    ])
            }
            for draft in drafts {
                guard draft.packageID == package.id else {
                    throw DomainError.invalidValue(field: "packageID", reason: "draft belongs to another package")
                }
                try db.execute(
                    sql: """
                        INSERT INTO generated_document_drafts
                            (id, package_id, kind, content, model, prompt_version, usage_json, created_at, updated_at)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                        ON CONFLICT(id) DO UPDATE SET content = excluded.content,
                            model = excluded.model, prompt_version = excluded.prompt_version,
                            usage_json = excluded.usage_json, updated_at = excluded.updated_at
                        """,
                    arguments: [
                        draft.id.description, draft.packageID.description, draft.kind.rawValue,
                        draft.content, draft.model, draft.promptVersion,
                        try PersistenceCoding.encode(draft.tokenUsage),
                        draft.createdAt.databaseTimestamp, draft.updatedAt.databaseTimestamp,
                    ])
            }
        }
    }
}

public actor ScheduleRepository: SchedulePersisting {
    private let database: AppDatabase

    public init(database: AppDatabase) { self.database = database }

    public func save(_ schedule: SearchSchedule) throws {
        try database.pool.write { db in
            let weekdayValues = schedule.weekdays.map(\.rawValue).sorted()
            try db.execute(
                sql: """
                    INSERT INTO schedules (
                        id, configuration_id, weekdays_json, hour, minute, time_zone_identifier,
                        is_enabled, created_at, last_successful_run_at, updated_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET configuration_id = excluded.configuration_id,
                        weekdays_json = excluded.weekdays_json, hour = excluded.hour, minute = excluded.minute,
                        time_zone_identifier = excluded.time_zone_identifier, is_enabled = excluded.is_enabled,
                        last_successful_run_at = excluded.last_successful_run_at, updated_at = excluded.updated_at
                    """,
                arguments: [
                    schedule.id.description, schedule.configurationID.description,
                    try PersistenceCoding.encode(weekdayValues), schedule.localTime.hour,
                    schedule.localTime.minute, schedule.timeZoneIdentifier, schedule.isEnabled,
                    schedule.createdAt.databaseTimestamp, schedule.lastSuccessfulRunAt?.databaseTimestamp,
                    schedule.updatedAt.databaseTimestamp,
                ])
        }
    }

    public func enabledSchedules() throws -> [SearchSchedule] {
        try database.pool.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM schedules WHERE is_enabled = 1 ORDER BY updated_at").map { row in
                let values = try PersistenceCoding.decode([Int].self, from: row["weekdays_json"] as Data)
                let weekdays = Set(values.compactMap(Weekday.init(rawValue:)))
                return try SearchSchedule(
                    id: ScheduleID(row["id"])!, configurationID: SearchConfigurationID(row["configuration_id"])!,
                    weekdays: weekdays, localTime: LocalTime(hour: row["hour"], minute: row["minute"]),
                    timeZoneIdentifier: row["time_zone_identifier"], isEnabled: row["is_enabled"],
                    createdAt: Date(timeIntervalSince1970: row["created_at"]),
                    lastSuccessfulRunAt: (row["last_successful_run_at"] as Double?).map(
                        Date.init(timeIntervalSince1970:)),
                    updatedAt: Date(timeIntervalSince1970: row["updated_at"])
                )
            }
        }
    }

    public func markSuccessful(id: ScheduleID, at date: Date) throws {
        try database.pool.write { db in
            try db.execute(
                sql: "UPDATE schedules SET last_successful_run_at = ?, updated_at = ? WHERE id = ?",
                arguments: [date.databaseTimestamp, date.databaseTimestamp, id.description]
            )
        }
    }
}

public actor UsageRepository {
    private let database: AppDatabase

    public init(database: AppDatabase) { self.database = database }

    public func record(_ event: UsageEvent) throws {
        try database.pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO token_usage_events (
                        id, operation, model, input_tokens, cached_input_tokens, output_tokens,
                        reasoning_tokens, total_tokens, occurred_at, search_run_id, job_id
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [
                    event.id.description, event.operation, event.model, event.usage.inputTokens,
                    event.usage.cachedInputTokens, event.usage.outputTokens, event.usage.reasoningTokens,
                    event.usage.totalTokens, event.occurredAt.databaseTimestamp,
                    event.searchRunID?.description, event.jobID?.description,
                ])
        }
    }

    public func totalUsage(since: Date? = nil) throws -> TokenUsage {
        try database.pool.read { db in
            let sql: String
            let arguments: StatementArguments
            if let since {
                sql = """
                    SELECT COALESCE(SUM(input_tokens), 0) AS input_tokens,
                           COALESCE(SUM(cached_input_tokens), 0) AS cached_input_tokens,
                           COALESCE(SUM(output_tokens), 0) AS output_tokens,
                           COALESCE(SUM(reasoning_tokens), 0) AS reasoning_tokens,
                           COALESCE(SUM(total_tokens), 0) AS total_tokens
                    FROM token_usage_events WHERE occurred_at >= ?
                    """
                arguments = [since.databaseTimestamp]
            } else {
                sql = """
                    SELECT COALESCE(SUM(input_tokens), 0) AS input_tokens,
                           COALESCE(SUM(cached_input_tokens), 0) AS cached_input_tokens,
                           COALESCE(SUM(output_tokens), 0) AS output_tokens,
                           COALESCE(SUM(reasoning_tokens), 0) AS reasoning_tokens,
                           COALESCE(SUM(total_tokens), 0) AS total_tokens
                    FROM token_usage_events
                    """
                arguments = []
            }
            let row = try Row.fetchOne(db, sql: sql, arguments: arguments)!
            return TokenUsage(
                inputTokens: row["input_tokens"], cachedInputTokens: row["cached_input_tokens"],
                outputTokens: row["output_tokens"], reasoningTokens: row["reasoning_tokens"],
                totalTokens: row["total_tokens"]
            )
        }
    }
}

public actor OperationLeaseRepository: LeasePersisting {
    private let database: AppDatabase

    public init(database: AppDatabase) { self.database = database }

    public func acquire(
        name: String, owner: String, duration: TimeInterval, now: Date = .now
    ) throws -> OperationLease? {
        guard !name.isEmpty, !owner.isEmpty, duration > 0 else {
            throw DomainError.invalidValue(field: "lease", reason: "name, owner, and positive duration are required")
        }
        return try database.pool.write { db in
            if let row = try Row.fetchOne(
                db, sql: "SELECT * FROM operation_leases WHERE name = ?", arguments: [name]
            ) {
                let currentOwner: String = row["owner"]
                let expiresAt = Date(timeIntervalSince1970: row["expires_at"])
                if expiresAt > now && currentOwner != owner { return nil }
            }
            let lease = OperationLease(
                name: name, owner: owner, acquiredAt: now,
                expiresAt: now.addingTimeInterval(duration)
            )
            try db.execute(
                sql: """
                    INSERT INTO operation_leases (id, name, owner, acquired_at, expires_at)
                    VALUES (?, ?, ?, ?, ?)
                    ON CONFLICT(name) DO UPDATE SET id = excluded.id, owner = excluded.owner,
                        acquired_at = excluded.acquired_at, expires_at = excluded.expires_at
                    """,
                arguments: [
                    lease.id.description, lease.name, lease.owner,
                    lease.acquiredAt.databaseTimestamp, lease.expiresAt.databaseTimestamp,
                ])
            return lease
        }
    }

    public func release(name: String, owner: String) throws {
        try database.pool.write { db in
            try db.execute(
                sql: "DELETE FROM operation_leases WHERE name = ? AND owner = ?",
                arguments: [name, owner]
            )
        }
    }

    public func purgeExpired(at date: Date = .now) throws {
        try database.pool.write { db in
            try db.execute(
                sql: "DELETE FROM operation_leases WHERE expires_at <= ?", arguments: [date.databaseTimestamp])
        }
    }
}
