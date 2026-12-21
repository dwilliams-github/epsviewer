import Foundation

/// The XPC interface of GhostscriptService, the sandboxed helper that runs Ghostscript.
///
/// The service has no file or network access: PostScript goes in as data and PDF comes
/// back as data. If a conversion runs too long (PostScript can loop forever) the service
/// exits, and the connection reports an interruption.
@objc protocol GhostscriptServiceProtocol {
    /// Converts PostScript or EPS data to PDF.
    /// - Parameters:
    ///   - postScript: the file's contents.
    ///   - reply: the PDF (nil on failure), Ghostscript's messages, and an error description on failure.
    func convertToPDF(_ postScript: Data, withReply reply: @escaping (Data?, String, String?) -> Void)
}

enum GhostscriptServiceInfo {
    static let serviceName = "com.davidwilliams.EPSViewer.GhostscriptService"
    /// The service exits if one conversion takes longer than this.
    static let timeout: TimeInterval = 60
}
