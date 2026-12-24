import Foundation

/// Converts PostScript to PDF in the sandboxed GhostscriptService.
enum RenderService {
    struct Output: Sendable {
        let pdf: Data
        let log: String
        /// The file seems to stop part way; the PDF shows what was drawn before that.
        let possiblyTruncated: Bool
    }

    struct RenderError: LocalizedError, Sendable {
        let message: String
        let log: String
        var errorDescription: String? { message }
    }

    static func pdf(from postScript: Data) async throws -> Output {
        let connection = NSXPCConnection(serviceName: GhostscriptServiceInfo.serviceName)
        connection.remoteObjectInterface = NSXPCInterface(with: GhostscriptServiceProtocol.self)
        connection.resume()
        defer { connection.invalidate() }

        return try await withCheckedThrowingContinuation { continuation in
            // Exactly one of the reply or the error handler resumes the continuation.
            let once = ResumeOnce(continuation)
            let proxy = connection.remoteObjectProxyWithErrorHandler { error in
                let interrupted = (error as NSError).code == NSXPCConnectionInterrupted
                once.resume(throwing: RenderError(
                    message: interrupted
                        ? "Rendering stopped: the file took longer than \(Int(GhostscriptServiceInfo.timeout)) seconds or crashed Ghostscript."
                        : error.localizedDescription,
                    log: ""))
            } as? GhostscriptServiceProtocol

            guard let proxy else {
                once.resume(throwing: RenderError(message: "Could not reach the rendering service.", log: ""))
                return
            }
            proxy.convertToPDF(postScript) { pdf, log, failure, possiblyTruncated in
                if let pdf {
                    once.resume(returning: Output(pdf: pdf, log: log, possiblyTruncated: possiblyTruncated))
                } else {
                    once.resume(throwing: RenderError(message: failure ?? "Rendering failed.", log: log))
                }
            }
        }
    }
}

/// Guards a continuation against being resumed twice (reply and error handler can both fire).
private final class ResumeOnce: @unchecked Sendable {
    private var continuation: CheckedContinuation<RenderService.Output, Error>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<RenderService.Output, Error>) {
        self.continuation = continuation
    }

    func resume(returning value: RenderService.Output) {
        take()?.resume(returning: value)
    }

    func resume(throwing error: Error) {
        take()?.resume(throwing: error)
    }

    private func take() -> CheckedContinuation<RenderService.Output, Error>? {
        lock.lock()
        defer { lock.unlock() }
        let c = continuation
        continuation = nil
        return c
    }
}
