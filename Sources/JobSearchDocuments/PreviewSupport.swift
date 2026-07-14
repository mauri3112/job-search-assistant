import Foundation
import JobSearchPlatform

public enum DocumentPreviewPayload: Equatable, Sendable {
    case pdf(data: Data)
    case html(SanitizedHTMLPreview)
    case image(data: Data, kind: DocumentKind)
}
public struct SanitizedHTMLPreview: Equatable, Sendable {
    public let html: String
    public let baseURL: URL?
    public let javaScriptEnabled: Bool

    public init(html: String, baseURL: URL? = nil) {
        self.html = html
        self.baseURL = baseURL
        javaScriptEnabled = false
    }
}

public struct DocumentPreviewLoader: Sendable {
    private let sanitizer: HTMLSanitizer

    public init(sanitizer: HTMLSanitizer = HTMLSanitizer()) {
        self.sanitizer = sanitizer
    }

    public func load(url: URL, kind: DocumentKind) throws -> DocumentPreviewPayload {
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        switch kind {
        case .pdf:
            return .pdf(data: data)
        case .html:
            let raw = String(data: data, encoding: .utf8) ?? ""
            return .html(
                SanitizedHTMLPreview(
                    html: try sanitizer.sanitize(raw, baseURL: url.deletingLastPathComponent()),
                    baseURL: url.deletingLastPathComponent()
                ))
        case .jpeg, .png, .heic:
            return .image(data: data, kind: kind)
        }
    }
}
