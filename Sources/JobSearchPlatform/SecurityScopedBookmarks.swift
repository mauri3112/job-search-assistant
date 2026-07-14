import Foundation

public protocol SecurityScopedBookmarkStore: Sendable {
    func makeBookmark(for url: URL, access: SecurityScopedAccess) async throws -> Data
    func resolve(_ data: Data) async throws -> ResolvedSecurityScopedURL
}

public enum SecurityScopedAccess: String, Codable, Sendable {
    case readOnly
    case readWrite
}
public struct ResolvedSecurityScopedURL: @unchecked Sendable {
    public let url: URL
    public let isStale: Bool

    public init(url: URL, isStale: Bool) {
        self.url = url
        self.isStale = isStale
    }

    public func withAccess<T>(_ operation: (URL) throws -> T) rethrows -> T {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        return try operation(url)
    }
}

public actor FoundationBookmarkStore: SecurityScopedBookmarkStore {
    public init() {}

    public func makeBookmark(for url: URL, access: SecurityScopedAccess) throws -> Data {
        var options: URL.BookmarkCreationOptions = [.withSecurityScope]
        if access == .readOnly { options.insert(.securityScopeAllowOnlyReadAccess) }
        return try url.bookmarkData(
            options: options,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    public func resolve(_ data: Data) throws -> ResolvedSecurityScopedURL {
        var stale = false
        let url = try URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope, .withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
        return ResolvedSecurityScopedURL(url: url, isStale: stale)
    }
}
