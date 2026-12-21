import Foundation

/// Converts PostScript and EPS to PDF with the embedded Ghostscript.
public enum PostScriptConverter {
    public struct Result: Sendable {
        public let pdf: Data
        public let info: PostScriptInfo
        /// Ghostscript's messages (warnings, font substitutions); often empty.
        public let log: String
    }

    public enum ConversionError: LocalizedError {
        case notPostScript
        case noOutput(log: String)

        public var errorDescription: String? {
            switch self {
            case .notPostScript: return "This file is not PostScript or EPS."
            case .noOutput: return "Ghostscript produced no pages."
            }
        }
    }

    /// Converts the file at `source` to PDF, written to `destination`.
    /// EPS files are cropped to their bounding box; documents keep their pages.
    @discardableResult
    public static func convert(fileAt source: URL, toPDFAt destination: URL) throws -> (info: PostScriptInfo, log: String) {
        guard let info = PostScriptInfo(contentsOf: source) else { throw ConversionError.notPostScript }

        var arguments = [
            "-q", "-dSAFER", "-dBATCH", "-dNOPAUSE",
            "-sDEVICE=pdfwrite",
            "-dAutoRotatePages=/None",   // keep the page orientation the file asks for
        ]
        if info.kind == .eps { arguments.append("-dEPSCrop") }
        arguments += ["-sOutputFile=" + escapePercent(destination.path), "-f", source.path]

        let log = try Ghostscript.run(arguments)
        let size = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size > 0 else { throw ConversionError.noOutput(log: log) }
        return (info, log)
    }

    /// Converts a PostScript file to PDF in memory.
    public static func pdf(fromFileAt source: URL) throws -> Result {
        try withScratchDirectory { dir in
            let output = dir.appendingPathComponent("output.pdf")
            let (info, log) = try convert(fileAt: source, toPDFAt: output)
            return Result(pdf: try Data(contentsOf: output), info: info, log: log)
        }
    }

    /// Converts PostScript data to PDF in memory.
    public static func pdf(from data: Data) throws -> Result {
        guard PostScriptInfo(data: data) != nil else { throw ConversionError.notPostScript }
        return try withScratchDirectory { dir in
            let input = dir.appendingPathComponent("input.ps")
            try data.write(to: input)
            return try pdf(fromFileAt: input)
        }
    }

    /// Ghostscript treats "%d" in an output file name as a page-number pattern.
    private static func escapePercent(_ path: String) -> String {
        path.replacingOccurrences(of: "%", with: "%%")
    }

    private static func withScratchDirectory<T>(_ body: (URL) throws -> T) throws -> T {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GSKit-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        return try body(dir)
    }
}
