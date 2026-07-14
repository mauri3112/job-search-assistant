@preconcurrency import AppKit
import Foundation
@preconcurrency import PDFKit
import SwiftSoup
@preconcurrency import Vision

public actor LocalDocumentTextExtractor: DocumentTextExtractor {
    private let minimumEmbeddedCharacters: Int
    private let ocrLanguages: [String]

    public init(minimumEmbeddedCharacters: Int = 40, ocrLanguages: [String] = []) {
        self.minimumEmbeddedCharacters = minimumEmbeddedCharacters
        self.ocrLanguages = ocrLanguages
    }

    public func extract(from url: URL, kind: DocumentKind) async throws -> DocumentExtraction {
        switch kind {
        case .pdf:
            return try extractPDF(url)
        case .html:
            return try extractHTML(url)
        case .jpeg, .png, .heic:
            return try extractImage(url)
        }
    }

    private func extractPDF(_ url: URL) throws -> DocumentExtraction {
        guard let document = PDFDocument(url: url) else { throw DocumentError.invalidPDF }
        var pages: [ExtractedPage] = []
        var warnings: [String] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else {
                warnings.append("Page \(index + 1) could not be loaded.")
                continue
            }
            let embedded = normalized(page.string ?? "")
            if embedded.count >= minimumEmbeddedCharacters {
                pages.append(ExtractedPage(pageNumber: index + 1, text: embedded, method: .embeddedText))
                continue
            }
            do {
                let image = page.thumbnail(of: NSSize(width: 2_000, height: 2_800), for: .mediaBox)
                let recognized = try recognize(image)
                pages.append(ExtractedPage(pageNumber: index + 1, text: recognized, method: .visionOCR))
            } catch {
                warnings.append("OCR failed for page \(index + 1).")
                pages.append(ExtractedPage(pageNumber: index + 1, text: embedded, method: .embeddedText))
            }
        }
        return DocumentExtraction(pages: pages, warnings: warnings)
    }

    private func extractHTML(_ url: URL) throws -> DocumentExtraction {
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        let html =
            String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""
        let document = try SwiftSoup.parse(html, url.deletingLastPathComponent().absoluteString)
        try document.select("script,style,noscript,template,svg").remove()
        let text = normalized(try document.text())
        return DocumentExtraction(pages: [ExtractedPage(pageNumber: 1, text: text, method: .html)])
    }

    private func extractImage(_ url: URL) throws -> DocumentExtraction {
        guard let image = NSImage(contentsOf: url) else { throw DocumentError.extractionFailed }
        let text = try recognize(image)
        return DocumentExtraction(pages: [ExtractedPage(pageNumber: 1, text: text, method: .visionOCR)])
    }

    private func recognize(_ image: NSImage) throws -> String {
        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            throw DocumentError.extractionFailed
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        if !ocrLanguages.isEmpty { request.recognitionLanguages = ocrLanguages }
        try VNImageRequestHandler(cgImage: cgImage).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return normalized(lines.joined(separator: "\n"))
    }

    private func normalized(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\r\\n?", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
