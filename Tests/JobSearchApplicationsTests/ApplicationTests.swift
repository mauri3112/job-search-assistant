import AppKit
import Foundation
import PDFKit
import XCTest

@testable import JobSearchApplications

final class ApplicationTests: XCTestCase {
    func testOrderedPDFMergerPreservesInputAndPageOrderCounts() async throws {
        let folder = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = folder.appendingPathComponent("one.pdf")
        let second = folder.appendingPathComponent("two.pdf")
        let output = folder.appendingPathComponent("merged.pdf")
        try makePDF(at: first, pageCount: 1)
        try makePDF(at: second, pageCount: 2)
        let firstBefore = try Data(contentsOf: first)

        let result = try await OrderedPDFMerger().merge([first, second], to: output)
        XCTAssertEqual(result.sourcePageCounts, [1, 2])
        XCTAssertEqual(result.outputPageCount, 3)
        XCTAssertEqual(PDFDocument(url: output)?.pageCount, 3)
        XCTAssertEqual(try Data(contentsOf: first), firstBefore)
    }

    func testPackageBuilderCreatesUniqueFoldersAndBothOutputs() async throws {
        let folder = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let cv = folder.appendingPathComponent("cv.pdf")
        let certificate = folder.appendingPathComponent("certificate.pdf")
        try makePDF(at: cv, pageCount: 1)
        try makePDF(at: certificate, pageCount: 2)
        let request = ApplicationPackageRequest(
            company: "Example/Corp",
            role: "Platform Engineer",
            outputParent: folder,
            documents: [
                ApplicationDocument(role: .curriculumVitae, sourceURL: cv, outputFilename: "01 CV.pdf"),
                ApplicationDocument(role: .certificate, sourceURL: certificate, outputFilename: "02 Certificate.pdf"),
            ],
            outputMode: .individualAndMerged
        )
        let builder = AtomicApplicationPackageBuilder()
        let first = try await builder.build(request)
        let second = try await builder.build(request)

        XCTAssertNotEqual(first.folderURL, second.folderURL)
        XCTAssertEqual(first.files.map(\.lastPathComponent), ["01 CV.pdf", "02 Certificate.pdf"])
        XCTAssertEqual(PDFDocument(url: try XCTUnwrap(first.mergedPDF))?.pageCount, 3)
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.folderURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.folderURL.path))
    }

    func testPreparationRejectsDuplicateCaseInsensitiveFilenames() async {
        let request = ApplicationPackageRequest(
            company: "Company",
            role: "Role",
            outputParent: URL(fileURLWithPath: "/tmp"),
            documents: [
                ApplicationDocument(
                    role: .curriculumVitae, sourceURL: URL(fileURLWithPath: "/tmp/a.pdf"), outputFilename: "CV.pdf"),
                ApplicationDocument(
                    role: .certificate, sourceURL: URL(fileURLWithPath: "/tmp/b.pdf"), outputFilename: "cv.PDF"),
            ],
            outputMode: .merged
        )
        do {
            try await DefaultApplicationPreparationService().validate(request)
            XCTFail("Expected duplicate validation")
        } catch {
            XCTAssertEqual(error as? ApplicationPackageError, .duplicateFilename("cv.PDF"))
        }
    }

    func testMergerDoesNotOverwriteExistingOutput() async throws {
        let folder = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("source.pdf")
        let output = folder.appendingPathComponent("existing.pdf")
        try makePDF(at: source, pageCount: 1)
        try Data("existing".utf8).write(to: output)
        do {
            _ = try await OrderedPDFMerger().merge([source], to: output)
            XCTFail("Expected overwrite protection")
        } catch {
            XCTAssertEqual(error as? ApplicationPackageError, .outputAlreadyExists)
        }
        XCTAssertEqual(try Data(contentsOf: output), Data("existing".utf8))
    }

    func testLetterTemplateEscapesUntrustedValues() {
        let html = ApplicationLetterTemplate().html(title: "A < B", body: "Hello & goodbye\nSecond line")
        XCTAssertTrue(html.contains("A &lt; B"))
        XCTAssertTrue(html.contains("Hello &amp; goodbye</p><p>Second line"))
        XCTAssertFalse(html.contains("A < B"))
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makePDF(at url: URL, pageCount: Int) throws {
        let document = PDFDocument()
        for index in 0..<pageCount {
            let image = NSImage(size: NSSize(width: 100, height: 100))
            image.lockFocus()
            NSColor.white.setFill()
            NSRect(x: 0, y: 0, width: 100, height: 100).fill()
            NSString(string: "Page \(index + 1)").draw(at: NSPoint(x: 10, y: 45))
            image.unlockFocus()
            document.insert(try XCTUnwrap(PDFPage(image: image)), at: index)
        }
        guard document.write(to: url) else { throw CocoaError(.fileWriteUnknown) }
    }
}
