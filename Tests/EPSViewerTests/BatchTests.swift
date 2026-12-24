import Foundation
import Testing
import GSKit
@testable import EPS_Viewer

private let textTypeCode: OSType = 0x5445_5854  // 'TEXT'

@Suite("Batch window: planning the Quick Actions")
struct BatchPlannerTests {
    @Test func convertPlan() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let figure = try folder.copy(fixture: "simple.eps", as: "figs/figure.eps")
        let done = try folder.copy(fixture: "simple.eps", as: "figs/done.eps")
        try folder.file("figs/done.pdf", contents: Data("existing".utf8))
        let notes = try folder.copy(fixture: "not-postscript.txt", as: "figs/notes.txt")
        let subfolder = folder.url.appendingPathComponent("figs/more", isDirectory: true)
        try FileManager.default.createDirectory(at: subfolder, withIntermediateDirectories: true)
        let missing = folder.url.appendingPathComponent("figs/gone.eps")

        let items = BatchPlanner.plan(BatchRequest(action: .convert,
                                                   paths: [figure, done, notes, subfolder, missing].map(\.path)))
        let byName = Dictionary(uniqueKeysWithValues: items.map { ($0.url.lastPathComponent, $0) })

        #expect(byName["figure.eps"]?.status == .pending)
        #expect(byName["figure.eps"]?.plan == "→ figure.pdf")
        #expect(byName["figure.eps"]?.destination?.lastPathComponent == "figure.pdf")
        #expect(byName["figure.eps"]?.kind == .eps)
        #expect(byName["done.eps"]?.status == .skipped("done.pdf already exists"))
        #expect(byName["notes.txt"]?.status == .skipped("Not PostScript"))
        #expect(byName["more"]?.status == .skipped("Folder — select the files inside it in Finder"))
        #expect(byName["gone.eps"]?.status == .skipped("Not found"))
        // Shown relative to the folder the selection shares.
        #expect(byName["figure.eps"]?.displayPath == "figure.eps")
    }

    @Test func displayPathsAreRelativeToTheSharedFolder() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let a = try folder.copy(fixture: "simple.eps", as: "talk/one/a.eps")
        let b = try folder.copy(fixture: "simple.eps", as: "talk/two/b.eps")
        let items = BatchPlanner.plan(BatchRequest(action: .convert, paths: [a.path, b.path]))
        #expect(items.map(\.displayPath) == ["one/a.eps", "two/b.eps"])
    }

    @Test func repairPlan() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let typedAsText = try folder.copy(fixture: "simple.eps", as: "figure EPS")
        try EPSRepair.setTypeCode(textTypeCode, of: typedAsText)
        let named = try folder.copy(fixture: "simple.eps", as: "named.eps")
        let document = try folder.copy(fixture: "two-pages.ps", as: "talk document")

        let items = BatchPlanner.plan(BatchRequest(action: .repair,
                                                   paths: [typedAsText, named, document].map(\.path)))
        #expect(items[0].plan == "Set type code EPSF")
        #expect(items[0].willAct)
        #expect(items[1].status == .skipped("OK — already recognised"))
        #expect(items[2].status == .skipped("PostScript document: macOS has no type code for it; add .ps in Finder"))
    }

    @Test func emptyRequestPlansNothing() {
        #expect(BatchPlanner.plan(BatchRequest(action: .convert, paths: [])).isEmpty)
    }
}

@Suite("Batch window: running, undo and folder access")
@MainActor
struct BatchJobTests {
    /// Grants access without a dialog.
    static let granted: BatchJob.FolderAccessProvider = { $0 }
    /// Converts in-process instead of through the XPC service.
    static let inProcess: BatchJob.Renderer = { data in
        let result = try PostScriptConverter.pdf(from: data, checkingTruncation: true)
        return RenderService.Output(pdf: result.pdf, log: result.log, possiblyTruncated: result.possiblyTruncated)
    }

    @Test func declinedAccessChangesNothing() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let figure = try folder.copy(fixture: "simple.eps", as: "figure EPS")
        try EPSRepair.setTypeCode(textTypeCode, of: figure)

        let job = BatchJob(request: BatchRequest(action: .repair, paths: [figure.path]), folderAccess: { _ in nil })
        await job.start()
        #expect(job.phase == .declined)
        #expect(job.items.isEmpty)
        #expect(try EPSRepair.typeCode(of: figure) == textTypeCode)
    }

    @Test func repairThenUndo() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let figure = try folder.copy(fixture: "simple.eps", as: "figure EPS")
        try EPSRepair.setTypeCode(textTypeCode, of: figure)
        let contents = try Data(contentsOf: figure)

        let job = BatchJob(request: BatchRequest(action: .repair, paths: [figure.path]), folderAccess: Self.granted)
        await job.start()
        #expect(job.phase == .ready)
        #expect(job.actionable == 1)

        await job.run()
        #expect(job.phase == .finished)
        #expect(job.items[0].status == .done("Type code set to EPSF"))
        #expect(try EPSRepair.typeCode(of: figure) == EPSRepair.epsfTypeCode)
        #expect(EPSRepair.isRecognised(figure))
        #expect(try Data(contentsOf: figure) == contents)  // only the type code changed

        job.undo()
        #expect(job.phase == .undone)
        #expect(job.items[0].status == .done("Restored"))
        #expect(try EPSRepair.typeCode(of: figure) == textTypeCode)
        job.close()
    }

    @Test func convertWritesPDFsWithTheOriginalsDates() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let figure = try folder.copy(fixture: "simple.eps", as: "figure.eps")
        let truncated = try folder.copy(fixture: "truncated.eps", as: "cut.eps")
        let date = Date(timeIntervalSince1970: 763_640_194)  // 14 March 1994
        for file in [figure, truncated] {
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
        }

        let job = BatchJob(request: BatchRequest(action: .convert, paths: [figure.path, truncated.path]),
                           folderAccess: Self.granted, render: Self.inProcess)
        await job.start()
        await job.run()

        #expect(job.items[0].status == .done("Created figure.pdf"))
        #expect(job.items[1].status == .done("Created cut.pdf (the original may be truncated)"))
        let pdf = folder.url.appendingPathComponent("figure.pdf")
        #expect(try Data(contentsOf: pdf).starts(with: Data("%PDF".utf8)))
        let pdfDate = try FileManager.default.attributesOfItem(atPath: pdf.path)[.modificationDate] as? Date
        #expect(pdfDate == date)

        // A second run finds the PDFs and skips them.
        let again = BatchJob(request: BatchRequest(action: .convert, paths: [figure.path]),
                             folderAccess: Self.granted, render: Self.inProcess)
        await again.start()
        #expect(again.items[0].status == .skipped("figure.pdf already exists"))
        #expect(again.actionable == 0)
    }

    @Test func renderFailureIsReportedPerFile() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let garbage = try folder.copy(fixture: "garbage.eps")
        let job = BatchJob(request: BatchRequest(action: .convert, paths: [garbage.path]),
                           folderAccess: Self.granted, render: Self.inProcess)
        await job.start()
        await job.run()
        guard case .failed = job.items[0].status else {
            Issue.record("expected a failure, got \(job.items[0].status)")
            return
        }
        #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("garbage.pdf").path))
    }
}

@Suite("Quick Action → app hand-off")
struct BatchRequestTests {
    @Test func savedRequestIsTakenOnce() throws {
        let request = BatchRequest(action: .repair, paths: ["/tmp/a.eps", "/tmp/b EPS"])
        try request.save()
        #expect(request.url.absoluteString == "epsviewer://batch/\(request.id.uuidString)")

        let taken = try #require(BatchRequest.take(from: request.url))
        #expect(taken.id == request.id)
        #expect(taken.action == .repair)
        #expect(taken.paths == request.paths)
        #expect(BatchRequest.take(from: request.url) == nil)  // deleted on first take
    }

    @Test(arguments: ["epsviewer://batch/not-a-uuid", "https://batch/\(UUID().uuidString)",
                      "epsviewer://other/\(UUID().uuidString)", "epsviewer://batch/\(UUID().uuidString)"])
    func badOrUnknownURLsAreIgnored(_ string: String) throws {
        #expect(BatchRequest.take(from: try #require(URL(string: string))) == nil)
    }
}

@Suite("Folder access: which folder to ask for")
struct FolderAccessTests {
    @Test(arguments: [
        (["/Users/a/talks/one", "/Users/a/talks/two"], "/Users/a/talks"),
        (["/Users/a/talks"], "/Users/a/talks"),
        (["/Users/a/talks", "/Users/a/talks/one"], "/Users/a/talks"),
        (["/Users/a/x", "/Volumes/b/y"], "/"),
        (["/Users/a/talk", "/Users/a/talks"], "/Users/a"),  // whole components, not string prefixes
    ])
    func commonAncestor(_ paths: [String], _ expected: String) {
        let ancestor = FolderAccess.commonAncestor(of: paths.map { URL(fileURLWithPath: $0, isDirectory: true) })
        #expect(ancestor.path == expected)
    }
}
