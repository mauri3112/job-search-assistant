import AppKit
import Foundation
import SwiftUI

final class SchedulerAppDelegate: NSObject, NSApplicationDelegate, @unchecked Sendable {
    private var activity: NSBackgroundActivityScheduler?
    private var runtime: SchedulerRuntime?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let runtime = try SchedulerRuntime.make()
            self.runtime = runtime
            Task { _ = await runtime.runDueSearches() }
            scheduleRecurringChecks()
        } catch {
            NSLog("Job Search Assistant scheduler could not start: %@", String(describing: error))
        }
    }

    private func scheduleRecurringChecks() {
        let activity = NSBackgroundActivityScheduler(
            identifier: "com.mauricio.JobSearchAssistant.scheduler.check"
        )
        activity.interval = 15 * 60
        activity.tolerance = 5 * 60
        activity.repeats = true
        activity.qualityOfService = .utility
        activity.schedule { [weak self] completion in
            guard let runtime = self?.runtime else {
                completion(.deferred)
                return
            }
            Task {
                let succeeded = await runtime.runDueSearches()
                completion(succeeded ? .finished : .deferred)
            }
        }
        self.activity = activity
    }
}

@main
struct JobSearchAssistantSchedulerApp: App {
    @NSApplicationDelegateAdaptor(SchedulerAppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
