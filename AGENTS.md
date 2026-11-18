# Repository guidance

## App platforms

Build and test the native app on macOS.

- Never add real CVs, recommendation letters, certificates, API keys, signing credentials, or copied job pages containing personal data.
- Keep the app buildable after every vertical slice.
- Views must not access GRDB, Keychain, URLSession, or the filesystem directly.
- Preserve user-confirmed profile values unless the user explicitly accepts a conflicting patch.
- Scheduled runs must never generate letters, prepare application folders, or submit applications.
- Use `store: false` for every OpenAI Responses API request.
- Add or update tests with every behavior change.
- Run `./Scripts/test.sh` before handoff. Run Xcode validation too when full Xcode is available.
- Only the integration lead changes `Package.swift`, `project.yml`, entitlements, xcconfig files, and migration ordering.

## Solo development workflow

- This is a solo developer project. Commit and push completed changes directly to `main` unless the user specifies a different branch or workflow.
- Always have a review subagent check the changes before pushing. Address its findings and complete the relevant checks before the push.
