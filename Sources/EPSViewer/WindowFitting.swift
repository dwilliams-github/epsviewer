import SwiftUI
import AppKit

/// Hands a SwiftUI view's hosting NSWindow to `onWindow` once it is in a window.
struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in
            if let window = view?.window { onWindow(window) }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

enum WindowFitting {
    /// Room for PDFView's page margins and shadow around the page.
    static let pagePadding: CGFloat = 24
    /// Keep this much of the screen free around the window.
    static let screenMargin: CGFloat = 40
    /// Wide enough for the title and all five toolbar buttons (narrower windows fold
    /// buttons into a » menu).
    static let minimumContentSize = CGSize(width: 560, height: 300)

    /// Resizes `window` so a page of `pageSize` points shows at actual size,
    /// or scaled down (keeping its proportions) if that doesn't fit on the screen.
    @MainActor
    static func fit(_ window: NSWindow, toPage pageSize: CGSize) {
        guard let screen = window.screen ?? NSScreen.main,
              pageSize.width > 0, pageSize.height > 0 else { return }

        // Title bar + toolbar height (the content view may extend under them).
        let chrome = window.frame.height - window.contentLayoutRect.height
        let visible = screen.visibleFrame
        let available = CGSize(width: visible.width - 2 * screenMargin,
                               height: visible.height - chrome - 2 * screenMargin)

        let content = contentSize(forPage: pageSize, available: available)

        // Keep the window's top-left corner where it is, then pull it back onto the screen.
        let old = window.frame
        var frame = NSRect(x: old.minX, y: old.maxY - (content.height + chrome),
                           width: content.width, height: content.height + chrome)
        if frame.maxX > visible.maxX { frame.origin.x = visible.maxX - frame.width - screenMargin / 2 }
        if frame.minX < visible.minX { frame.origin.x = visible.minX + screenMargin / 2 }
        if frame.minY < visible.minY { frame.origin.y = visible.minY + screenMargin / 2 }
        if frame.maxY > visible.maxY { frame.origin.y = visible.maxY - frame.height }

        window.setFrame(frame, display: true, animate: true)
    }

    /// The window content size for a page: actual size plus padding, scaled down to fit
    /// `available`. A page too small for the minimum size is scaled up in proportion
    /// (the view scales the page to fill the window), as far as `available` allows.
    nonisolated static func contentSize(forPage pageSize: CGSize, available: CGSize) -> CGSize {
        let wanted = CGSize(width: pageSize.width + pagePadding, height: pageSize.height + pagePadding)
        let shrink = min(1, available.width / wanted.width, available.height / wanted.height)
        var size = CGSize(width: wanted.width * shrink, height: wanted.height * shrink)

        // Grow in proportion until both minimums are met, without leaving the screen.
        let grow = max(1, minimumContentSize.width / size.width, minimumContentSize.height / size.height)
        let limit = min(available.width / size.width, available.height / size.height)
        let factor = max(1, min(grow, limit))
        size = CGSize(width: size.width * factor, height: size.height * factor)

        // Very tall or very wide pages may still miss one minimum: the window then has
        // spare space beside the page rather than being narrower than the toolbar.
        return CGSize(width: max(minimumContentSize.width, size.width.rounded()),
                      height: max(minimumContentSize.height, size.height.rounded()))
    }
}
