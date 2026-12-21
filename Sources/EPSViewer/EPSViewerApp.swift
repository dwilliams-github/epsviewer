import SwiftUI

@main
struct EPSViewerApp: App {
    var body: some Scene {
        DocumentGroup(viewing: PostScriptDocument.self) { file in
            DocumentView(document: file.document, fileURL: file.fileURL)
        }
    }
}
