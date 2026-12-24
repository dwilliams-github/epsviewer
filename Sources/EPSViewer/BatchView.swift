import SwiftUI
import UniformTypeIdentifiers
import GSKit

// MARK: - Plan

/// One selected file, what the action will do to it, and what happened.
struct BatchItem: Identifiable {
    enum Status: Equatable {
        case pending
        case skipped(String)
        case done(String)
        case failed(String)
    }

    let id: URL
    var url: URL { id }
    /// Path shown to the user, relative to the folder all selected files share.
    let displayPath: String
    let kind: PostScriptInfo.Kind?
    /// What the action will do, or why the file is skipped.
    let plan: String
    /// Convert: where the PDF goes.
    var destination: URL?
    var status: Status
    /// Repair: the type code before repair, for undo.
    var previousTypeCode: OSType?

    var willAct: Bool { status == .pending }
}

/// Builds the batch window's rows: file-system checks here, the rules themselves in GSKit.
enum BatchPlanner {
    static func plan(_ request: BatchRequest) -> [BatchItem] {
        let urls = request.paths.map { URL(fileURLWithPath: $0) }
        guard !urls.isEmpty else { return [] }
        let base = FolderAccess.commonAncestor(of: urls.map { $0.deletingLastPathComponent() }).path
        func display(_ url: URL) -> String {
            String(url.path.dropFirst(base.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        let destinations = PDFNaming.destinations(for: urls)

        return urls.map { url in
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else {
                return skipped(url, display(url), "Not found")
            }
            if isDir.boolValue {
                return skipped(url, display(url), "Folder — select the files inside it in Finder")
            }
            guard let info = PostScriptInfo(contentsOf: url) else {
                return skipped(url, display(url), "Not PostScript")
            }

            switch request.action {
            case .convert:
                guard let destination = destinations[url] else { return skipped(url, display(url), "No destination") }
                if FileManager.default.fileExists(atPath: destination.path) {
                    return skipped(url, display(url), "\(destination.lastPathComponent) already exists", kind: info.kind)
                }
                return BatchItem(id: url, displayPath: display(url), kind: info.kind,
                                 plan: "→ \(destination.lastPathComponent)", destination: destination, status: .pending)

            case .repair:
                switch EPSRepair.decide(kind: info.kind, recognised: EPSRepair.isRecognised(url)) {
                case .alreadyRecognised:
                    return skipped(url, display(url), "OK — already recognised", kind: info.kind)
                case .noTypeCodeForPostScript:
                    return skipped(url, display(url), "PostScript document: macOS has no type code for it; add .ps in Finder",
                                   kind: info.kind)
                case .setTypeCode:
                    return BatchItem(id: url, displayPath: display(url), kind: info.kind,
                                     plan: "Set type code EPSF", status: .pending)
                }
            }
        }
    }

    private static func skipped(_ url: URL, _ display: String, _ reason: String, kind: PostScriptInfo.Kind? = nil) -> BatchItem {
        BatchItem(id: url, displayPath: display, kind: kind, plan: reason, status: .skipped(reason))
    }
}

// MARK: - Job

@MainActor @Observable
final class BatchJob {
    enum Phase: Equatable {
        case starting
        case declined          // user refused folder access
        case ready
        case running
        case finished
        case undone
    }

    let request: BatchRequest
    private(set) var items: [BatchItem] = []
    private(set) var phase = Phase.starting
    private(set) var completed = 0
    private var cancelRequested = false
    private var access: [URL] = []

    /// Gets sandbox access to folders (nil if declined). Tests pass a stand-in for the dialog.
    typealias FolderAccessProvider = @MainActor ([URL]) async -> [URL]?
    /// Converts PostScript to PDF. Tests pass a stand-in for the XPC service.
    typealias Renderer = (Data) async throws -> RenderService.Output

    private let acquireAccess: FolderAccessProvider
    private let render: Renderer

    init(request: BatchRequest,
         folderAccess: @escaping FolderAccessProvider = { await FolderAccess.acquire($0) },
         render: @escaping Renderer = { try await RenderService.pdf(from: $0) }) {
        self.request = request
        self.acquireAccess = folderAccess
        self.render = render
    }

    var actionable: Int { items.filter(\.willAct).count }

    /// Gets folder access, then plans.
    func start() async {
        let folders = Array(Set(request.paths.map { URL(fileURLWithPath: $0).deletingLastPathComponent() }))
        guard !folders.isEmpty, let granted = await acquireAccess(folders) else {
            phase = .declined
            return
        }
        access = granted
        let request = request
        items = await Task.detached { BatchPlanner.plan(request) }.value
        phase = .ready
    }

    func run() async {
        phase = .running
        cancelRequested = false
        completed = 0
        for index in items.indices where items[index].willAct {
            if cancelRequested { break }
            switch request.action {
            case .convert: await convert(index)
            case .repair: repair(index)
            }
            completed += 1
        }
        phase = .finished
    }

    func cancel() { cancelRequested = true }

    /// Repair only: restore the previous type codes.
    func undo() {
        for index in items.indices {
            guard case .done = items[index].status, let previous = items[index].previousTypeCode else { continue }
            try? EPSRepair.setTypeCode(previous, of: items[index].url)
            items[index].status = .done("Restored")
        }
        phase = .undone
    }

    func close() {
        FolderAccess.release(access)
        access = []
    }

    // MARK: Actions

    private func convert(_ index: Int) async {
        let item = items[index]
        guard let destination = item.destination else { return }
        do {
            let data = try Data(contentsOf: item.url)
            let output = try await render(data)
            try output.pdf.write(to: destination, options: .withoutOverwriting)
            if let date = try? item.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate {
                try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: destination.path)
            }
            items[index].status = .done("Created \(destination.lastPathComponent)"
                + (output.possiblyTruncated ? " (the original may be truncated)" : ""))
        } catch {
            items[index].status = .failed(error.localizedDescription)
        }
    }

    private func repair(_ index: Int) {
        let url = items[index].url
        do {
            items[index].previousTypeCode = try EPSRepair.typeCode(of: url)
            try EPSRepair.setTypeCode(EPSRepair.epsfTypeCode, of: url)
            items[index].status = .done("Type code set to EPSF")
        } catch {
            items[index].status = .failed(error.localizedDescription)
        }
    }
}

// MARK: - Window

struct BatchView: View {
    @State var job: BatchJob
    let close: () -> Void

    private var isConvert: Bool { job.request.action == .convert }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch job.phase {
            case .starting:
                ProgressView("Looking at \(job.request.paths.count) selected file(s)…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .declined:
                ContentUnavailableView("No Access",
                                       systemImage: "lock",
                                       description: Text("EPS Viewer can't work with these files without access to their folder."))
            default:
                Text(headline).font(.headline)
                Table(job.items) {
                    TableColumn("File", value: \.displayPath)
                    TableColumn("Kind") { Text($0.kind?.rawValue ?? "—") }
                        .width(min: 80, ideal: 150)
                    TableColumn(job.phase == .ready ? "Plan" : "Result") { StatusText(item: $0) }
                }
            }
            footer
        }
        .padding()
        .frame(minWidth: 560, minHeight: 340)
        .task { await job.start() }
        .onDisappear { job.close() }
    }

    private var headline: String {
        let items = job.items
        switch job.phase {
        case .running:
            return "\(isConvert ? "Converting" : "Repairing") \(job.completed + 1) of \(job.actionable + job.completed)…"
        case .finished, .undone:
            let done = items.filter { if case .done = $0.status { return true } else { return false } }.count
            let failed = items.filter { if case .failed = $0.status { return true } else { return false } }.count
            if job.phase == .undone { return "Undone: \(done) file(s) restored" }
            return "\(done) \(isConvert ? "converted" : "repaired")" + (failed > 0 ? ", \(failed) failed" : "")
        default:
            let skip = items.count - job.actionable
            return "\(items.count) file(s): \(job.actionable) to \(isConvert ? "convert" : "repair")"
                + (skip > 0 ? ", \(skip) skipped" : "")
        }
    }

    @ViewBuilder private var footer: some View {
        HStack {
            if job.phase == .running {
                ProgressView(value: Double(job.completed), total: Double(max(job.actionable + job.completed, 1)))
                    .frame(maxWidth: 240)
            }
            Spacer()
            switch job.phase {
            case .ready:
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button(isConvert ? "Convert" : "Repair") { Task { await job.run() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(job.actionable == 0)
            case .running:
                Button("Stop") { job.cancel() }.keyboardShortcut(.cancelAction)
            case .finished:
                if !isConvert {
                    Button("Undo") { job.undo() }
                }
                Button("Done", action: close).keyboardShortcut(.defaultAction)
            default:
                Button("Close", action: close).keyboardShortcut(.cancelAction)
            }
        }
    }
}

private struct StatusText: View {
    let item: BatchItem

    var body: some View {
        switch item.status {
        case .pending: Text(item.plan)
        case .skipped(let reason): Text(reason).foregroundStyle(.secondary)
        case .done(let message): Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed(let message): Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
        }
    }
}
