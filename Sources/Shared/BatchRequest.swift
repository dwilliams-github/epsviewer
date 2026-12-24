import Foundation

/// A batch job handed from a Finder Quick Action to the app.
///
/// The Quick Action extensions only receive the selected items and cannot show a window;
/// they write a request into the shared app-group container and open
/// `epsviewer://batch/<id>`, and the app (asking for folder access) does the work.
struct BatchRequest: Codable, Identifiable {
    enum Action: String, Codable {
        case convert
        case repair
    }

    var id = UUID()
    var action: Action
    /// Paths of the files and folders selected in Finder.
    var paths: [String]
    var created = Date()

    static let urlScheme = "epsviewer"

    var url: URL {
        URL(string: "\(Self.urlScheme)://batch/\(id.uuidString)")!
    }

    // MARK: - Storage in the app-group container

    /// The app group shared by the app and its extensions (Info.plist key `EPSAppGroup`).
    private static var container: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "EPSAppGroup") as? String else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("BatchRequests", isDirectory: true)
    }

    func save() throws {
        guard let dir = Self.container else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(self)
        try data.write(to: dir.appendingPathComponent("\(id.uuidString).json"), options: .atomic)
    }

    /// Loads and deletes the request named by an `epsviewer://batch/<id>` URL.
    static func take(from url: URL) -> BatchRequest? {
        guard url.scheme == urlScheme, url.host == "batch",
              let id = UUID(uuidString: url.lastPathComponent),
              let file = container?.appendingPathComponent("\(id.uuidString).json"),
              let data = try? Data(contentsOf: file) else { return nil }
        try? FileManager.default.removeItem(at: file)
        return try? JSONDecoder().decode(BatchRequest.self, from: data)
    }
}
