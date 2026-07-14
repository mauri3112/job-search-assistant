import Foundation
import UniformTypeIdentifiers

public actor LocalDocumentLibrary: DocumentLibraryService {
    private let maximumBytes: Int64

    public init(maximumBytes: Int64 = 100 * 1_024 * 1_024) {
        self.maximumBytes = maximumBytes
    }

    public func validate(url: URL) throws -> ValidatedDocument {
        let values = try url.resourceValues(forKeys: [
            .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentTypeKey,
        ])
        guard values.isSymbolicLink != true else { throw DocumentError.symbolicLinkRejected }
        guard values.isRegularFile == true else { throw DocumentError.notARegularFile }
        let bytes = Int64(values.fileSize ?? 0)
        guard bytes <= maximumBytes else { throw DocumentError.tooLarge(limit: maximumBytes) }

        let kind = try inferKind(contentType: values.contentType, extension: url.pathExtension)
        let prefix = try readPrefix(url, count: 32)
        guard signatureMatches(kind: kind, prefix: prefix) else { throw DocumentError.invalidSignature }
        return ValidatedDocument(url: url, kind: kind, byteCount: bytes)
    }

    private func inferKind(contentType: UTType?, extension pathExtension: String) throws -> DocumentKind {
        let type = contentType ?? UTType(filenameExtension: pathExtension)
        if type?.conforms(to: .pdf) == true { return .pdf }
        if type?.conforms(to: .html) == true { return .html }
        if type?.conforms(to: .jpeg) == true { return .jpeg }
        if type?.conforms(to: .png) == true { return .png }
        if type?.conforms(to: .heic) == true || type?.conforms(to: .heif) == true { return .heic }
        throw DocumentError.unsupportedType
    }

    private func readPrefix(_ url: URL, count: Int) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try handle.read(upToCount: count) ?? Data()
    }

    private func signatureMatches(kind: DocumentKind, prefix: Data) -> Bool {
        let bytes = [UInt8](prefix)
        switch kind {
        case .pdf:
            return bytes.starts(with: Array("%PDF-".utf8))
        case .png:
            return bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        case .jpeg:
            return bytes.starts(with: [0xFF, 0xD8, 0xFF])
        case .heic:
            guard bytes.count >= 12 else { return false }
            let brand = String(decoding: bytes[8..<12], as: UTF8.self)
            return ["heic", "heix", "hevc", "hevx", "mif1", "msf1"].contains(brand)
        case .html:
            let sample = String(decoding: bytes, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            return sample.hasPrefix("<!doctype html")
                || sample.hasPrefix("<html")
                || sample.hasPrefix("<head")
                || sample.hasPrefix("<body")
                || sample.hasPrefix("<!--")
        }
    }
}
