import Foundation

/// Locates the test bundle (Swift Testing has no test class to hang `Bundle(for:)` on).
private final class BundleToken {}

enum Fixture {
    /// A file from Tests/GSKitTests/Fixtures, copied into the test bundle.
    static func url(_ name: String) -> URL {
        let bundle = Bundle(for: BundleToken.self)
        guard let url = bundle.url(forResource: name, withExtension: nil, subdirectory: "Fixtures") else {
            fatalError("Missing fixture \(name)")
        }
        return url
    }

    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: url(name))
    }
}

/// A fresh temporary directory, removed when the test calls `remove()`.
struct TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("GSKitTests-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func file(_ name: String, contents: Data) throws -> URL {
        let file = url.appendingPathComponent(name)
        try contents.write(to: file)
        return file
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}

extension Data {
    /// Classic Mac text: CR line endings, Mac Roman encoding.
    static func classicMac(_ lines: [String]) -> Data {
        lines.joined(separator: "\r").data(using: .macOSRoman)!
    }
}
