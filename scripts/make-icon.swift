// Draws the app icon and writes Sources/EPSViewer/Assets.xcassets/AppIcon.appiconset.
//
//   swift scripts/make-icon.swift [output.png]   (with an argument: just the 1024 px master)
//
// A page with a small data plot and "EPS" on a blue rounded square, following the
// macOS icon grid (an 824 pt rounded square centred on a 1024 pt canvas).
import AppKit

func drawIcon(in context: CGContext) {
    let canvas: CGFloat = 1024
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let corner: CGFloat = 185

    // Background tile with a soft drop shadow.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.35))
    let tilePath = CGPath(roundedRect: tile, cornerWidth: corner, cornerHeight: corner, transform: nil)
    context.addPath(tilePath)
    context.setFillColor(CGColor(srgbRed: 0.10, green: 0.32, blue: 0.62, alpha: 1))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [CGColor(srgbRed: 0.20, green: 0.52, blue: 0.86, alpha: 1),
                                       CGColor(srgbRed: 0.08, green: 0.26, blue: 0.55, alpha: 1)] as CFArray,
                              locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])
    context.restoreGState()

    // The page, with its top-right corner folded.
    let page = CGRect(x: 262, y: 170, width: 500, height: 660)
    let fold: CGFloat = 110
    let pagePath = CGMutablePath()
    pagePath.move(to: CGPoint(x: page.minX, y: page.minY))
    pagePath.addLine(to: CGPoint(x: page.maxX, y: page.minY))
    pagePath.addLine(to: CGPoint(x: page.maxX, y: page.maxY - fold))
    pagePath.addLine(to: CGPoint(x: page.maxX - fold, y: page.maxY))
    pagePath.addLine(to: CGPoint(x: page.minX, y: page.maxY))
    pagePath.closeSubpath()
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -8), blur: 20, color: CGColor(gray: 0, alpha: 0.4))
    context.addPath(pagePath)
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fillPath()
    context.restoreGState()

    let flap = CGMutablePath()
    flap.move(to: CGPoint(x: page.maxX - fold, y: page.maxY))
    flap.addLine(to: CGPoint(x: page.maxX - fold, y: page.maxY - fold))
    flap.addLine(to: CGPoint(x: page.maxX, y: page.maxY - fold))
    flap.closeSubpath()
    context.addPath(flap)
    context.setFillColor(CGColor(gray: 0.82, alpha: 1))
    context.fillPath()

    // A small plot: axes, a curve, and points with error bars.
    let ink = CGColor(srgbRed: 0.12, green: 0.14, blue: 0.20, alpha: 1)
    let plot = CGRect(x: page.minX + 70, y: page.minY + 250, width: page.width - 140, height: 270)
    context.setStrokeColor(ink)
    context.setLineWidth(10)
    context.setLineCap(.round)
    context.move(to: CGPoint(x: plot.minX, y: plot.maxY))
    context.addLine(to: CGPoint(x: plot.minX, y: plot.minY))
    context.addLine(to: CGPoint(x: plot.maxX, y: plot.minY))
    context.strokePath()

    func y(_ t: CGFloat) -> CGFloat {  // a rising asymmetry curve, 0...1 -> plot height
        plot.minY + plot.height * (0.15 + 0.7 * (t * t * 0.6 + t * 0.4))
    }
    let curveColor = CGColor(srgbRed: 0.85, green: 0.22, blue: 0.18, alpha: 1)
    context.setStrokeColor(curveColor)
    context.setLineWidth(9)
    for step in 0...40 {
        let t = CGFloat(step) / 40
        let point = CGPoint(x: plot.minX + 20 + t * (plot.width - 40), y: y(t))
        step == 0 ? context.move(to: point) : context.addLine(to: point)
    }
    context.strokePath()

    context.setStrokeColor(ink)
    context.setFillColor(ink)
    context.setLineWidth(7)
    let offsets: [CGFloat] = [0.06, -0.05, 0.04, -0.03, 0.05]
    for (index, offset) in offsets.enumerated() {
        let t = (CGFloat(index) + 0.5) / CGFloat(offsets.count)
        let x = plot.minX + 20 + t * (plot.width - 40)
        let centre = y(t) + offset * plot.height
        let error = plot.height * 0.11
        context.move(to: CGPoint(x: x, y: centre - error))
        context.addLine(to: CGPoint(x: x, y: centre + error))
        context.strokePath()
        context.fillEllipse(in: CGRect(x: x - 15, y: centre - 15, width: 30, height: 30))
    }

    // "EPS"
    let font = NSFont.systemFont(ofSize: 150, weight: .heavy)
    let text = NSAttributedString(string: "EPS", attributes: [
        .font: font, .foregroundColor: NSColor(cgColor: ink)!, .kern: 6,
    ])
    let line = CTLineCreateWithAttributedString(text)
    let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    context.textPosition = CGPoint(x: page.midX - bounds.width / 2 - bounds.minX, y: page.minY + 60)
    CTLineDraw(line, context)
    _ = canvas
}

func png(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    context.cgContext.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    context.cgContext.interpolationQuality = .high
    drawIcon(in: context.cgContext)
    context.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}

let arguments = CommandLine.arguments.dropFirst()
if let output = arguments.first {
    try png(size: 1024).write(to: URL(fileURLWithPath: output))
    exit(0)
}

let script = URL(fileURLWithPath: #filePath)
let set = script.deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Sources/EPSViewer/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try png(size: points * scale).write(to: set.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["version": 1, "author": "xcode"]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: set.appendingPathComponent("Contents.json"))
try #"{ "info" : { "author" : "xcode", "version" : 1 } }"#.data(using: .utf8)!
    .write(to: set.deletingLastPathComponent().appendingPathComponent("Contents.json"))
print("Wrote \(set.path)")
