import SwiftUI
import PDFKit
import GSKit

struct DocumentView: View {
    let document: PostScriptDocument
    let fileURL: URL?

    private enum Phase {
        case rendering
        case rendered(PDFDocument, pdf: Data, log: String)
        case failed(String, log: String)
    }

    @State private var phase = Phase.rendering
    @State private var showingInfo = false
    @State private var exporting = false

    var body: some View {
        content
            .frame(minWidth: 400, minHeight: 300)
            .task { await render() }
            .toolbar {
                ToolbarItemGroup {
                    Button {
                        showingInfo.toggle()
                    } label: {
                        Label("Info", systemImage: "info.circle")
                    }
                    .keyboardShortcut("i")
                    .popover(isPresented: $showingInfo, arrowEdge: .bottom) {
                        InfoView(info: document.info, log: log)
                    }

                    Button {
                        exporting = true
                    } label: {
                        Label("Export as PDF", systemImage: "square.and.arrow.up")
                    }
                    .keyboardShortcut("e")
                    .disabled(pdfData == nil)
                }
            }
            .fileExporter(isPresented: $exporting,
                          document: pdfData.map(PDFFile.init(data:)),
                          contentType: .pdf,
                          defaultFilename: exportName) { _ in }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .rendering:
            ProgressView("Rendering…")
        case .rendered(let pdf, _, _):
            PDFKitView(document: pdf)
        case .failed(let message, _):
            ContentUnavailableView("Could Not Render",
                                   systemImage: "exclamationmark.triangle",
                                   description: Text(message))
        }
    }

    private var pdfData: Data? {
        if case .rendered(_, let data, _) = phase { return data }
        return nil
    }

    private var log: String {
        switch phase {
        case .rendering: return ""
        case .rendered(_, _, let log), .failed(_, let log): return log
        }
    }

    /// "figure.eps" -> "figure.pdf"; "moraf EPS" -> "moraf EPS.pdf"
    private var exportName: String {
        guard let url = fileURL else { return document.info.title ?? "Untitled" }
        let ext = url.pathExtension.lowercased()
        return ["eps", "ps", "epsf", "epsi"].contains(ext)
            ? url.deletingPathExtension().lastPathComponent
            : url.lastPathComponent
    }

    private func render() async {
        let data = document.data
        let result = await Task.detached(priority: .userInitiated) {
            Swift.Result { try PostScriptConverter.pdf(from: data) }
        }.value

        switch result {
        case .success(let output):
            if let pdf = PDFDocument(data: output.pdf) {
                phase = .rendered(pdf, pdf: output.pdf, log: output.log)
            } else {
                phase = .failed("Ghostscript's PDF output could not be read.", log: output.log)
            }
        case .failure(let error as GhostscriptError):
            phase = .failed(error.localizedDescription, log: error.log)
        case .failure(let error):
            phase = .failed(error.localizedDescription, log: "")
        }
    }
}

/// Header comments from the file, plus Ghostscript's messages.
private struct InfoView: View {
    let info: PostScriptInfo
    let log: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 4) {
                row("Kind", info.kind.rawValue + (info.hasBinaryHeader ? " (DOS binary)" : ""))
                row("Header", info.version)
                row("Title", info.title)
                row("Creator", info.creator)
                row("Created", info.creationDate)
                row("For", info.author)
                row("Pages", info.pages.map(String.init))
                row("Bounding box", info.boundingBox.map {
                    "\(Int($0.width)) × \(Int($0.height)) pt at (\(Int($0.minX)), \(Int($0.minY)))"
                })
            }
            if !log.isEmpty {
                Divider()
                Text("Ghostscript messages").font(.headline)
                ScrollView {
                    Text(log)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 160)
            }
            Text(Ghostscript.version).font(.caption).foregroundStyle(.secondary)
        }
        .padding()
        .frame(width: 380)
    }

    @ViewBuilder
    private func row(_ label: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            GridRow {
                Text(label).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                Text(value).textSelection(.enabled)
            }
        }
    }
}
