import CoreGraphics
import Foundation

/// Turning pages a quarter turn at a time, and reversing their order.
///
/// Old plotting packages often drew landscape figures sideways on a portrait page and left
/// it to the reader to turn the paper; old printer drivers often printed documents back to
/// front. The viewer fixes both on screen only; exporting and copying build them into the PDF.
public enum PageRotation {
    /// Any multiple of 90 (negative included) as 0, 90, 180 or 270; other values round down to a quarter turn.
    public static func normalized(_ degrees: Int) -> Int {
        (((degrees / 90) % 4) + 4) % 4 * 90
    }

    /// Returns a PDF whose pages are turned clockwise by `degrees`, with the rotation built
    /// into the page itself (no /Rotate entry), so every program that imports it sees the
    /// same thing, and optionally in reverse order. Text and line art stay vector.
    /// Returns `pdf` unchanged when there is nothing to do.
    public static func apply(_ degrees: Int, reversingPages: Bool = false, toPDF pdf: Data) -> Data {
        let turn = normalized(degrees)
        guard turn != 0 || reversingPages,
              let provider = CGDataProvider(data: pdf as CFData),
              let source = CGPDFDocument(provider) else { return pdf }

        let output = NSMutableData()
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else { return pdf }

        let numbers = Array(1...max(source.numberOfPages, 1))
        for number in reversingPages ? numbers.reversed() : numbers {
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
