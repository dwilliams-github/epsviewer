import Foundation
import GSKit

/// GhostscriptService: runs Ghostscript in its own sandbox, with no file or network
/// access, so a malicious PostScript file cannot reach the user's files.
final class GhostscriptService: NSObject, GhostscriptServiceProtocol {
    func convertToPDF(_ postScript: Data, withReply reply: @escaping (Data?, String, String?, Bool) -> Void) {
        // Watchdog: PostScript is a programming language and may never finish.
        // Ghostscript cannot be interrupted, so the whole service exits; the app sees
        // the connection interrupted and reports a timeout. launchd restarts us on demand.
        let watchdog = DispatchWorkItem { exit(EXIT_FAILURE) }
        DispatchQueue.global().asyncAfter(deadline: .now() + GhostscriptServiceInfo.timeout, execute: watchdog)
        defer { watchdog.cancel() }

        do {
            let result = try PostScriptConverter.pdf(from: postScript, checkingTruncation: true)
            reply(result.pdf, result.log, nil, result.possiblyTruncated)
        } catch let error as GhostscriptError {
            reply(nil, error.log, error.localizedDescription, false)
        } catch {
            reply(nil, "", error.localizedDescription, false)
        }
    }
}

final class ServiceDelegate: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: GhostscriptServiceProtocol.self)
        connection.exportedObject = GhostscriptService()
        connection.resume()
        return true
    }
}

let delegate = ServiceDelegate()
let listener = NSXPCListener.service()
listener.delegate = delegate
listener.resume()
