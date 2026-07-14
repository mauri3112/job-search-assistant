import Foundation
import GRDB
import JobSearchDomain

public enum JobSearchPersistenceModule {
    public static let migrationIdentifier = "v1_initial"
}

public final class AppDatabase: @unchecked Sendable {
    public let pool: DatabasePool

    public init(path: String) throws {
        var configuration = Configuration()
        configuration.label = "JobSearchAssistant"
        configuration.maximumReaderCount = 5
        configuration.busyMode = .timeout(5)
        configuration.prepareDatabase { database in
            try database.execute(sql: "PRAGMA foreign_keys = ON")
            try database.execute(sql: "PRAGMA journal_mode = WAL")
            try database.execute(sql: "PRAGMA synchronous = NORMAL")
        }
        pool = try DatabasePool(path: path, configuration: configuration)
        try Self.makeMigrator().migrate(pool)
    }

    public static func makeMigrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration(JobSearchPersistenceModule.migrationIdentifier) { database in
            try createVersion1Schema(in: database)
        }
        return migrator
    }

    private static func createVersion1Schema(in db: Database) throws {
        try db.execute(
            sql: """
                CREATE TABLE documents (
                    id TEXT PRIMARY KEY NOT NULL,
                    display_name TEXT NOT NULL,
                    stored_filename TEXT NOT NULL,
                    content_type TEXT NOT NULL,
                    kind TEXT NOT NULL,
                    sha256 TEXT NOT NULL UNIQUE,
                    byte_count INTEGER NOT NULL CHECK (byte_count >= 0),
                    is_enabled INTEGER NOT NULL DEFAULT 1,
                    is_primary INTEGER NOT NULL DEFAULT 0,
                    extraction_status TEXT NOT NULL,
                    extraction_error TEXT,
                    created_at REAL NOT NULL,
                    updated_at REAL NOT NULL
                );
                CREATE UNIQUE INDEX documents_one_primary_cv
                    ON documents(kind) WHERE kind = 'curriculumVitae' AND is_primary = 1;

                CREATE TABLE document_pages (
                    id TEXT PRIMARY KEY NOT NULL,
                    document_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
                    page_number INTEGER NOT NULL CHECK (page_number > 0),
                    text TEXT NOT NULL,
                    used_ocr INTEGER NOT NULL DEFAULT 0,
                    confidence REAL CHECK (confidence IS NULL OR (confidence >= 0 AND confidence <= 1)),
                    UNIQUE(document_id, page_number)
                );
                CREATE TABLE tags (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL COLLATE NOCASE UNIQUE
                );
                CREATE TABLE document_tags (
                    document_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
                    tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
                    PRIMARY KEY(document_id, tag_id)
                );
                CREATE TABLE photos (
                    id TEXT PRIMARY KEY NOT NULL,
                    document_id TEXT REFERENCES documents(id) ON DELETE SET NULL,
                    stored_filename TEXT NOT NULL,
                    sha256 TEXT NOT NULL UNIQUE,
                    created_at REAL NOT NULL
                );

                CREATE TABLE profile_versions (
                    id TEXT PRIMARY KEY NOT NULL,
                    parent_id TEXT REFERENCES profile_versions(id) ON DELETE RESTRICT,
                    schema_version INTEGER NOT NULL,
                    snapshot_json BLOB NOT NULL,
                    change_summary TEXT,
                    created_at REAL NOT NULL
                );
                CREATE INDEX profile_versions_created_at ON profile_versions(created_at DESC);
                CREATE TABLE profile_field_values (
                    profile_version_id TEXT NOT NULL REFERENCES profile_versions(id) ON DELETE CASCADE,
                    field_key TEXT NOT NULL,
                    value_json BLOB NOT NULL,
                    authority INTEGER NOT NULL,
                    confidence REAL,
                    is_confirmed INTEGER NOT NULL,
                    updated_at REAL NOT NULL,
                    PRIMARY KEY(profile_version_id, field_key)
                );
                CREATE TABLE profile_evidence (
                    id TEXT PRIMARY KEY NOT NULL,
                    document_id TEXT REFERENCES documents(id) ON DELETE SET NULL,
                    page_number INTEGER,
                    excerpt TEXT NOT NULL,
                    created_at REAL NOT NULL
                );
                CREATE TABLE profile_field_evidence (
                    profile_version_id TEXT NOT NULL,
                    field_key TEXT NOT NULL,
                    evidence_id TEXT NOT NULL REFERENCES profile_evidence(id) ON DELETE CASCADE,
                    PRIMARY KEY(profile_version_id, field_key, evidence_id),
                    FOREIGN KEY(profile_version_id, field_key)
                        REFERENCES profile_field_values(profile_version_id, field_key) ON DELETE CASCADE
                );
                CREATE TABLE conversations (
                    id TEXT PRIMARY KEY NOT NULL,
                    profile_version_id TEXT NOT NULL REFERENCES profile_versions(id) ON DELETE RESTRICT,
                    title TEXT,
                    created_at REAL NOT NULL,
                    updated_at REAL NOT NULL
                );
                CREATE TABLE conversation_messages (
                    id TEXT PRIMARY KEY NOT NULL,
                    conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
                    role TEXT NOT NULL,
                    content TEXT NOT NULL,
                    created_at REAL NOT NULL
                );
                CREATE INDEX conversation_messages_order ON conversation_messages(conversation_id, created_at);
                CREATE TABLE patch_proposals (
                    id TEXT PRIMARY KEY NOT NULL,
                    base_version_id TEXT NOT NULL REFERENCES profile_versions(id) ON DELETE RESTRICT,
                    status TEXT NOT NULL,
                    proposal_json BLOB NOT NULL,
                    created_at REAL NOT NULL,
                    resolved_at REAL
                );
                CREATE TABLE patch_operations (
                    id TEXT PRIMARY KEY NOT NULL,
                    proposal_id TEXT NOT NULL REFERENCES patch_proposals(id) ON DELETE CASCADE,
                    sort_order INTEGER NOT NULL,
                    field_key TEXT NOT NULL,
                    operation_json BLOB NOT NULL,
                    UNIQUE(proposal_id, sort_order)
                );

                CREATE TABLE search_configurations (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    query TEXT NOT NULL,
                    locations_json BLOB NOT NULL,
                    remote_only INTEGER NOT NULL,
                    is_enabled INTEGER NOT NULL,
                    created_at REAL NOT NULL,
                    updated_at REAL NOT NULL
                );
                CREATE TABLE search_sources (
                    id TEXT PRIMARY KEY NOT NULL,
                    configuration_id TEXT REFERENCES search_configurations(id) ON DELETE CASCADE,
                    name TEXT NOT NULL,
                    kind TEXT NOT NULL,
                    base_url TEXT,
                    is_enabled INTEGER NOT NULL,
                    created_at REAL NOT NULL,
                    UNIQUE(configuration_id, base_url)
                );
                CREATE TABLE search_runs (
                    id TEXT PRIMARY KEY NOT NULL,
                    configuration_id TEXT NOT NULL REFERENCES search_configurations(id) ON DELETE RESTRICT,
                    trigger TEXT NOT NULL,
                    status TEXT NOT NULL,
                    started_at REAL NOT NULL,
                    finished_at REAL,
                    discovered_count INTEGER NOT NULL DEFAULT 0,
                    analyzed_count INTEGER NOT NULL DEFAULT 0,
                    error_summary TEXT
                );
                CREATE INDEX search_runs_configuration_started ON search_runs(configuration_id, started_at DESC);
                CREATE TABLE search_source_results (
                    run_id TEXT NOT NULL REFERENCES search_runs(id) ON DELETE CASCADE,
                    source_id TEXT NOT NULL REFERENCES search_sources(id) ON DELETE CASCADE,
                    discovered_count INTEGER NOT NULL DEFAULT 0,
                    completed_at REAL,
                    PRIMARY KEY(run_id, source_id)
                );
                CREATE TABLE search_source_errors (
                    id TEXT PRIMARY KEY NOT NULL,
                    run_id TEXT NOT NULL REFERENCES search_runs(id) ON DELETE CASCADE,
                    source_id TEXT REFERENCES search_sources(id) ON DELETE SET NULL,
                    code TEXT NOT NULL,
                    message TEXT NOT NULL,
                    occurred_at REAL NOT NULL
                );
                CREATE TABLE search_candidates (
                    id TEXT PRIMARY KEY NOT NULL,
                    run_id TEXT NOT NULL REFERENCES search_runs(id) ON DELETE CASCADE,
                    source_id TEXT REFERENCES search_sources(id) ON DELETE SET NULL,
                    url TEXT NOT NULL,
                    normalized_url TEXT NOT NULL,
                    title TEXT,
                    company TEXT,
                    provenance TEXT NOT NULL,
                    discovered_at REAL NOT NULL,
                    UNIQUE(run_id, normalized_url)
                );
                CREATE TABLE candidate_provenance (
                    candidate_id TEXT NOT NULL REFERENCES search_candidates(id) ON DELETE CASCADE,
                    source_id TEXT REFERENCES search_sources(id) ON DELETE SET NULL,
                    source_url TEXT NOT NULL,
                    discovered_at REAL NOT NULL,
                    PRIMARY KEY(candidate_id, source_url)
                );

                CREATE TABLE jobs (
                    id TEXT PRIMARY KEY NOT NULL,
                    canonical_url TEXT NOT NULL UNIQUE,
                    source_id TEXT REFERENCES search_sources(id) ON DELETE SET NULL,
                    external_id TEXT,
                    title TEXT NOT NULL,
                    company TEXT NOT NULL,
                    location TEXT,
                    normalized_fingerprint TEXT NOT NULL,
                    summary TEXT,
                    content_hash TEXT,
                    posted_at REAL,
                    discovered_at REAL NOT NULL,
                    updated_at REAL NOT NULL,
                    status TEXT NOT NULL,
                    is_favorite INTEGER NOT NULL DEFAULT 0,
                    notes TEXT NOT NULL DEFAULT ''
                );
                CREATE UNIQUE INDEX jobs_source_external
                    ON jobs(source_id, external_id) WHERE source_id IS NOT NULL AND external_id IS NOT NULL;
                CREATE UNIQUE INDEX jobs_fingerprint ON jobs(normalized_fingerprint);
                CREATE UNIQUE INDEX jobs_content_hash ON jobs(content_hash) WHERE content_hash IS NOT NULL;
                CREATE TABLE job_url_aliases (
                    url TEXT PRIMARY KEY NOT NULL,
                    job_id TEXT NOT NULL REFERENCES jobs(id) ON DELETE CASCADE
                );
                CREATE TABLE job_analyses (
                    id TEXT PRIMARY KEY NOT NULL,
                    job_id TEXT NOT NULL REFERENCES jobs(id) ON DELETE CASCADE,
                    profile_version_id TEXT NOT NULL REFERENCES profile_versions(id) ON DELETE RESTRICT,
                    overall_score REAL,
                    rubric_version INTEGER NOT NULL,
                    selected_document_id TEXT REFERENCES documents(id) ON DELETE SET NULL,
                    selection_rationale TEXT,
                    model TEXT NOT NULL,
                    prompt_version TEXT NOT NULL,
                    schema_version INTEGER NOT NULL,
                    usage_json BLOB NOT NULL,
                    created_at REAL NOT NULL
                );
                CREATE INDEX job_analyses_job_created ON job_analyses(job_id, created_at DESC);
                CREATE TABLE fit_dimensions (
                    analysis_id TEXT NOT NULL REFERENCES job_analyses(id) ON DELETE CASCADE,
                    kind TEXT NOT NULL,
                    score REAL,
                    status TEXT NOT NULL,
                    rationale TEXT NOT NULL,
                    is_confirmed_hard_conflict INTEGER NOT NULL,
                    PRIMARY KEY(analysis_id, kind)
                );
                CREATE TABLE requirements (
                    id TEXT PRIMARY KEY NOT NULL,
                    analysis_id TEXT NOT NULL REFERENCES job_analyses(id) ON DELETE CASCADE,
                    job_id TEXT NOT NULL REFERENCES jobs(id) ON DELETE CASCADE,
                    kind TEXT NOT NULL,
                    label TEXT NOT NULL,
                    is_required INTEGER NOT NULL,
                    source_text TEXT,
                    sort_order INTEGER NOT NULL,
                    UNIQUE(analysis_id, sort_order)
                );

                CREATE TABLE application_packages (
                    id TEXT PRIMARY KEY NOT NULL,
                    job_id TEXT NOT NULL REFERENCES jobs(id) ON DELETE RESTRICT,
                    status TEXT NOT NULL,
                    output_mode TEXT NOT NULL,
                    output_folder_name TEXT,
                    created_at REAL NOT NULL,
                    completed_at REAL
                );
                CREATE TABLE application_package_items (
                    id TEXT PRIMARY KEY NOT NULL,
                    package_id TEXT NOT NULL REFERENCES application_packages(id) ON DELETE CASCADE,
                    kind TEXT NOT NULL,
                    document_id TEXT REFERENCES documents(id) ON DELETE RESTRICT,
                    draft_id TEXT REFERENCES generated_document_drafts(id) ON DELETE RESTRICT,
                    filename TEXT NOT NULL,
                    sort_order INTEGER NOT NULL,
                    is_included INTEGER NOT NULL,
                    UNIQUE(package_id, sort_order)
                );
                CREATE TABLE generated_document_drafts (
                    id TEXT PRIMARY KEY NOT NULL,
                    package_id TEXT NOT NULL REFERENCES application_packages(id) ON DELETE CASCADE,
                    kind TEXT NOT NULL,
                    content TEXT NOT NULL,
                    model TEXT NOT NULL,
                    prompt_version TEXT NOT NULL,
                    usage_json BLOB NOT NULL,
                    created_at REAL NOT NULL,
                    updated_at REAL NOT NULL
                );

                CREATE TABLE settings (
                    key TEXT PRIMARY KEY NOT NULL,
                    value_json BLOB NOT NULL,
                    updated_at REAL NOT NULL
                );
                CREATE TABLE available_models (
                    id TEXT PRIMARY KEY NOT NULL,
                    supports_structured_output INTEGER NOT NULL DEFAULT 0,
                    supports_web_search INTEGER NOT NULL DEFAULT 0,
                    probed_at REAL
                );
                CREATE TABLE security_scoped_bookmarks (
                    key TEXT PRIMARY KEY NOT NULL,
                    bookmark_data BLOB NOT NULL,
                    updated_at REAL NOT NULL
                );
                CREATE TABLE schedules (
                    id TEXT PRIMARY KEY NOT NULL,
                    configuration_id TEXT NOT NULL REFERENCES search_configurations(id) ON DELETE CASCADE,
                    weekdays_json BLOB NOT NULL,
                    hour INTEGER NOT NULL CHECK (hour BETWEEN 0 AND 23),
                    minute INTEGER NOT NULL CHECK (minute BETWEEN 0 AND 59),
                    time_zone_identifier TEXT NOT NULL,
                    is_enabled INTEGER NOT NULL,
                    created_at REAL NOT NULL,
                    last_successful_run_at REAL,
                    updated_at REAL NOT NULL,
                    UNIQUE(configuration_id)
                );
                CREATE TABLE letter_preferences (
                    id INTEGER PRIMARY KEY CHECK (id = 1),
                    preferences_json BLOB NOT NULL,
                    updated_at REAL NOT NULL
                );
                CREATE TABLE token_usage_events (
                    id TEXT PRIMARY KEY NOT NULL,
                    operation TEXT NOT NULL,
                    model TEXT NOT NULL,
                    input_tokens INTEGER NOT NULL,
                    cached_input_tokens INTEGER NOT NULL,
                    output_tokens INTEGER NOT NULL,
                    reasoning_tokens INTEGER NOT NULL,
                    total_tokens INTEGER NOT NULL,
                    occurred_at REAL NOT NULL,
                    search_run_id TEXT REFERENCES search_runs(id) ON DELETE SET NULL,
                    job_id TEXT REFERENCES jobs(id) ON DELETE SET NULL
                );
                CREATE INDEX token_usage_occurred ON token_usage_events(occurred_at DESC);
                CREATE TABLE operation_leases (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL UNIQUE,
                    owner TEXT NOT NULL,
                    acquired_at REAL NOT NULL,
                    expires_at REAL NOT NULL
                );
                CREATE INDEX operation_leases_expiry ON operation_leases(expires_at);
                """)
    }
}

enum PersistenceCoding {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return decoder
    }()

    static func encode<T: Encodable>(_ value: T) throws -> Data { try encoder.encode(value) }
    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try decoder.decode(type, from: data)
    }
}

extension Date {
    var databaseTimestamp: Double { timeIntervalSince1970 }
}
