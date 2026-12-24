import AppKit
import Foundation
import PDFKit
import Testing
import GSKit
@testable import EPS_Viewer

@Suite("Viewer: export name")
struct ExportNameTests {
    @Test(arguments: [
        ("/x/figure.eps", "figure"),
        ("/x/talk.PS", "talk"),
        ("/x/plot EPS", "plot EPS"),
        ("/x/likelihood.eps-mt", "likelihood.eps-mt"),
        ("/x/temp", "temp"),
    ])
    func name(_ path: String, _ expected: String) {
        #expect(DocumentView.exportName(for: URL(fileURLWithPath: path), title: nil) == expected)
    }

    @Test func withoutAFileTheTitleIsUsed() {
        #expect(DocumentView.exportName(for: nil, title: "Simple figure") == "Simple figure")
        #expect(DocumentView.exportName(for: nil, title: nil) == "Untitled")
    }
}

@Suite("Viewer: window size for a page")
struct WindowFittingTests {
    let screen = CGSize(width: 1400, height: 800)
    var padding: CGFloat { WindowFitting.pagePadding }
    var minimum: CGSize { WindowFitting.minimumContentSize }

    @Test func actualSizeWhenItFits() {
        let size = WindowFitting.contentSize(forPage: CGSize(width: 600, height: 400), available: screen)
        #expect(size == CGSize(width: 600 + padding, height: 400 + padding))
    }

    @Test func scaledDownInProportionWhenTooBig() {
        let size = WindowFitting.contentSize(forPage: CGSize(width: 1200, height: 1600), available: screen)
        #expect(size.height == screen.height)
        let ratio = (1200 + padding) / (1600 + padding)
        #expect(abs(size.width / size.height - ratio) < 0.01)
    }

    @Test func smallPageGrowsInProportionToTheMinimumWidth() {
        let size = WindowFitting.contentSize(forPage: CGSize(width: 300, height: 200), available: screen)
        #expect(size.width == minimum.width)
        let ratio = (300 + padding) / (200 + padding)
        #expect(abs(size.width / size.height - ratio) < 0.01)
    }

    @Test func tallThinPageKeepsTheMinimumWidthWithinTheScreen() {
        let size = WindowFitting.contentSize(forPage: CGSize(width: 50, height: 2000), available: screen)
        #expect(size.width == minimum.width)
        #expect(size.height <= screen.height)
    }

    @Test func neverBelowTheMinimum() {
        let size = WindowFitting.contentSize(forPage: CGSize(width: 10, height: 10), available: screen)
        #expect(size.width >= minimum.width && size.height >= minimum.height)
    }
}

@Suite("Viewer: Copy")
struct ClipboardTests {
    @Test func pngIsTheFirstPageAt300DPIOnWhite() throws {
        let pdf = try PostScriptConverter.pdf(fromFileAt: Fixture.url("simple.eps")).pdf  // 100 × 50 pt
        let png = try #require(Clipboard.png(ofFirstPageOf: pdf))
        let image = try #require(NSBitmapImageRep(data: png))
        #expect(image.pixelsWide == 417 && image.pixelsHigh == 208)  // 100 × 50 pt at 300/72
        #expect(image.size == CGSize(width: 100, height: 50))         // keeps the physical size
        let corner = try #require(image.colorAt(x: 0, y: 0))
        #expect(corner.alphaComponent == 1 && corner.brightnessComponent > 0.99)
    }

    @Test func copyPutsPDFAndPNGOnThePasteboard() throws {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("EPSViewerTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let pdf = try PostScriptConverter.pdf(fromFileAt: Fixture.url("two-pages.ps")).pdf
        Clipboard.put(figure: pdf, on: pasteboard)
        #expect(pasteboard.data(forType: .pdf) == pdf)
        #expect(pasteboard.data(forType: .png) != nil)
        #expect(PDFDocument(data: try #require(pasteboard.data(forType: .pdf)))?.pageCount == 2)
    }
}

@Suite("Help: the bundled guide")
struct HelpDocumentTests {
    @Test func parsesBlocks() {
        let blocks = HelpDocument.parse("""
            # Title

            ## Section
            A paragraph that
            continues here with `code`.

            - first item
              continued
            - second item
            ### Sub
            """)
        let kinds = blocks.map { block -> String in
            switch block.kind {
            case .heading(let level): return "h\(level)"
            case .paragraph: return "p"
            case .listItem: return "li"
            }
        }
        #expect(kinds == ["h1", "h2", "p", "li", "li", "h3"])
        #expect(String(blocks[2].text.characters) == "A paragraph that continues here with code.")
        #expect(String(blocks[3].text.characters) == "first item continued")
        let code = blocks[2].text.runs.contains { $0.inlinePresentationIntent?.contains(.code) == true }
        #expect(code)
    }

    @Test func bundledGuideLoads() throws {
        let blocks = HelpDocument.load()
        #expect(String(try #require(blocks.first).text.characters) == "EPS Viewer Help")
        #expect(blocks.count > 40)
        let headings = blocks.compactMap { block -> String? in
            if case .heading(2) = block.kind { return String(block.text.characters) }
            return nil
        }
        #expect(headings.contains("Using the viewer"))
        #expect(headings.contains("Troubleshooting"))
    }
}

@Suite("Rendering through the sandboxed service")
struct RenderServiceTests {
    @Test func roundTrip() async throws {
        let output = try await RenderService.pdf(from: try Fixture.data("simple.eps"))
        #expect(PDFDocument(data: output.pdf)?.pageCount == 1)
        #expect(!output.possiblyTruncated)
    }

    @Test func truncationReachesTheApp() async throws {
        let output = try await RenderService.pdf(from: try Fixture.data("truncated.eps"))
        #expect(output.possiblyTruncated)
    }

    @Test func postScriptErrorsComeBackWithTheLog() async throws {
        let error = try await #require(throws: RenderService.RenderError.self) {
            try await RenderService.pdf(from: try Fixture.data("broken.ps"))
        }
        #expect(error.log.contains("undefined"))
    }
}
