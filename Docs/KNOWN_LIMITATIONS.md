# Known limitations

- Public career pages change frequently. Static HTML and JSON-LD are preferred; JavaScript fallback remains bounded and source-specific.
- The app does not authenticate to job portals, bypass CAPTCHAs, fill forms, or submit applications.
- Background schedules are best-effort and may be delayed by sleep, thermal policy, or macOS energy scheduling.
- Local SQLite and managed documents are not application-encrypted; macOS account security and FileVault are recommended.
- Live OpenAI tests require a user-provided API key and are excluded from ordinary automated tests.
- Full Xcode and a Developer ID identity are external release prerequisites. Command Line Tools can validate the package and source targets, but cannot run the XCTest/UI suite, archive the native app, or prove the signed login item.
- The default model identifier is centrally configurable and still must be available to the user's OpenAI project; Settings performs a live model-list and capability probe before relying on it.
- The main app's profile scan/chat, manual search results, and Prepare Files screens currently use protocol-backed demo adapters so the complete native workflow is exercisable without personal documents or network access. Their production engines, repositories, and package pipeline are implemented in `JobSearchKit`, and the scheduler uses the live discovery/analysis path, but the remaining main-app presentation adapters still need to be connected before calling the product feature-complete.
