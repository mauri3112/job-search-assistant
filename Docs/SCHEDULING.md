# Scheduling

The main app persists the query, weekdays, local time, time zone, hosted source, and schedule in the shared GRDB database before registering the embedded login item with `SMAppService`. The UI surfaces macOS states including approval required and helper unavailable.

The `LSUIElement` helper starts a `NSBackgroundActivityScheduler`, checks dynamic schedules, and acquires a transactional cross-process lease. Due work is limited by target linkage and protocol surface to public discovery and job analysis. It cannot generate letters, build packages, modify application documents, fill forms, or submit applications.

The helper uses the shared Keychain access group, checkpoints candidates and partial results, records source failures and token usage, and posts a local completion notification. Recurrence uses each schedule's IANA time zone, handles DST gaps and repeated times, and performs at most one catch-up run after missed occurrences.

Execution is best-effort. Sleep, logout, thermal state, energy policy, missing network/API access, or Login Items approval can delay or prevent a run. Closed-app scheduling is accepted only for a correctly signed build whose helper, App Group, Keychain access, notification, and real search have been tested outside Xcode.
