import Foundation

/// Locates the test bundle (Swift Testing has no test class to hang `Bundle(for:)` on).
private final class BundleToken {}

/// The GSKit fixtures, copied into this bundle too.
enum Fixture {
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

/// A fresh temporary directory (inside the app's sandbox container), removed by `remove()`.
struct TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("EPSViewerTests-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    @discardableResult
    func file(_ name: String, contents: Data) throws -> URL {
        let file = url.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents.write(to: file)
        return file
    }

    func copy(fixture name: String, as newName: String? = nil) throws -> URL {
        try file(newName ?? name, contents: Fixture.data(name))
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
