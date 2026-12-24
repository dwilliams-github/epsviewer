import AppKit
import PDFKit
import QuickLookThumbnailing
import GSKit

/// Finder thumbnails: render the first page, turned as the user saved it in the viewer,
/// scaled to fit the requested size.
final class ThumbnailProvider: QLThumbnailProvider {
    override func provideThumbnail(for request: QLFileThumbnailRequest,
                                   _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        let page: PDFPage
        do {
            let result = try PostScriptConverter.pdf(fromFileAt: request.fileURL)
            let pdf = PageRotation.apply(PageRotation.read(from: request.fileURL), toPDF: result.pdf)
            guard let first = PDFDocument(data: pdf)?.page(at: 0) else {
                handler(nil, PostScriptConverter.ConversionError.noOutput(log: result.log))
                return
            }
            page = first
        } catch {
            handler(nil, error)
            return
        }

        let bounds = page.bounds(for: .cropBox)
        guard bounds.width > 0, bounds.height > 0 else {
            handler(nil, PostScriptConverter.ConversionError.noOutput(log: ""))
            return
        }
        let maximum = request.maximumSize
        let scale = min(maximum.width / bounds.width, maximum.height / bounds.height)
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())

        let reply = QLThumbnailReply(contextSize: size, drawing: { context in
            // EPS figures are usually transparent; draw them on white like paper.
            context.setFillColor(CGColor.white)
            context.fill(CGRect(origin: .zero, size: size))
            context.scaleBy(x: scale, y: scale)
            page.draw(with: .cropBox, to: context)
            return true
        })
        handler(reply, nil)
    }
}
