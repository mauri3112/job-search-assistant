import Foundation
@preconcurrency import PDFKit
@preconcurrency import WebKit

public protocol HTMLToPDFRenderer: Sendable {
    @MainActor
    func render(html: String, baseURL: URL?, to outputURL: URL) async throws
}

public enum HTMLRenderError: Error, Equatable, Sendable {
    case navigationFailed
    case emptyPDF
    case renderInProgress
}

@MainActor
public final class WebKitHTMLToPDFRenderer: NSObject, HTMLToPDFRenderer, WKNavigationDelegate {
    private var navigationContinuation: CheckedContinuation<Void, Error>?
    private var isRendering = false

    public override init() {}

    public func render(html: String, baseURL: URL?, to outputURL: URL) async throws {
        guard !isRendering else { throw HTMLRenderError.renderInProgress }
        isRendering = true
        defer { isRendering = false }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: .init(x: 0, y: 0, width: 595, height: 842), configuration: configuration)
        webView.navigationDelegate = self
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            navigationContinuation = continuation
            webView.loadHTMLString(html, baseURL: baseURL)
        }
        let pdfConfiguration = WKPDFConfiguration()
        let data = try await webView.pdf(configuration: pdfConfiguration)
        guard let document = PDFDocument(data: data), document.pageCount > 0 else {
            throw HTMLRenderError.emptyPDF
        }
        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: outputURL, options: [.atomic])
        webView.navigationDelegate = nil
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        navigationContinuation?.resume()
        navigationContinuation = nil
    }

    public func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation!,
        withError error: any Error
    ) {
        navigationContinuation?.resume(throwing: error)
        navigationContinuation = nil
    }

    public func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: any Error
    ) {
        navigationContinuation?.resume(throwing: error)
        navigationContinuation = nil
    }
}

public struct ApplicationLetterTemplate: Sendable {
    public init() {}

    public func html(title: String, body: String) -> String {
        """
        <!doctype html>
        <html><head><meta charset="utf-8"><style>
        @page { size: A4; margin: 22mm 20mm; }
        body { font: 11pt -apple-system, sans-serif; color: #171717; line-height: 1.48; }
        h1 { font-size: 17pt; margin: 0 0 18pt; }
        p { margin: 0 0 10pt; }
        </style></head><body><h1>\(escape(title))</h1><p>\(escape(body).replacingOccurrences(of: "\n", with: "</p><p>"))</p></body></html>
        """
    }

    private func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
}
