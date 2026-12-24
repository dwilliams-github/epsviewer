import Foundation

/// Converts PostScript and EPS to PDF with the embedded Ghostscript.
public enum PostScriptConverter {
    public struct Result: Sendable {
        public let pdf: Data
        public let info: PostScriptInfo
        /// Ghostscript's messages (warnings, font substitutions); often empty.
        public let log: String
        /// The file seems to stop part way (see `looksTruncated`). Only checked when asked for.
        public var possiblyTruncated = false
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

    /// Converts PostScript data to PDF in memory; optionally also checks whether the file
    /// seems to stop part way (a second, quicker pass).
    public static func pdf(from data: Data, checkingTruncation: Bool = false) throws -> Result {
        guard PostScriptInfo(data: data) != nil else { throw ConversionError.notPostScript }
        return try withScratchDirectory { dir in
            let input = dir.appendingPathComponent("input.ps")
            try data.write(to: input)
            var result = try pdf(fromFileAt: input)
            if checkingTruncation { result.possiblyTruncated = looksTruncated(fileAt: input) }
            return result
        }
    }

    /// True if the file, run to its end, leaves operands on the stack or dictionaries open.
    ///
    /// PostScript has no end marker (the DSC `%%EOF` comment is optional and often missing),
    /// but a complete file cleans up after itself; EPS files are required to. A file cut off
    /// at an arbitrary point usually stops mid-command, leaving numbers on the stack, or
    /// inside a `begin` without its `end`. Ghostscript's EPS handling tidies up after the
    /// figure, which would hide this, so the check runs with it switched off and draws
    /// nothing. False if the file cannot be run at all (that is reported as an error anyway).
    public static func looksTruncated(fileAt source: URL) -> Bool {
        let marker = "EPSViewer:unbalanced"
        let arguments = [
            "-q", "-dSAFER", "-dBATCH", "-dNOPAUSE", "-dNOEPS", "-sDEVICE=nullpage",
            "-c", "/EPSViewerDicts countdictstack def",
            "-f", source.path,
            "-c", "count 0 ne countdictstack EPSViewerDicts ne or { (\(marker)) = flush } if",
        ]
        guard let log = try? Ghostscript.run(arguments) else { return false }
        return log.contains(marker)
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
