import Foundation
import Testing
@testable import GSKit

@Suite("Identifying PostScript and reading its header")
struct PostScriptInfoTests {
    @Test func readsEPSHeaderComments() throws {
        let info = try #require(PostScriptInfo(contentsOf: Fixture.url("simple.eps")))
        #expect(info.kind == .eps)
        #expect(info.version == "%!PS-Adobe-3.0 EPSF-3.0")
        #expect(info.title == "Simple figure")   // parentheses stripped
        #expect(info.creator == "EPS Viewer tests")
        #expect(info.creationDate == "Thu Apr 14 1994")
        #expect(info.author == "Tester")
        #expect(info.pages == 1)
        #expect(info.boundingBox == CGRect(x: 10, y: 20, width: 100, height: 50))
        #expect(!info.hasBinaryHeader)
    }

    @Test func hiResBoundingBoxWins() throws {
        let info = try #require(PostScriptInfo(contentsOf: Fixture.url("hires.eps")))
        #expect(info.boundingBox == CGRect(x: 0, y: 0, width: 100.5, height: 50.25))
    }

    @Test func documentWithDeferredHeaderValues() throws {
        let info = try #require(PostScriptInfo(contentsOf: Fixture.url("two-pages.ps")))
        #expect(info.kind == .postScript)
        #expect(info.title == "Two pages")
        #expect(info.boundingBox == nil)   // "(atend)": the trailer is not read
        #expect(info.pages == nil)
    }

    @Test func classicMacLineEndingsAndMacRoman() throws {
        let data = Data.classicMac([
            "%!PS-Adobe-2.0 EPSF-1.2",
            "%%Title: Café figure",
            "%%Creator: MathType",
            "%%BoundingBox: 0 0 326 35",
            "%%EndComments",
            "showpage",
        ])
        let info = try #require(PostScriptInfo(data: data))
        #expect(info.kind == .eps)
        #expect(info.title == "Café figure")
        #expect(info.creator == "MathType")
        #expect(info.boundingBox?.size == CGSize(width: 326, height: 35))
    }

    @Test func dosBinaryHeader() throws {
        let postScript = try Fixture.data("simple.eps")
        // 30-byte DOS EPS header: magic, PostScript offset and length, no WMF/TIFF preview, checksum.
        var header = Data([0xC5, 0xD0, 0xD3, 0xC6])
        func le32(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) } }
        header += le32(30) + le32(postScript.count) + le32(0) + le32(0) + le32(0) + le32(0)
        header += Data([0xFF, 0xFF])
        let info = try #require(PostScriptInfo(data: header + postScript))
        #expect(info.kind == .eps)
        #expect(info.hasBinaryHeader)
        #expect(info.title == "Simple figure")
    }

    @Test func headerStopsAtFirstCodeLine() throws {
        let data = Data("%!PS-Adobe-3.0 EPSF-3.0\n%%BoundingBox: 0 0 10 10\nnewpath\n%%Title: (too late)\n".utf8)
        let info = try #require(PostScriptInfo(data: data))
        #expect(info.title == nil)
    }

    @Test func rejectsNonPostScript() throws {
        #expect(PostScriptInfo(contentsOf: Fixture.url("not-postscript.txt")) == nil)
        #expect(PostScriptInfo(data: Data()) == nil)
        #expect(PostScriptInfo(data: Data("%PDF-1.4\n".utf8)) == nil)
    }

    @Test func ignoresMalformedBoundingBox() throws {
        let data = Data("%!PS-Adobe-3.0 EPSF-3.0\n%%BoundingBox: ? ? ? ?\n%%EndComments\n".utf8)
        let info = try #require(PostScriptInfo(data: data))
        #expect(info.boundingBox == nil)
    }
}
