# Known limitations

- Public career pages change frequently. Static HTML and JSON-LD are preferred; JavaScript fallback remains bounded and source-specific.
- The app does not authenticate to job portals, bypass CAPTCHAs, fill forms, or submit applications.
- Background schedules are best-effort and may be delayed by sleep, thermal policy, or macOS energy scheduling.
- Local SQLite and managed documents are not application-encrypted; macOS account security and FileVault are recommended.
- Live OpenAI tests require a user-provided API key and are excluded from ordinary automated tests.

