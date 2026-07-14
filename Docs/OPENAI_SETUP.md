# OpenAI setup

Job Search Assistant calls the OpenAI Responses API directly from the sandboxed app. Enter the key in Settings; it is stored in macOS Keychain under the shared access group and is never written to SQLite, preferences, logs, or the repository.

`Test Connection` first reads `/v1/models`, verifies that the selected model is accessible, and then runs a minimal strict JSON-schema response. Authentication, quota, rate-limit, unavailable-model, malformed-output, refusal, and incomplete-response failures remain distinct.

All requests set `store: false`. Structured tasks use strict `text.format` JSON schemas. Discovery opts into the hosted `web_search` tool and requests source metadata. The default model is defined in `Config/Branding.xcconfig`; availability and capabilities are verified at runtime because model access can differ by project.

Live tests are deliberately opt-in and must receive credentials outside the repository. Never add a key to `.env`, an xcconfig, a test fixture, or a scheme argument.
