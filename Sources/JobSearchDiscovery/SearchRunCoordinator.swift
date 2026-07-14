import Foundation

public enum SearchRunEvent<Analysis: Sendable>: Sendable {
    case started(Date)
    case providerStarted(String)
    case providerFailed(name: String, message: String)
    case candidatesDiscovered(Int)
    case candidateStarted(DiscoveryCandidate)
    case candidateSkipped(DiscoveryCandidate, reason: String)
    case analyzed(candidate: DiscoveryCandidate, job: ExtractedJob, analysis: Analysis)
    case completed(SearchRunSummary)
    case cancelled(SearchRunSummary)
}

public struct SearchRunSummary: Codable, Sendable, Equatable {
    public var startedAt: Date
    public var finishedAt: Date
    public var providersChecked: Int
    public var candidatesFound: Int
    public var analyzed: Int
    public var skipped: Int
    public var errors: Int

    public init(
        startedAt: Date,
        finishedAt: Date,
        providersChecked: Int,
        candidatesFound: Int,
        analyzed: Int,
        skipped: Int,
        errors: Int
    ) {
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.providersChecked = providersChecked
        self.candidatesFound = candidatesFound
        self.analyzed = analyzed
        self.skipped = skipped
        self.errors = errors
    }
}

public actor SearchRunCoordinator<Analyzer: JobAnalyzer> {
    public typealias Event = SearchRunEvent<Analyzer.Analysis>

    private let providers: [any JobDiscoveryProvider]
    private let fetcher: any JobPageFetcher
    private let extractor: any JobPageExtractor
    private let analyzer: Analyzer
    private var activeTask: Task<Void, Never>?

    public init(
        providers: [any JobDiscoveryProvider],
        fetcher: any JobPageFetcher,
        extractor: any JobPageExtractor = StaticHTMLJobExtractor(),
        analyzer: Analyzer
    ) {
        self.providers = providers
        self.fetcher = fetcher
        self.extractor = extractor
        self.analyzer = analyzer
    }

    public func start(plan: SearchPlan) throws -> AsyncThrowingStream<Event, Error> {
        guard activeTask == nil else { throw DiscoveryError.runAlreadyActive }
        let pair = AsyncThrowingStream<Event, Error>.makeStream()
        activeTask = Task { [plan, providers, fetcher, extractor, analyzer] in
            await Self.execute(
                plan: plan,
                providers: providers,
                fetcher: fetcher,
                extractor: extractor,
                analyzer: analyzer,
                continuation: pair.continuation
            )
            self.clearActiveTask()
        }
        pair.continuation.onTermination = { [weak self] termination in
            guard case .cancelled = termination else { return }
            Task { await self?.cancel() }
        }
        return pair.stream
    }

    public func cancel() {
        activeTask?.cancel()
    }

    public func isRunning() -> Bool { activeTask != nil }

    private func clearActiveTask() { activeTask = nil }

    private static func execute(
        plan: SearchPlan,
        providers: [any JobDiscoveryProvider],
        fetcher: any JobPageFetcher,
        extractor: any JobPageExtractor,
        analyzer: Analyzer,
        continuation: AsyncThrowingStream<Event, Error>.Continuation
    ) async {
        let startedAt = Date()
        continuation.yield(.started(startedAt))
        var candidates: [DiscoveryCandidate] = []
        var seenURLs = Set<URL>()
        var providerErrors = 0

        for provider in providers {
            if Task.isCancelled { break }
            continuation.yield(.providerStarted(provider.name))
            do {
                let discovered = try await provider.discover(using: plan)
                for candidate in discovered {
                    guard let canonical = URLCanonicalizer().canonicalize(candidate.url),
                        seenURLs.insert(canonical).inserted
                    else { continue }
                    var normalized = candidate
                    normalized.url = canonical
                    candidates.append(normalized)
                    if candidates.count >= plan.maximumResults { break }
                }
            } catch is CancellationError {
                break
            } catch {
                providerErrors += 1
                continuation.yield(.providerFailed(name: provider.name, message: error.localizedDescription))
            }
            if candidates.count >= plan.maximumResults { break }
        }

        continuation.yield(.candidatesDiscovered(candidates.count))
        var analyzedCount = 0
        var skippedCount = 0
        var analysisErrors = 0

        for candidate in candidates {
            if Task.isCancelled { break }
            continuation.yield(.candidateStarted(candidate))
            do {
                let page = try await fetcher.fetch(candidate.url)
                let job = try extractor.extract(from: page)
                guard job.appearsToBeJob else {
                    skippedCount += 1
                    continuation.yield(
                        .candidateSkipped(candidate, reason: DiscoveryError.notAJob.localizedDescription))
                    continue
                }
                let analysis = try await analyzer.analyze(job)
                analyzedCount += 1
                continuation.yield(.analyzed(candidate: candidate, job: job, analysis: analysis))
            } catch is CancellationError {
                break
            } catch {
                analysisErrors += 1
                skippedCount += 1
                continuation.yield(.candidateSkipped(candidate, reason: error.localizedDescription))
            }
        }

        let summary = SearchRunSummary(
            startedAt: startedAt,
            finishedAt: Date(),
            providersChecked: providers.count,
            candidatesFound: candidates.count,
            analyzed: analyzedCount,
            skipped: skippedCount,
            errors: providerErrors + analysisErrors
        )
        if Task.isCancelled {
            continuation.yield(.cancelled(summary))
        } else {
            continuation.yield(.completed(summary))
        }
        continuation.finish()
    }
}
