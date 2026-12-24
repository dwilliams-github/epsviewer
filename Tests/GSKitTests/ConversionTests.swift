import Foundation
import PDFKit
import Testing
@testable import GSKit

@Suite("Converting PostScript to PDF with the embedded Ghostscript")
struct ConversionTests {
    @Test func ghostscriptVersion() {
        #expect(Ghostscript.version.hasPrefix("GPL Ghostscript 10."))
    }

    @Test func epsIsCroppedToItsBoundingBox() throws {
        let result = try PostScriptConverter.pdf(fromFileAt: Fixture.url("simple.eps"))
        let pdf = try #require(PDFDocument(data: result.pdf))
        #expect(pdf.pageCount == 1)
        let size = try #require(pdf.page(at: 0)).bounds(for: .cropBox).size
        #expect(abs(size.width - 100) < 1 && abs(size.height - 50) < 1)
        #expect(result.info.kind == .eps)
    }

    @Test func documentKeepsAllPagesAndPageSize() throws {
        let result = try PostScriptConverter.pdf(fromFileAt: Fixture.url("two-pages.ps"))
        let pdf = try #require(PDFDocument(data: result.pdf))
        #expect(pdf.pageCount == 2)
        let size = try #require(pdf.page(at: 1)).bounds(for: .mediaBox).size
        #expect(size == CGSize(width: 300, height: 200))
    }

    @Test func convertsFromData() throws {
        let data = Data.classicMac([
            "%!PS-Adobe-2.0 EPSF-1.2",
            "%%BoundingBox: 0 0 50 40",
            "%%EndComments",
            "newpath 0 0 moveto 50 40 lineto stroke",
            "showpage",
        ])
        let result = try PostScriptConverter.pdf(from: data)
        let page = try #require(PDFDocument(data: result.pdf)?.page(at: 0))
        let size = page.bounds(for: .cropBox).size
        #expect(abs(size.width - 50) < 1 && abs(size.height - 40) < 1)
    }

    @Test func postScriptErrorsAreReported() throws {
        let error = try #require(throws: GhostscriptError.self) {
            try PostScriptConverter.pdf(fromFileAt: Fixture.url("broken.ps"))
        }
        #expect(error.code < 0)
        #expect(error.log.contains("undefined"))
    }

    /// A valid EPS header followed by random bytes: passes detection, then fails cleanly.
    @Test func garbageAfterAValidHeaderIsAnError() throws {
        let file = Fixture.url("garbage.eps")
        #expect(PostScriptInfo(data: try Data(contentsOf: file))?.kind == .eps)  // detection is fooled
        let error = try #require(throws: GhostscriptError.self) {
            try PostScriptConverter.pdf(fromFileAt: file)
        }
        #expect(error.log.contains("syntaxerror"))
        // Ghostscript is still usable afterwards.
        #expect(try PostScriptConverter.pdf(fromFileAt: Fixture.url("simple.eps")).pdf.isEmpty == false)
    }

    /// A file cut off mid-command (a damaged recovery) shows what was drawn before the end.
    @Test func truncatedFileShowsWhatWasDrawn() throws {
        let result = try PostScriptConverter.pdf(fromFileAt: Fixture.url("truncated.eps"))
        let page = try #require(PDFDocument(data: result.pdf)?.page(at: 0))
        #expect(page.bounds(for: .cropBox).size == CGSize(width: 300, height: 200))
    }

    @Test func truncationIsDetected() throws {
        #expect(PostScriptConverter.looksTruncated(fileAt: Fixture.url("truncated.eps")))
        let result = try PostScriptConverter.pdf(from: try Fixture.data("truncated.eps"), checkingTruncation: true)
        #expect(result.possiblyTruncated)
    }

    @Test(arguments: ["simple.eps", "hires.eps", "two-pages.ps", "broken.ps", "garbage.eps"])
    func completeOrUnrunnableFilesAreNotFlagged(_ name: String) {
        #expect(!PostScriptConverter.looksTruncated(fileAt: Fixture.url(name)))
    }

    @Test func notCheckedUnlessAsked() throws {
        let result = try PostScriptConverter.pdf(from: try Fixture.data("truncated.eps"))
        #expect(!result.possiblyTruncated)
    }

    /// A file that opens a dictionary and never closes it is flagged too.
    @Test func unclosedDictionaryIsDetected() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let file = try folder.file("open-dict.eps", contents: .classicMac([
            "%!PS-Adobe-3.0 EPSF-3.0", "%%BoundingBox: 0 0 100 100", "%%EndComments",
            "10 dict begin", "/x 5 def", "newpath 10 10 moveto 90 90 lineto stroke",
        ]))
        #expect(PostScriptConverter.looksTruncated(fileAt: file))
    }

    @Test func nonPostScriptIsRefusedBeforeGhostscript() throws {
        #expect(throws: PostScriptConverter.ConversionError.self) {
            try PostScriptConverter.pdf(fromFileAt: Fixture.url("not-postscript.txt"))
        }
    }

    /// Ghostscript reads "%d" in an output file name as a page-number pattern.
    @Test func percentSignInOutputName() throws {
        let dir = try TemporaryDirectory()
        defer { dir.remove() }
        let output = dir.url.appendingPathComponent("100% figure %d.pdf")
        try PostScriptConverter.convert(fileAt: Fixture.url("simple.eps"), toPDFAt: output)
        #expect(FileManager.default.fileExists(atPath: output.path))
    }

    @Test func instanceCanBeReused() throws {
        for _ in 0..<3 {
            _ = try PostScriptConverter.pdf(fromFileAt: Fixture.url("simple.eps"))
        }
    }
}
