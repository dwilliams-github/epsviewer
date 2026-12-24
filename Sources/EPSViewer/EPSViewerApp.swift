import SwiftUI

@main
struct EPSViewerApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        DocumentGroup(viewing: PostScriptDocument.self) { file in
            DocumentView(document: file.document, fileURL: file.fileURL)
        }
        .commands {
            CommandGroup(replacing: .help) {
                HelpCommand()
            }
            // A viewer saves nothing: Export is the only way out, and it keeps the rotation.
            // (Rename and Move To remain in the window's title menu: plain file management.)
            CommandGroup(replacing: .saveItem) {
                ExportCommand()
            }
            CommandGroup(before: .toolbar) {
                ViewCommands()
                Divider()
            }
            CommandGroup(after: .appSettings) {
                Button("Make Default Viewer for EPS & PostScript") {
                    Task { await DefaultViewer.makeDefault() }
                }
            }
        }

        Window("EPS Viewer Help", id: HelpWindow.id) {
            HelpView()
        }
        .windowResizability(.contentMinSize)
        .defaultPosition(.center)
    }
}

/// Help > EPS Viewer Help.
private struct HelpCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("EPS Viewer Help") { openWindow(id: HelpWindow.id) }
            .keyboardShortcut("?")
    }
}

enum HelpWindow {
    static let id = "help"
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

/// View menu: the toolbar's actions, for the document in front.
private struct ViewCommands: View {
    @FocusedValue(\.viewActions) private var actions

    var body: some View {
        let rendered = actions?.rendered == true
        Button("Rotate Left") { actions?.rotate(-90) }
            .keyboardShortcut("l")
            .disabled(!rendered)
        Button("Rotate Right") { actions?.rotate(90) }
            .keyboardShortcut("r")
            .disabled(!rendered)
        Toggle("Reverse Page Order", isOn: actions?.reversed ?? .constant(false))
            .disabled(!rendered || actions?.canReverse != true)
        Divider()
        Button("Show Info") { actions?.showInfo() }
            .keyboardShortcut("i")
            .disabled(actions == nil)
    }
}

/// What the View menu can do to the focused document window.
struct ViewActions {
    var rendered: Bool
    var rotate: (Int) -> Void
    var reversed: Binding<Bool>
    var canReverse: Bool
    var showInfo: () -> Void
}

private struct ViewActionsKey: FocusedValueKey {
    typealias Value = ViewActions
}

/// Opens the Export sheet of the focused document window.
private struct ExportPDFKey: FocusedValueKey {
    typealias Value = () -> Void
}

extension FocusedValues {
    var viewActions: ViewActions? {
        get { self[ViewActionsKey.self] }
        set { self[ViewActionsKey.self] = newValue }
    }

    var exportPDF: (() -> Void)? {
        get { self[ExportPDFKey.self] }
        set { self[ExportPDFKey.self] = newValue }
    }
}
