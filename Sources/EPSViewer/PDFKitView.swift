import SwiftUI
import PDFKit

/// Displays a PDFDocument, scaled to fit the window.
struct PDFKitView: NSViewRepresentable {
    let document: PDFDocument
    /// Changes when the pages are turned, so the view lays them out again.
    var rotation = 0
    /// Changes when the page order is reversed, so the view lays the pages out again from the top.
    var reversed = false
    /// The figure as PDF, as shown (turned), for Edit > Copy.
    var figure: () -> Data?

    func makeNSView(context: Context) -> FigureView {
        let view = FigureView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.backgroundColor = .underPageBackgroundColor
        view.document = document
        view.figure = figure
        return view
    }

    func updateNSView(_ view: FigureView, context: Context) {
        view.figure = figure
        if view.document !== document {
            view.document = document
        } else if context.coordinator.rotation != rotation {
            view.layoutDocumentView()
            view.autoScales = true
        } else if context.coordinator.reversed != reversed {
            view.layoutDocumentView()
            if let first = document.page(at: 0) { view.go(to: first) }
        }
        context.coordinator.rotation = rotation
        context.coordinator.reversed = reversed
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var rotation = 0
        var reversed = false
    }
}

/// A PDFView whose Copy puts the whole figure on the clipboard, unless text is selected.
final class FigureView: PDFView {
    var figure: () -> Data? = { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Make Edit > Copy reach this view without clicking it first.
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window, window.firstResponder === window else { return }
            window.makeFirstResponder(self)
        }
    }

    override func copy(_ sender: Any?) {
        if let selection = currentSelection, !(selection.string ?? "").isEmpty {
            super.copy(sender)
            return
        }
        guard let pdf = figure() else { return }
        Clipboard.put(figure: pdf)
    }

    /// Copy is available whenever a figure is shown, not only when text is selected.
    /// PDFView validates its menu items privately, so other items go to its implementation.
    @objc func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(copy(_:)) { return document != nil }
        let selector = #selector(NSMenuItemValidation.validateMenuItem(_:))
        guard let inherited = class_getMethodImplementation(PDFView.self, selector),
              PDFView.instancesRespond(to: selector) else { return true }
        typealias Validate = @convention(c) (AnyObject, Selector, NSMenuItem) -> Bool
        return unsafeBitCast(inherited, to: Validate.self)(self, selector, item)
    }
}

enum Clipboard {
    /// Puts a figure on the general pasteboard as PDF (vector, for Keynote, Pages, Word
    /// and the like), plus a PNG of the first page for apps that only take images.
    static func put(figure pdf: Data) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.declareTypes([.pdf, .png], owner: nil)
        pasteboard.setData(pdf, forType: .pdf)
        if let png = png(ofFirstPageOf: pdf) {
            pasteboard.setData(png, forType: .png)
        }
    }

    /// The first page at 300 dpi on white (EPS figures are usually transparent).
    static func png(ofFirstPageOf pdf: Data, dpi: CGFloat = 300) -> Data? {
        guard let page = PDFDocument(data: pdf)?.page(at: 0) else { return nil }
        let bounds = page.bounds(for: .cropBox)
        let scale = dpi / 72
        let width = Int((bounds.width * scale).rounded()), height = Int((bounds.height * scale).rounded())
        guard width > 0, height > 0, width * height <= 100_000_000,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        rep.size = bounds.size  // keeps the physical size: 72 pt per inch
        let cg = context.cgContext
        cg.setFillColor(CGColor.white)
        cg.fill(CGRect(x: 0, y: 0, width: width, height: height))
        cg.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: cg)
        context.flushGraphics()
        return rep.representation(using: .png, properties: [:])
    }
}
