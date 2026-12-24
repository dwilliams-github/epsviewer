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
    /// Clockwise turn shown on screen, for this window only; Export as PDF keeps it.
    @State private var rotation = 0
    /// Pages shown back to front (old printer drivers printed that way), for this window
    /// only; Copy and Export keep it.
    @State private var reversed = false
    /// The file seems to stop part way (see `PostScriptConverter.looksTruncated`).
    @State private var possiblyTruncated = false

    var body: some View {
        content
            .frame(minWidth: WindowFitting.minimumContentSize.width,
                   minHeight: WindowFitting.minimumContentSize.height)
            .background(WindowAccessor { window = $0; fitWindowToPage() })
            .task { await render() }
            .focusedSceneValue(\.exportPDF, pdfData == nil ? nil : { exporting = true })
            .focusedSceneValue(\.viewActions, ViewActions(
                rendered: pdfData != nil,
                rotate: rotate(by:),
                reversed: Binding(get: { reversed }, set: { setReversed($0) }),
                canReverse: pageCount > 1,
                showInfo: { showingInfo.toggle() }))
            .toolbar {
                ToolbarItemGroup {
                    Button {
                        rotate(by: -90)
                    } label: {
                        Label("Rotate Left", systemImage: "rotate.left")
                    }
                    .disabled(pdfData == nil)
                    .help("Rotate Left")

                    Button {
                        rotate(by: 90)
                    } label: {
                        Label("Rotate Right", systemImage: "rotate.right")
                    }
                    .disabled(pdfData == nil)
                    .help("Rotate Right")

                    Toggle(isOn: Binding(get: { reversed }, set: { setReversed($0) })) {
                        Label("Reverse Page Order", systemImage: "arrow.up.arrow.down")
                    }
                    .toggleStyle(.button)
                    .disabled(pageCount < 2)
                    .help("Reverse Page Order")

                    Button {
                        showingInfo.toggle()
                    } label: {
                        if possiblyTruncated {
                            Label("Info", systemImage: "exclamationmark.triangle.fill")
                                .symbolRenderingMode(.multicolor)
                        } else {
                            Label("Info", systemImage: "info.circle")
                        }
                    }
                    .help("Show Info")
                    .popover(isPresented: $showingInfo, arrowEdge: .bottom) {
                        InfoView(info: document.info, rotation: rotation, reversed: reversed,
                                 possiblyTruncated: possiblyTruncated, log: log)
                    }

                    Button {
                        exporting = true
                    } label: {
                        Label("Export as PDF", systemImage: "square.and.arrow.up")
                    }
                    .disabled(pdfData == nil)
                    .help("Export as PDF")
                }
            }
            .fileExporter(isPresented: $exporting,
                          document: figure.map(PDFFile.init(data:)),
                          contentType: .pdf,
                          defaultFilename: Self.exportName(for: fileURL, title: document.info.title)) { _ in }

    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .rendering:
            ProgressView("Rendering…")
        case .rendered(let pdf, _, _):
            PDFKitView(document: pdf, rotation: rotation, reversed: reversed, figure: { figure })
        case .failed(let message, _):
            ContentUnavailableView("Could Not Render",
                                   systemImage: "exclamationmark.triangle",
                                   description: Text(message))
        }
    }

    /// The figure as shown: Ghostscript's PDF with the on-screen turn built in.
    private var figure: Data? {
        pdfData.map { PageRotation.apply(rotation, reversingPages: reversed, toPDF: $0) }
    }

    private var pageCount: Int {
        if case .rendered(let pdf, _, _) = phase { return pdf.pageCount }
        return 0
    }

    /// Reverses the pages on screen. The window keeps its size: pages of a document share one.
    private func setReversed(_ value: Bool) {
        guard value != reversed, case .rendered(let pdf, _, _) = phase else { return }
        reversed = value
        let count = pdf.pageCount
        for index in 0..<count {
            guard let page = pdf.page(at: count - 1) else { break }
            pdf.removePage(at: count - 1)
            pdf.insert(page, at: index)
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

    /// The name the Export sheet suggests (the sheet adds ".pdf"): the same rule as Convert,
    /// "figure.eps" -> "figure", "plot EPS" -> "plot EPS".
    static func exportName(for fileURL: URL?, title: String?) -> String {
        guard let fileURL else { return title ?? "Untitled" }
        return PDFNaming.shortPDFURL(for: fileURL).deletingPathExtension().lastPathComponent
    }

    /// Turns every page on screen and refits the window.
    private func rotate(by degrees: Int) {
        guard case .rendered(let pdf, _, _) = phase else { return }
        rotation = PageRotation.normalized(rotation + degrees)
        for index in 0..<pdf.pageCount {
            if let page = pdf.page(at: index) {
                page.rotation = PageRotation.normalized(page.rotation + degrees)
            }
        }
        fitWindowToPage(again: true)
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
                possiblyTruncated = output.possiblyTruncated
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
    let reversed: Bool
    let possiblyTruncated: Bool
    let log: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if possiblyTruncated {
                Label {
                    Text("The file might be truncated. It stops part way through, so what is shown "
                         + "may be incomplete.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
                }
                Divider()
            }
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
                row("Rotation", rotation == 0 ? nil : "\(rotation)° clockwise (on screen and in exports)")
                row("Page order", reversed ? "Reversed (on screen and in exports)" : nil)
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
