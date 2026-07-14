import CryptoKit
import Foundation

public struct StorageContainer: Hashable, Sendable {
    public enum Kind: String, Sendable { case appGroup, applicationSupport }
    public let rootURL: URL
    public let kind: Kind

    public init(rootURL: URL, kind: Kind) {
        self.rootURL = rootURL
        self.kind = kind
    }
}

public struct ManagedContainerSelector: Sendable {
    public let applicationIdentifier: String
    public let appGroupIdentifier: String?

    public init(applicationIdentifier: String, appGroupIdentifier: String?) {
        self.applicationIdentifier = applicationIdentifier
        self.appGroupIdentifier = appGroupIdentifier
    }

    public func select(fileManager: FileManager = .default) throws -> StorageContainer {
        if let appGroupIdentifier,
            let groupURL = fileManager.containerURL(
                forSecurityApplicationGroupIdentifier: appGroupIdentifier
            )
        {
            try fileManager.createDirectory(at: groupURL, withIntermediateDirectories: true)
            return StorageContainer(rootURL: groupURL, kind: .appGroup)
        }
        let support = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent(applicationIdentifier, isDirectory: true)
        try fileManager.createDirectory(at: support, withIntermediateDirectories: true)
        return StorageContainer(rootURL: support, kind: .applicationSupport)
    }
}

public protocol FileRepository: Sendable {
    func importFile(from source: URL, preferredName: String?) async throws -> ManagedFile
    func remove(_ file: ManagedFile) async throws
}

public struct ManagedFile: Hashable, Codable, Sendable {
    public let relativePath: String
    public let displayName: String
    public let byteCount: Int64
    public let sha256: String

    public init(relativePath: String, displayName: String, byteCount: Int64, sha256: String) {
        self.relativePath = relativePath
        self.displayName = displayName
        self.byteCount = byteCount
        self.sha256 = sha256
    }
}

public enum ManagedFileError: Error, Equatable, Sendable {
    case sourceMissing
    case sourceIsDirectory
    case symbolicLinkRejected
    case fileTooLarge(limit: Int64)
    case unsafeRelativePath
    case hashMismatch
}

public actor AtomicFileRepository: FileRepository {
    private let rootURL: URL
    private let maximumBytes: Int64
    private let fileManager: FileManager

    public init(
        rootURL: URL,
        maximumBytes: Int64 = 100 * 1_024 * 1_024,
        fileManager: FileManager = .default
    ) throws {
        self.rootURL = rootURL.standardizedFileURL
        self.maximumBytes = maximumBytes
        self.fileManager = fileManager
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    public func importFile(from source: URL, preferredName: String? = nil) throws -> ManagedFile {
        let values: URLResourceValues
        do {
            values = try source.resourceValues(forKeys: [
                .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey,
            ])
        } catch {
            throw ManagedFileError.sourceMissing
        }
        guard values.isDirectory != true else { throw ManagedFileError.sourceIsDirectory }
        guard values.isSymbolicLink != true else { throw ManagedFileError.symbolicLinkRejected }
        guard values.isRegularFile == true else { throw ManagedFileError.sourceMissing }
        let size = Int64(values.fileSize ?? 0)
        guard size <= maximumBytes else {
            throw ManagedFileError.fileTooLarge(limit: maximumBytes)
        }

        let digest = try FileHash.sha256(of: source)
        let displayName = FilenameSanitizer.sanitize(
            preferredName ?? source.lastPathComponent,
            fallback: "document"
        )
        // The content-addressed path makes deduplication independent of the source filename.
        let relative = "\(digest.prefix(2))/\(digest)"
        let destination = try safeURL(relativePath: relative)
        if fileManager.fileExists(atPath: destination.path) {
            return ManagedFile(
                relativePath: relative,
                displayName: displayName,
                byteCount: size,
                sha256: digest
            )
        }

        let parent = destination.deletingLastPathComponent()
        try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".\(UUID().uuidString).staging")
        do {
            try fileManager.copyItem(at: source, to: staging)
            guard try FileHash.sha256(of: staging) == digest else {
                throw ManagedFileError.hashMismatch
            }
            do {
                try fileManager.moveItem(at: staging, to: destination)
            } catch  where fileManager.fileExists(atPath: destination.path) {
                try? fileManager.removeItem(at: staging)
            }
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
        return ManagedFile(
            relativePath: relative,
            displayName: displayName,
            byteCount: size,
            sha256: digest
        )
    }

    public func remove(_ file: ManagedFile) throws {
        let url = try safeURL(relativePath: file.relativePath)
        if fileManager.fileExists(atPath: url.path) { try fileManager.removeItem(at: url) }
    }

    public func fileURL(for file: ManagedFile) throws -> URL {
        try safeURL(relativePath: file.relativePath)
    }

    private func safeURL(relativePath: String) throws -> URL {
        guard !relativePath.hasPrefix("/"), !relativePath.split(separator: "/").contains("..") else {
            throw ManagedFileError.unsafeRelativePath
        }
        let candidate = rootURL.appendingPathComponent(relativePath).standardizedFileURL
        let prefix = rootURL.path.hasSuffix("/") ? rootURL.path : rootURL.path + "/"
        guard candidate.path.hasPrefix(prefix) else { throw ManagedFileError.unsafeRelativePath }
        return candidate
    }
}

public enum FileHash {
    public static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
