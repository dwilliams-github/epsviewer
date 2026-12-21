import Foundation
internal import CGhostscript

/// An error reported by the Ghostscript interpreter.
public struct GhostscriptError: LocalizedError, Sendable {
    /// Ghostscript's error code (see gserrors.h).
    public let code: Int32
    /// Everything Ghostscript wrote to stdout/stderr during the run.
    public let log: String

    public var errorDescription: String? {
        let detail = log.split(whereSeparator: \.isNewline).first.map(String.init)
        return "Ghostscript failed (error \(code))" + (detail.map { ": \($0)" } ?? ".")
    }
}

/// Thin, thread-safe wrapper around the Ghostscript C API (iapi.h).
public enum Ghostscript {
    /// Ghostscript instances share some global state; runs are serialised.
    private static let lock = NSLock()

    /// e.g. "GPL Ghostscript 10.08.1"
    public static var version: String {
        var revision = gsapi_revision_t()
        guard gsapi_revision(&revision, Int32(MemoryLayout<gsapi_revision_t>.size)) == 0 else {
            return "Ghostscript"
        }
        let product = revision.product.map { String(cString: $0) } ?? "Ghostscript"
        let r = revision.revision  // 10081 -> 10.08.1
        return "\(product) \(r / 1000).\(String(format: "%02d", (r / 10) % 100)).\(r % 10)"
    }

    /// Runs Ghostscript with the given arguments (without argv[0]).
    /// - Returns: the interpreter's captured stdout and stderr.
    @discardableResult
    public static func run(_ arguments: [String]) throws -> String {
        lock.lock()
        defer { lock.unlock() }

        var instance: UnsafeMutableRawPointer?
        var code = gsapi_new_instance(&instance, nil)
        guard code >= 0, let instance else {
            throw GhostscriptError(code: code, log: "Could not create a Ghostscript instance.")
        }
        defer { gsapi_delete_instance(instance) }

        let output = OutputBuffer()
        let handle = Unmanaged.passUnretained(output).toOpaque()
        gsapi_set_stdio_with_handle(instance, readNothing, appendOutput, appendOutput, handle)
        gsapi_set_arg_encoding(instance, Int32(GS_ARG_ENCODING_UTF8))

        var argv: [UnsafeMutablePointer<CChar>?] = (["gs"] + arguments).map { strdup($0) }
        defer { argv.forEach { free($0) } }

        code = gsapi_init_with_args(instance, Int32(argv.count), &argv)
        let exitCode = gsapi_exit(instance)
        withExtendedLifetime(output) {}

        let log = output.text
        if code < 0 && code != gs_error_Quit.rawValue {
            throw GhostscriptError(code: code, log: log)
        }
        if exitCode < 0 && exitCode != gs_error_Quit.rawValue {
            throw GhostscriptError(code: exitCode, log: log)
        }
        return log
    }
}

/// Collects interpreter output; written to from Ghostscript's stdio callbacks.
private final class OutputBuffer {
    var data = Data()
    var text: String {
        String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}

/// stdin callback: the interpreter never gets input (avoids blocking on real stdin).
private let readNothing: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<CChar>?, Int32) -> Int32 = { _, _, _ in
    0
}

/// stdout/stderr callback: append to the OutputBuffer passed as the caller handle.
private let appendOutput: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?, Int32) -> Int32 = { handle, bytes, length in
    if let handle, let bytes, length > 0 {
        let buffer = Unmanaged<OutputBuffer>.fromOpaque(handle).takeUnretainedValue()
        buffer.data.append(UnsafeRawPointer(bytes).assumingMemoryBound(to: UInt8.self), count: Int(length))
    }
    return length
}
