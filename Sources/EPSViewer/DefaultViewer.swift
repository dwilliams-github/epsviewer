import AppKit
import UniformTypeIdentifiers
import GSKit

/// Making EPS Viewer the default app for EPS and PostScript.
///
/// Many apps claim these types (GIMP, Sketch, LibreOffice, TeXShop…), and macOS may
/// pick any of them when the user has never chosen, so we offer to claim them.
enum DefaultViewer {
    static let types: [UTType] = [.encapsulatedPostScript, .postScript]

    @MainActor
    static func makeDefault() async {
        do {
            for type in types {
                try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type)
            }
            let alert = NSAlert()
            alert.messageText = "EPS Viewer now opens EPS and PostScript files."
            alert.runModal()
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
