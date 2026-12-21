import Foundation
import CoreGraphics

/// What a file's leading bytes and DSC header comments say about it.
///
/// Detection is by content, not by file name, so classic Mac files without an
/// extension ("moraf EPS", "temp") are recognised.
public struct PostScriptInfo: Sendable, Equatable {
    public enum Kind: String, Sendable {
        /// Encapsulated PostScript: a single, bounded figure.
        case eps = "Encapsulated PostScript"
        /// A full PostScript document (possibly several pages).
        case postScript = "PostScript"
    }

    public var kind: Kind
    /// The PostScript header line, e.g. "%!PS-Adobe-3.0 EPSF-3.0".
    public var version: String
    /// True for DOS/Windows EPS files with a binary header and embedded TIFF/WMF preview.
    public var hasBinaryHeader = false
    public var title: String?
    public var creator: String?
    public var creationDate: String?
    public var author: String?
    public var boundingBox: CGRect?
    public var pages: Int?

    /// Number of bytes inspected at the start of a file.
    public static let headerLength = 64 * 1024

    /// Inspects a file's leading bytes. Returns nil if it is not PostScript.
    public init?(contentsOf url: URL) {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: Self.headerLength) else { return nil }
        self.init(data: head)
    }

    /// Inspects PostScript data (only the first `headerLength` bytes are read).
    /// Returns nil if it is not PostScript.
    public init?(data: Data) {
        var body = data.prefix(Self.headerLength)
        var binaryHeader = false

        // DOS EPS binary header: C5 D0 D3 C6, then the PostScript section's offset and length.
        if body.starts(with: [0xC5, 0xD0, 0xD3, 0xC6]), body.count >= 12 {
            let bytes = [UInt8](body.prefix(12))
            let offset = Int(bytes[4]) | Int(bytes[5]) << 8 | Int(bytes[6]) << 16 | Int(bytes[7]) << 24
            guard offset < data.count else { return nil }
            body = data.dropFirst(offset).prefix(Self.headerLength)
            binaryHeader = true
        }
        guard body.starts(with: Array("%!".utf8)) else { return nil }

        // Classic Mac files are Mac Roman with CR line endings; this decoding never fails.
        let text = String(data: Data(body), encoding: .macOSRoman) ?? ""
        let lines = text.split(omittingEmptySubsequences: true, whereSeparator: { $0 == "\r" || $0 == "\n" || $0 == "\r\n" })
        guard let first = lines.first else { return nil }

        version = String(first)
        kind = (binaryHeader || first.contains("EPSF")) ? .eps : .postScript
        hasBinaryHeader = binaryHeader

        for line in lines.dropFirst() {
            guard line.hasPrefix("%") else { break }          // header comments end at the first code line
            if line.hasPrefix("%%EndComments") { break }
            guard line.hasPrefix("%%"), let colon = line.firstIndex(of: ":") else { continue }
            let key = line[line.index(line.startIndex, offsetBy: 2)..<colon]
            let value = Self.clean(line[line.index(after: colon)...])
            guard !value.isEmpty, value != "(atend)" else { continue }
            switch key {
            case "Title": title = title ?? value
            case "Creator": creator = creator ?? value
            case "CreationDate": creationDate = creationDate ?? value
            case "For", "Author": author = author ?? value
            case "Pages": pages = pages ?? Int(value.split(separator: " ").first ?? "")
            case "BoundingBox":
                if boundingBox == nil { boundingBox = Self.parseBox(value) }
            case "HiResBoundingBox":
                if let box = Self.parseBox(value) { boundingBox = box }
            default: break
            }
        }
    }

    /// Strips whitespace and a single pair of enclosing PostScript string parentheses.
    private static func clean(_ raw: Substring) -> String {
        var value = raw.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("("), value.hasSuffix(")"), value.count >= 2 {
            value = String(value.dropFirst().dropLast())
        }
        return value
    }

    private static func parseBox(_ value: String) -> CGRect? {
        let numbers = value.split(separator: " ").compactMap { Double($0) }
        guard numbers.count == 4, numbers[2] > numbers[0], numbers[3] > numbers[1] else { return nil }
        return CGRect(x: numbers[0], y: numbers[1], width: numbers[2] - numbers[0], height: numbers[3] - numbers[1])
    }
}
