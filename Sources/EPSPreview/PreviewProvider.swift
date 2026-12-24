import Foundation
import PDFKit
import QuickLookUI
import UniformTypeIdentifiers
import GSKit

/// Quick Look (space bar) preview: render the file to PDF, turned as the user saved it
/// in the viewer, and hand that to Quick Look.
final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let result = try PostScriptConverter.pdf(fromFileAt: request.fileURL)
        let pdf = PageRotation.apply(PageRotation.read(from: request.fileURL), toPDF: result.pdf)

        var size = CGSize(width: 612, height: 792)
        if let page = PDFDocument(data: pdf)?.page(at: 0) {
            size = page.bounds(for: .cropBox).size
        }

        let reply = QLPreviewReply(dataOfContentType: .pdf, contentSize: size) { _ in pdf }
        reply.title = result.info.title ?? request.fileURL.lastPathComponent
        return reply
    }
}
