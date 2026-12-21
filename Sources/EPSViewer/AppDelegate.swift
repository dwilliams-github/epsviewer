import AppKit
import SwiftUI

/// Receives `epsviewer://batch/<id>` from the Finder Quick Actions and opens a batch window.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var batchWindows: [NSWindow] = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Handle the URL ourselves so SwiftUI's DocumentGroup doesn't try to open it as a document.
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleGetURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    @objc private func handleGetURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: string),
              let request = BatchRequest.take(from: url) else { return }
        showBatch(request)
    }

    private func showBatch(_ request: BatchRequest) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 440),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = request.action == .convert ? "Convert to PDF" : "Repair EPS Files"
        window.contentViewController = NSHostingController(rootView: BatchView(job: BatchJob(request: request)) { [weak window] in
            window?.close()
        })
        window.setContentSize(NSSize(width: 640, height: 440))
        window.center()
        batchWindows.append(window)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}
