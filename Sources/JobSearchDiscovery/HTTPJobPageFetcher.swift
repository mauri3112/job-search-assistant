import Foundation

public struct URLSessionJobPageFetcher: JobPageFetcher, @unchecked Sendable {
    private let session: URLSession
    private let policy: PublicURLPolicy
    private let maximumBytes: Int

    public init(maximumBytes: Int = 5_000_000) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpMaximumConnectionsPerHost = 2
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 35
        self.session = URLSession(configuration: configuration, delegate: RedirectPolicyDelegate(), delegateQueue: nil)
        self.policy = PublicURLPolicy()
        self.maximumBytes = maximumBytes
    }

    public func fetch(_ url: URL) async throws -> JobPage {
        try policy.validate(url)
        if let host = url.host { try policy.validateResolvedHost(host) }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        request.setValue("JobSearchAssistant/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw DiscoveryError.invalidResponse(0) }
        try policy.validate(http.url ?? url)
        if let host = (http.url ?? url).host { try policy.validateResolvedHost(host) }
        guard (200..<300).contains(http.statusCode) else { throw DiscoveryError.invalidResponse(http.statusCode) }
        guard data.count <= maximumBytes else { throw DiscoveryError.responseTooLarge }
        let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased()
        guard contentType == nil || contentType!.contains("text/html") || contentType!.contains("application/xhtml")
        else {
            throw DiscoveryError.unsupportedContentType(contentType)
        }
        let encoding = String.Encoding.utf8
        guard let html = String(data: data, encoding: encoding) else {
            throw DiscoveryError.extractionFailed("The job page is not valid UTF-8 HTML.")
        }
        return JobPage(requestedURL: url, finalURL: http.url ?? url, html: html)
    }
}

private final class RedirectPolicyDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let policy = PublicURLPolicy()

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard task.countOfBytesReceived < 5_000_000,
            let url = request.url,
            (try? policy.validate(url)) != nil,
            url.host.map({ (try? policy.validateResolvedHost($0)) != nil }) == true
        else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}
