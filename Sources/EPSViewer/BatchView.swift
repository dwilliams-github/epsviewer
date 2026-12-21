import SwiftUI
import UniformTypeIdentifiers
import GSKit

/// One file in a batch, and what the action would do to it.
struct BatchItem: Identifiable {
    let id: URL
    /// Path shown to the user, relative to the selected folder.
    let displayPath: String
    let info: PostScriptInfo?
    /// Whether macOS already identifies the file as EPS or PostScript.
    let recognised: Bool
    let plan: String
    let willAct: Bool
}

enum BatchPlanner {
    /// Extensions replaced by ".pdf" when converting ("figure.eps" -> "figure.pdf").
    static let postScriptExtensions: Set<String> = ["eps", "ps", "epsf", "epsi"]

    /// Expands folders (recursively) and describes what `action` would do to each file.
    static func plan(_ request: BatchRequest) -> [BatchItem] {
        var files: [(url: URL, display: String)] = []
        for path in request.paths {
            let root = URL(fileURLWithPath: path)
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                let walker = FileManager.default.enumerator(
                    at: root, includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants])
                while let url = walker?.nextObject() as? URL {
                    guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                    files.append((url, root.lastPathComponent + "/" + String(url.path.dropFirst(root.path.count + 1))))
                }
            } else {
                files.append((root, root.lastPathComponent))
            }
        }

        // Converting: PDF goes next to the original. Names that would collide
        // ("likelihood", "likelihood.eps") keep their full original name instead.
        var pdfNames: [URL: String] = [:]
        if request.action == .convert {
            var claimed: [URL: Int] = [:]
            for file in files { claimed[shortPDFURL(file.url), default: 0] += 1 }
            for file in files {
                let short = shortPDFURL(file.url)
                pdfNames[file.url] = (claimed[short] ?? 0) > 1
                    ? file.url.lastPathComponent + ".pdf"
                    : short.lastPathComponent
            }
        }

        return files.map { item($0.url, displayPath: $0.display, action: request.action, pdfName: pdfNames[$0.url]) }
    }

    /// "figure.eps" -> "figure.pdf"; "moraf EPS" -> "moraf EPS.pdf"; "fig.eps-mt" -> "fig.eps-mt.pdf"
    private static func shortPDFURL(_ url: URL) -> URL {
        let base = postScriptExtensions.contains(url.pathExtension.lowercased())
            ? url.deletingPathExtension() : url
        return base.appendingPathExtension("pdf")
    }

    /// The name Repair gives a file: "moraf EPS" -> "moraf.eps", "dspec" -> "dspec.ps".
    static func repairedName(_ url: URL, kind: PostScriptInfo.Kind) -> String {
        let ext = kind == .eps ? "eps" : "ps"
        var stem = url.lastPathComponent
        for suffix in [" EPS", " eps", " PS", " ps"] where stem.hasSuffix(suffix) {
            stem = String(stem.dropLast(suffix.count))
            break
        }
        return stem + "." + ext
    }

    private static func item(_ url: URL, displayPath: String, action: BatchRequest.Action, pdfName: String?) -> BatchItem {
        let info = PostScriptInfo(contentsOf: url)
        let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
        let recognised = type.map { $0.conforms(to: .encapsulatedPostScript) || $0.conforms(to: .postScript) } ?? false

        guard let info else {
            return BatchItem(id: url, displayPath: displayPath, info: nil, recognised: recognised,
                             plan: "Skip — not PostScript", willAct: false)
        }
        switch action {
        case .convert:
            return BatchItem(id: url, displayPath: displayPath, info: info, recognised: recognised,
                             plan: "→ \(pdfName ?? "?")", willAct: true)
        case .repair:
            let ext = url.pathExtension.lowercased()
            let hasExtension = postScriptExtensions.contains(ext)
            if recognised && hasExtension {
                return BatchItem(id: url, displayPath: displayPath, info: info, recognised: true,
                                 plan: "OK", willAct: false)
            }
            var fixes: [String] = []
            if !hasExtension { fixes.append("rename → \(repairedName(url, kind: info.kind))") }
            if info.kind == .eps { fixes.append("type code EPSF") }
            return BatchItem(id: url, displayPath: displayPath, info: info, recognised: recognised,
                             plan: fixes.joined(separator: ", "), willAct: !fixes.isEmpty)
        }
    }
}

/// Prototype batch window: shows the plan. Running it comes next.
struct BatchView: View {
    let request: BatchRequest
    let close: () -> Void

    @State private var items: [BatchItem]?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let items {
                Text(summary(items)).font(.headline)
                Table(items) {
                    TableColumn("File", value: \.displayPath)
                    TableColumn("Kind") { Text($0.info?.kind.rawValue ?? "—") }
                        .width(min: 80, ideal: 150)
                    TableColumn("Plan") { item in
                        Text(item.plan).foregroundStyle(item.willAct ? .primary : .secondary)
                    }
                }
            } else {
                ProgressView("Looking at \(request.paths.count) selected item(s)…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack {
                Text("Prototype: shows the plan only.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Close", action: close).keyboardShortcut(.cancelAction)
                Button(request.action == .convert ? "Convert" : "Repair") {}
                    .keyboardShortcut(.defaultAction)
                    .disabled(true)
            }
        }
        .padding()
        .frame(minWidth: 520, minHeight: 320)
        .task {
            let request = request
            items = await Task.detached { BatchPlanner.plan(request) }.value
        }
    }

    private func summary(_ items: [BatchItem]) -> String {
        let acting = items.filter(\.willAct).count
        let verb = request.action == .convert ? "to convert" : "to repair"
        return "\(items.count) files: \(acting) \(verb), \(items.count - acting) to skip"
    }
}
