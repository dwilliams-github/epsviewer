import AppKit
import Foundation
import PDFKit
import Testing
@testable import GSKit

@Suite("Rotating pages: saved with the file, built into exported PDFs")
struct PageRotationTests {
    @Test(arguments: [(0, 0), (90, 90), (360, 0), (450, 90), (-90, 270), (-180, 180), (100, 90)])
    func normalizes(_ input: Int, _ expected: Int) {
        #expect(PageRotation.normalized(input) == expected)
    }

    // MARK: Attribute

    @Test func attributeRoundTripLeavesContentsAndDateAlone() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let contents = try Fixture.data("simple.eps")
        let file = try folder.file("figure EPS", contents: contents)
        let date = Date(timeIntervalSince1970: 760_000_000)  // 1994
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)

        #expect(PageRotation.read(from: file) == 0)
        try PageRotation.write(-90, to: file)
        #expect(PageRotation.read(from: file) == 270)
        try PageRotation.write(90, to: file)
        #expect(PageRotation.read(from: file) == 90)

        #expect(try Data(contentsOf: file) == contents)
        let modified = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
        #expect(modified == date)

        try PageRotation.write(0, to: file)
        #expect(PageRotation.read(from: file) == 0)
        try PageRotation.write(0, to: file)  // removing twice is fine
    }

    @Test func writingToAMissingFileThrows() {
        let missing = URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)")
        #expect(throws: CocoaError.self) { try PageRotation.write(90, to: missing) }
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

    // MARK: Helpers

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
