import SwiftUI

@main
struct EPSViewerApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        DocumentGroup(viewing: PostScriptDocument.self) { file in
            DocumentView(document: file.document, fileURL: file.fileURL)
        }
        .commands {
            // A viewer saves nothing: Export is the only way out, and it keeps the rotation.
            // (Rename and Move To remain in the window's title menu: plain file management.)
            CommandGroup(replacing: .saveItem) {
                ExportCommand()
            }
            CommandGroup(after: .appSettings) {
                Button("Make Default Viewer for EPS & PostScript") {
                    Task { await DefaultViewer.makeDefault() }
                }
            }
        }
    }
}

/// File > Export as PDF…, for the document in front.
private struct ExportCommand: View {
    @FocusedValue(\.exportPDF) private var export

    var body: some View {
        Button("Export as PDF…") { export?() }
            .keyboardShortcut("e")
            .disabled(export == nil)
    }
}

/// Opens the Export sheet of the focused document window.
private struct ExportPDFKey: FocusedValueKey {
    typealias Value = () -> Void
}

extension FocusedValues {
    var exportPDF: (() -> Void)? {
        get { self[ExportPDFKey.self] }
        set { self[ExportPDFKey.self] = newValue }
    }
}
