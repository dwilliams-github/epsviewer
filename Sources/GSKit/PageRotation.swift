import CoreGraphics
import Foundation

/// A viewing rotation, kept with the file as an extended attribute so the file's
/// contents never change.
///
/// Old plotting packages often drew landscape figures sideways on a portrait page and left
/// it to the reader to turn the paper. The viewer lets the user turn the page; the angle is
/// saved in the attribute and honoured by the viewer, Quick Look, Finder thumbnails and
/// PDF conversion. Other apps ignore it.
public enum PageRotation {
    /// Extended attribute holding the clockwise angle as ASCII digits ("90", "180", "270").
    public static let attributeName = "com.davidwilliams.EPSViewer.rotation"

    /// Any multiple of 90 (negative included) as 0, 90, 180 or 270; other values round down to a quarter turn.
    public static func normalized(_ degrees: Int) -> Int {
        (((degrees / 90) % 4) + 4) % 4 * 90
    }

    /// The clockwise rotation saved with the file, or 0.
    public static func read(from url: URL) -> Int {
        url.withUnsafeFileSystemRepresentation { path -> Int in
            guard let path else { return 0 }
            var buffer = [UInt8](repeating: 0, count: 8)
            let length = getxattr(path, attributeName, &buffer, buffer.count, 0, 0)
            guard length > 0, let text = String(bytes: buffer.prefix(length), encoding: .ascii),
                  let value = Int(text.trimmingCharacters(in: .whitespaces)) else { return 0 }
            return normalized(value)
        }
    }

    /// Saves `degrees` with the file; 0 removes the attribute. The contents and the
    /// modification date are not touched.
    public static func write(_ degrees: Int, to url: URL) throws {
        let value = normalized(degrees)
        let result = url.withUnsafeFileSystemRepresentation { path -> Int32 in
            guard let path else { errno = EINVAL; return -1 }
            if value == 0 {
                let removed = removexattr(path, attributeName, 0)
                return removed == 0 || errno == ENOATTR ? 0 : removed
            }
            let bytes = Array(String(value).utf8)
            return setxattr(path, attributeName, bytes, bytes.count, 0, 0)
        }
        if result != 0 {
            throw CocoaError(.fileWriteNoPermission, userInfo: [
                NSFilePathErrorKey: url.path,
                NSUnderlyingErrorKey: POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO),
            ])
        }
    }

    /// Returns a PDF whose pages are turned clockwise by `degrees`, with the rotation built
    /// into the page itself (no /Rotate entry), so every program that imports it sees the
    /// same thing. Text and line art stay vector. Returns `pdf` unchanged for 0.
    public static func apply(_ degrees: Int, toPDF pdf: Data) -> Data {
        let turn = normalized(degrees)
        guard turn != 0,
              let provider = CGDataProvider(data: pdf as CFData),
              let source = CGPDFDocument(provider) else { return pdf }

        let output = NSMutableData()
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else { return pdf }

        for number in 1...max(source.numberOfPages, 1) {
            guard let page = source.page(at: number) else { continue }
            let box = page.getBoxRect(.cropBox)
            let total = normalized(Int(page.rotationAngle) + turn)
            let size = total % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
            var mediaBox = CGRect(origin: .zero, size: size)

            context.beginPage(mediaBox: &mediaBox)
            context.saveGState()
            context.concatenate(transform(for: box, clockwise: total))
            context.clip(to: box)
            context.drawPDFPage(page)
            context.restoreGState()
            context.endPage()
        }
        context.closePDF()
        return output as Data
    }

    /// Maps `box` turned clockwise by `degrees` onto a page with its origin at (0, 0).
    static func transform(for box: CGRect, clockwise degrees: Int) -> CGAffineTransform {
        // Move the box's origin to (0, 0) first, then turn and shift back into the positive quadrant.
        let toOrigin = CGAffineTransform(translationX: -box.minX, y: -box.minY)
        let turn: CGAffineTransform
        switch degrees {
        case 90: turn = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: box.width)
        case 180: turn = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: box.width, ty: box.height)
        case 270: turn = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: box.height, ty: 0)
        default: turn = .identity
        }
        return toOrigin.concatenating(turn)
    }
}
