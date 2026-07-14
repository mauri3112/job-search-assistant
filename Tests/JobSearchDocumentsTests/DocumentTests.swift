import AppKit
import CoreText
import Foundation
import PDFKit
import XCTest

@testable import JobSearchDocuments

final class DocumentTests: XCTestCase {
    func testHTMLValidationAndTextExtractionPreserveProvenance() async throws {
        let url = temporaryURL(extension: "html")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(
            "<!doctype html><html><script>secret()</script><body><h1>Senior Engineer</h1><p>Build safe systems.</p></body></html>"
                .utf8
        ).write(to: url)

        let validated = try await LocalDocumentLibrary().validate(url: url)
        XCTAssertEqual(validated.kind, .html)
        let extraction = try await LocalDocumentTextExtractor().extract(from: url, kind: .html)
        XCTAssertEqual(extraction.pages.count, 1)
        XCTAssertEqual(extraction.pages[0].pageNumber, 1)
        XCTAssertEqual(extraction.pages[0].method, .html)
        XCTAssertTrue(extraction.pages[0].text.contains("Senior Engineer"))
        XCTAssertFalse(extraction.pages[0].text.contains("secret"))
    }

    func testValidatorRejectsExtensionSignatureMismatch() async throws {
        let url = temporaryURL(extension: "pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("not a PDF".utf8).write(to: url)
        do {
            _ = try await LocalDocumentLibrary().validate(url: url)
            XCTFail("Expected signature validation")
        } catch {
            XCTAssertEqual(error as? DocumentError, .invalidSignature)
        }
    }

    func testPDFExtractionUsesEmbeddedTextWhenAvailable() async throws {
        let url = temporaryURL(extension: "pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try makeTextPDF(
            at: url, text: "Swift platform engineer with extensive distributed systems experience and leadership.")

        let extraction = try await LocalDocumentTextExtractor(minimumEmbeddedCharacters: 20)
            .extract(from: url, kind: .pdf)
        XCTAssertEqual(extraction.pages.count, 1)
        XCTAssertEqual(extraction.pages[0].pageNumber, 1)
        XCTAssertEqual(extraction.pages[0].method, .embeddedText)
        XCTAssertTrue(extraction.combinedText.contains("Swift platform engineer"))
    }

    func testPreviewSanitizesHTMLAndDisablesJavaScript() throws {
        let url = temporaryURL(extension: "html")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("<html><body>Hello<script>alert(1)</script></body></html>".utf8).write(to: url)
        let payload = try DocumentPreviewLoader().load(url: url, kind: .html)
        guard case let .html(preview) = payload else { return XCTFail("Expected HTML preview") }
        XCTAssertFalse(preview.javaScriptEnabled)
        XCTAssertFalse(preview.html.contains("alert"))
        XCTAssertTrue(preview.html.contains("Hello"))
    }

    private func temporaryURL(extension pathExtension: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(pathExtension)
    }

    private func makeTextPDF(at url: URL, text: String) throws {
        let data = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data),
            let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        context.beginPDFPage(nil)
        let attributed = NSAttributedString(
            string: text,
            attributes: [.font: NSFont.systemFont(ofSize: 14)]
        )
        let line = CTLineCreateWithAttributedString(attributed)
        context.textPosition = CGPoint(x: 50, y: 700)
        CTLineDraw(line, context)
        context.endPDFPage()
        context.closePDF()
        try (data as Data).write(to: url)
    }
}
