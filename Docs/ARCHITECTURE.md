# Architecture

The project uses feature-scoped SwiftUI MVVM over protocol-driven service modules. Domain models are `Sendable`; long operations stream typed progress events; actors own mutable shared work.

Persistent state uses GRDB/SQLite with immutable profile versions, append-only migrations, incremental search checkpoints, and database-backed cross-process leases. Secrets are stored in Keychain. Files are copied into managed storage through private staging locations and atomically promoted.

The main application composes all modules. The scheduler helper links only search, persistence, AI, platform, and scheduling capabilities; application-package and generated-letter modules are intentionally absent.

