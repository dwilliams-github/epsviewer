import SwiftUI
import PDFKit

/// Displays a PDFDocument, scaled to fit the window.
struct PDFKitView: NSViewRepresentable {
    let document: PDFDocument
    /// Changes when the pages are turned, so the view lays them out again.
    var rotation = 0

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.backgroundColor = .underPageBackgroundColor
        view.document = document
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        if view.document !== document {
            view.document = document
        } else if context.coordinator.rotation != rotation {
            view.layoutDocumentView()
            view.autoScales = true
        }
        context.coordinator.rotation = rotation
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var rotation = 0
    }
}
