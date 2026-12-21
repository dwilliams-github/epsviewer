import SwiftUI

@main
struct EPSViewerApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        DocumentGroup(viewing: PostScriptDocument.self) { file in
            DocumentView(document: file.document, fileURL: file.fileURL)
        }
        .commands {
            CommandGroup(after: .appSettings) {
                Button("Make Default Viewer for EPS & PostScript") {
                    Task { await DefaultViewer.makeDefault() }
                }
            }
        }
    }
}
