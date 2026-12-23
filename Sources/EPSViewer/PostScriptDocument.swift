import SwiftUI
import UniformTypeIdentifiers
import GSKit

/// A read-only PostScript or EPS file.
///
/// `.data` is readable too, so File > Open accepts extensionless classic Mac files
/// (e.g. "moraf EPS", typed as plain text); the content decides whether it opens.
struct PostScriptDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.encapsulatedPostScript, .postScript, .data]

    let data: Data
    let info: PostScriptInfo

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let info = PostScriptInfo(data: data) else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [
                NSLocalizedFailureReasonErrorKey: "The file is not PostScript or EPS."
            ])
        }
        self.data = data
        self.info = info
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        throw CocoaError(.featureUnsupported)  // viewer only
    }
}

/// The converted PDF, for the Export sheet.
struct PDFFile: FileDocument {
    static let readableContentTypes: [UTType] = [.pdf]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
