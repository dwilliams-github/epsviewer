import Foundation
import UniformTypeIdentifiers

/// Naming rules for "Convert to PDF": the PDF goes next to the original.
public enum PDFNaming {
    /// Extensions replaced by ".pdf" ("figure.eps" -> "figure.pdf"). Others are kept.
    public static let postScriptExtensions: Set<String> = ["eps", "ps", "epsf", "epsi"]

    /// "figure.eps" -> "figure.pdf"; "moraf EPS" -> "moraf EPS.pdf"; "fig.eps-mt" -> "fig.eps-mt.pdf"
    public static func shortPDFURL(for url: URL) -> URL {
        let base = postScriptExtensions.contains(url.pathExtension.lowercased()) ? url.deletingPathExtension() : url
        return base.appendingPathExtension("pdf")
    }

    /// The PDF destination for each source. Where two sources would get the same short
    /// name ("likelihood", "likelihood.eps"), both keep their full name plus ".pdf" instead.
    public static func destinations(for sources: [URL]) -> [URL: URL] {
        var claims: [URL: Int] = [:]
        for source in sources { claims[shortPDFURL(for: source), default: 0] += 1 }
        var result: [URL: URL] = [:]
        for source in sources {
            let short = shortPDFURL(for: source)
            result[source] = (claims[short] ?? 0) > 1 ? source.appendingPathExtension("pdf") : short
        }
        return result
    }
}

/// Rules for "Repair EPS Files": set the classic Mac type code, never rename.
public enum EPSRepair {
    public enum Decision: Equatable, Sendable {
        /// macOS already identifies the file as EPS or PostScript.
        case alreadyRecognised
        /// Set the type code to 'EPSF'.
        case setTypeCode
        /// A PostScript document: macOS maps no type code to PostScript, so only a
        /// ".ps" extension would help (which Repair does not add).
        case noTypeCodeForPostScript
    }

    /// The classic Mac type code for EPS, the only one macOS maps to com.adobe.encapsulated-postscript.
    public static let epsfTypeCode: OSType = 0x4550_5346  // 'EPSF'

    public static func decide(kind: PostScriptInfo.Kind, recognised: Bool) -> Decision {
        if recognised { return .alreadyRecognised }
        return kind == .eps ? .setTypeCode : .noTypeCodeForPostScript
    }

    /// Whether macOS identifies the file as EPS or PostScript (by extension or type code).
    public static func isRecognised(_ url: URL) -> Bool {
        var url = url
        url.removeAllCachedResourceValues()
        guard let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType else { return false }
        return type.conforms(to: .encapsulatedPostScript) || type.conforms(to: .postScript)
    }

    /// The file's classic Mac type code (0 if none).
    public static func typeCode(of url: URL) throws -> OSType {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes[.hfsTypeCode] as? NSNumber)?.uint32Value ?? 0
    }

    public static func setTypeCode(_ code: OSType, of url: URL) throws {
        try FileManager.default.setAttributes([.hfsTypeCode: NSNumber(value: code)], ofItemAtPath: url.path)
    }
}

extension UTType {
    /// Declared by macOS; also assigned to files with type code 'EPSF'.
    public static let encapsulatedPostScript = UTType("com.adobe.encapsulated-postscript") ?? .data
    public static let postScript = UTType("com.adobe.postscript") ?? .data
}
