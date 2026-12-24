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
    @State private var window: NSWindow?
    @State private var fitted = false
    /// Clockwise quarter turns as saved with the file (see `PageRotation`).
    @State private var rotation = 0
    @State private var rotationNotSaved: String?

    var body: some View {
        content
            .frame(minWidth: WindowFitting.minimumContentSize.width,
                   minHeight: WindowFitting.minimumContentSize.height)
            .background(WindowAccessor { window = $0; fitWindowToPage() })
            .task { await render() }
            .toolbar {
                ToolbarItemGroup {
                    Button {
                        rotate(by: -90)
                    } label: {
                        Label("Rotate Left", systemImage: "rotate.left")
                    }
                    .keyboardShortcut("l")
                    .disabled(pdfData == nil)
                    .help("Rotate Left (saved with the file; its contents are not changed)")

                    Button {
                        rotate(by: 90)
                    } label: {
                        Label("Rotate Right", systemImage: "rotate.right")
                    }
                    .keyboardShortcut("r")
                    .disabled(pdfData == nil)
                    .help("Rotate Right (saved with the file; its contents are not changed)")

                    Button {
                        showingInfo.toggle()
                    } label: {
                        Label("Info", systemImage: "info.circle")
                    }
                    .keyboardShortcut("i")
                    .popover(isPresented: $showingInfo, arrowEdge: .bottom) {
                        InfoView(info: document.info, rotation: rotation, log: log)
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
                          document: pdfData.map { PDFFile(data: PageRotation.apply(rotation, toPDF: $0)) },
                          contentType: .pdf,
                          defaultFilename: exportName) { _ in }
            .alert("Rotation Not Saved", isPresented: Binding(get: { rotationNotSaved != nil },
                                                              set: { if !$0 { rotationNotSaved = nil } })) {
            } message: {
                Text(rotationNotSaved ?? "")
            }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .rendering:
            ProgressView("Rendering…")
        case .rendered(let pdf, _, _):
            PDFKitView(document: pdf, rotation: rotation)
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

    /// Turns every page, saves the angle with the file and refits the window.
    private func rotate(by degrees: Int) {
        guard case .rendered(let pdf, _, _) = phase else { return }
        rotation = PageRotation.normalized(rotation + degrees)
        for index in 0..<pdf.pageCount {
            if let page = pdf.page(at: index) {
                page.rotation = PageRotation.normalized(page.rotation + degrees)
            }
        }
        fitWindowToPage(again: true)

        guard let fileURL else { return }
        do {
            try PageRotation.write(rotation, to: fileURL)
            // Ask Finder to refresh its icon and preview of the file.
            NSWorkspace.shared.noteFileSystemChanged(fileURL.path)
        } catch {
            rotationNotSaved = "EPS Viewer couldn't save the rotation with “\(fileURL.lastPathComponent)”, "
                + "so it applies only until you close this window. (\(error.localizedDescription))"
        }
    }

    /// Sizes the window to the page: once, when both the window and the rendered page are
    /// known, and again after a rotation.
    private func fitWindowToPage(again: Bool = false) {
        guard !fitted || again, let window, case .rendered(let pdf, _, _) = phase,
              let page = pdf.page(at: 0) else { return }
        fitted = true
        var size = page.bounds(for: .cropBox).size
        if page.rotation % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
        WindowFitting.fit(window, toPage: size)
    }

    private func render() async {
        do {
            let output = try await RenderService.pdf(from: document.data)
            if let pdf = PDFDocument(data: output.pdf) {
                rotation = fileURL.map(PageRotation.read(from:)) ?? 0
                for index in 0..<pdf.pageCount {
                    if let page = pdf.page(at: index) {
                        page.rotation = PageRotation.normalized(page.rotation + rotation)
                    }
                }
                phase = .rendered(pdf, pdf: output.pdf, log: output.log)
                fitWindowToPage()
            } else {
                phase = .failed("Ghostscript's PDF output could not be read.", log: output.log)
            }
        } catch let error as RenderService.RenderError {
            phase = .failed(error.message, log: error.log)
        } catch {
            phase = .failed(error.localizedDescription, log: "")
        }
    }
}

/// Header comments from the file, plus Ghostscript's messages.
private struct InfoView: View {
    let info: PostScriptInfo
    let rotation: Int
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
                row("Rotation", rotation == 0 ? nil : "\(rotation)° clockwise (saved with the file)")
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
