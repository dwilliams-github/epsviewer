import Foundation
import PDFKit
import QuickLookUI
import UniformTypeIdentifiers
import GSKit

/// Quick Look (space bar) preview: render the file to PDF and hand that to Quick Look.
final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let result = try PostScriptConverter.pdf(fromFileAt: request.fileURL)

        var size = CGSize(width: 612, height: 792)
        if let page = PDFDocument(data: result.pdf)?.page(at: 0) {
            size = page.bounds(for: .cropBox).size
        }

        let reply = QLPreviewReply(dataOfContentType: .pdf, contentSize: size) { _ in result.pdf }
        reply.title = result.info.title ?? request.fileURL.lastPathComponent
        return reply
    }
}
