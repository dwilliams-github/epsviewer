import AppKit
import Foundation
import PDFKit
import Testing
@testable import GSKit

@Suite("Rotating and reordering pages: built into exported PDFs")
struct PageRotationTests {
    @Test(arguments: [(0, 0), (90, 90), (360, 0), (450, 90), (-90, 270), (-180, 180), (100, 90)])
    func normalizes(_ input: Int, _ expected: Int) {
        #expect(PageRotation.normalized(input) == expected)
    }

    // MARK: Building the rotation into a PDF

    @Test func zeroReturnsThePDFUnchanged() throws {
        let pdf = Self.halfBlackPDF()
        #expect(PageRotation.apply(0, toPDF: pdf) == pdf)
        #expect(PageRotation.apply(360, toPDF: pdf) == pdf)
    }

    @Test(arguments: [(90, CGSize(width: 50, height: 100)),
                      (180, CGSize(width: 100, height: 50)),
                      (270, CGSize(width: 50, height: 100))])
    func pageSizeFollowsTheTurn(_ degrees: Int, _ expected: CGSize) throws {
        let rotated = PageRotation.apply(degrees, toPDF: Self.halfBlackPDF())
        let page = try #require(PDFDocument(data: rotated)?.page(at: 0))
        #expect(page.bounds(for: .mediaBox).size == expected)
        #expect(page.bounds(for: .mediaBox).origin == .zero)
        #expect(page.rotation == 0)
        #expect(rotated.range(of: Data("/Rotate".utf8)) == nil)
    }

    /// The test page's left half is black. Turned clockwise, the left edge goes to the top.
    @Test(arguments: [(90, Edge.top), (180, .right), (270, .bottom)])
    func turnsClockwise(_ degrees: Int, _ blackEdge: Edge) throws {
        let rotated = PageRotation.apply(degrees, toPDF: Self.halfBlackPDF())
        let image = try #require(Self.render(rotated))
        let w = image.pixelsWide, h = image.pixelsHigh
        let samples: [Edge: (Int, Int)] = [  // NSBitmapImageRep: y = 0 is the top row
            .top: (w / 2, h / 4), .bottom: (w / 2, 3 * h / 4),
            .left: (w / 4, h / 2), .right: (3 * w / 4, h / 2),
        ]
        for (edge, (x, y)) in samples where edge.isOpposite(of: blackEdge) || edge == blackEdge {
            let brightness = try #require(image.colorAt(x: x, y: y)).brightnessComponent
            #expect(edge == blackEdge ? brightness < 0.1 : brightness > 0.9, "\(edge) at \(degrees)°")
        }
    }

    @Test func existingRotateEntryIsAddedTo() throws {
        // A page already flagged /Rotate 90, turned a further 90°, ends up upside down at the original size.
        let flagged = try #require(PDFDocument(data: Self.halfBlackPDF()))
        try #require(flagged.page(at: 0)).rotation = 90
        let data = try #require(flagged.dataRepresentation())
        let page = try #require(PDFDocument(data: PageRotation.apply(90, toPDF: data))?.page(at: 0))
        #expect(page.bounds(for: .mediaBox).size == CGSize(width: 100, height: 50))
        #expect(page.rotation == 0)
    }

    @Test func ghostscriptOutputKeepsAllPages() throws {
        let result = try PostScriptConverter.pdf(fromFileAt: Fixture.url("two-pages.ps"))
        let rotated = try #require(PDFDocument(data: PageRotation.apply(90, toPDF: result.pdf)))
        #expect(rotated.pageCount == 2)
        #expect(try #require(rotated.page(at: 1)).bounds(for: .mediaBox).size == CGSize(width: 200, height: 300))
    }

    @Test func textStaysText() throws {
        let postScript = Data.classicMac([
            "%!PS-Adobe-2.0", "<< /PageSize [300 200] >> setpagedevice",
            "/Helvetica findfont 24 scalefont setfont 20 80 moveto (Asymmetry) show showpage",
        ])
        let result = try PostScriptConverter.pdf(from: postScript)
        let rotated = try #require(PDFDocument(data: PageRotation.apply(90, toPDF: result.pdf)))
        #expect(try #require(rotated.page(at: 0)).string?.contains("Asymmetry") == true)
    }

    // MARK: Page order

    @Test func reversesPageOrder() throws {
        let pdf = Self.pages([CGSize(width: 100, height: 50), CGSize(width: 30, height: 60), CGSize(width: 70, height: 70)])
        let reversed = try #require(PDFDocument(data: PageRotation.apply(0, reversingPages: true, toPDF: pdf)))
        let sizes = (0..<reversed.pageCount).compactMap { reversed.page(at: $0)?.bounds(for: .mediaBox).size }
        #expect(sizes == [CGSize(width: 70, height: 70), CGSize(width: 30, height: 60), CGSize(width: 100, height: 50)])
    }

    @Test func reversesAndTurnsTogether() throws {
        let pdf = Self.pages([CGSize(width: 100, height: 50), CGSize(width: 30, height: 60)])
        let result = try #require(PDFDocument(data: PageRotation.apply(90, reversingPages: true, toPDF: pdf)))
        let sizes = (0..<result.pageCount).compactMap { result.page(at: $0)?.bounds(for: .mediaBox).size }
        #expect(sizes == [CGSize(width: 60, height: 30), CGSize(width: 50, height: 100)])
    }

    @Test func singlePageReversedIsTheSamePage() throws {
        let result = try #require(PDFDocument(data: PageRotation.apply(0, reversingPages: true, toPDF: Self.halfBlackPDF())))
        #expect(result.pageCount == 1)
        #expect(try #require(result.page(at: 0)).bounds(for: .mediaBox).size == CGSize(width: 100, height: 50))
    }

    // MARK: Helpers

    /// Blank pages of the given sizes, to tell them apart after reordering.
    static func pages(_ sizes: [CGSize]) -> Data {
        let data = NSMutableData()
        let context = CGContext(consumer: CGDataConsumer(data: data as CFMutableData)!, mediaBox: nil, nil)!
        for size in sizes {
            var box = CGRect(origin: .zero, size: size)
            context.beginPage(mediaBox: &box)
            context.endPage()
        }
        context.closePDF()
        return data as Data
    }

    enum Edge {
        case top, bottom, left, right
        func isOpposite(of other: Edge) -> Bool {
            switch (self, other) {
            case (.top, .bottom), (.bottom, .top), (.left, .right), (.right, .left): return true
            default: return false
            }
        }
    }

    /// A 100 × 50 pt page whose box starts away from the origin, left half black, right half white.
    static func halfBlackPDF() -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 10, y: 20, width: 100, height: 50)
        let context = CGContext(consumer: CGDataConsumer(data: data as CFMutableData)!, mediaBox: &box, nil)!
        context.beginPage(mediaBox: &box)
        context.setFillColor(CGColor.white)
        context.fill(box)
        context.setFillColor(CGColor.black)
        context.fill(CGRect(x: 10, y: 20, width: 50, height: 50))
        context.endPage()
        context.closePDF()
        return data as Data
    }

    static func render(_ pdf: Data) -> NSBitmapImageRep? {
        guard let page = PDFDocument(data: pdf)?.page(at: 0) else { return nil }
        let size = page.bounds(for: .mediaBox).size
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        page.draw(with: .mediaBox, to: context.cgContext)
        context.flushGraphics()
        return rep
    }
}
