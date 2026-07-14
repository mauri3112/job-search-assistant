# Privacy and security

- Application data and managed document copies remain local unless the user initiates an OpenAI-backed operation.
- OpenAI requests use the user's own API key, set `store: false`, and send only operation-relevant content.
- The API key is stored in Keychain and is never placed in SQLite, UserDefaults, logs, or source control.
- Imported originals are never changed or moved.
- Public webpages are untrusted data. The app strips active content, blocks private-network destinations, uses ephemeral sessions, and never authenticates to job portals.
- Local SQLite and managed files are protected by the App Sandbox and macOS/FileVault rather than application-level encryption.

