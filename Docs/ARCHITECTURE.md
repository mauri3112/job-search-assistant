# Architecture

The project uses feature-scoped SwiftUI MVVM over protocol-driven service modules. Domain models are `Sendable`; long operations stream typed progress events; actors own mutable shared work.

Persistent state uses GRDB/SQLite with immutable profile versions, append-only migrations, incremental search checkpoints, and database-backed cross-process leases. Secrets are stored in Keychain. Files are copied into managed storage through private staging locations and atomically promoted.

The main application composes all modules. The scheduler helper links only search, persistence, AI, platform, and scheduling capabilities; application-package and generated-letter modules are intentionally absent.

## Modules

- `JobSearchDomain`: typed IDs, immutable profile snapshots and proposals, jobs, fit rubric, applications, token usage, and schedules.
- `JobSearchPersistence`: the append-only GRDB migration registry and actor-isolated repositories for documents, profiles, searches, jobs, analyses, packages, usage, schedules, and leases.
- `JobSearchPlatform`: Keychain, security-scoped bookmarks, App Group/Application Support selection, atomic managed storage, sanitization, hashing, and redacted logging.
- `JobSearchAI`: the direct Responses API client, strict structured decoding and one repair attempt, model discovery/capability probing, token admission, and versioned prompts.
- `JobSearchDocuments`: signature/UTI validation, page-level PDF extraction, low-text Vision OCR, allowlisted HTML, thumbnails, and JavaScript-free previews.
- `JobSearchDiscovery`: URL policy and DNS checks, ephemeral fetching, JSON-LD/visible-text extraction, hosted/configured discovery, deduplication, cancellation, and fit analysis.
- `JobSearchApplications`: non-mutating drafts, versioned HTML/CSS rendering, ordered PDF merging, unique folder allocation, atomic promotion, validation, and Finder reveal.
- `JobSearchScheduling`: DST-aware recurrence, catch-up planning, leases, and the discovery-only scheduled executor boundary.

## Data and concurrency

The database uses UUID text keys, UTC timestamps, WAL mode, foreign keys, explicit uniqueness constraints, and transactional migrations. Complete profile snapshots are schema-versioned JSON; independently mergeable fields retain authority, confidence, evidence, and confirmation state. User state on jobs is preserved during listing refresh and deduplication.

Mutable services are actors. UI view models are `@MainActor @Observable`; views call presentation protocols and do not open the database, Keychain, network, or files. Long operations expose typed `AsyncThrowingStream` progress and cancellation. `WKWebView` work remains on the main actor.
