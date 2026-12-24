import SwiftUI

/// Help > EPS Viewer Help: the user guide (docs/USER.md, bundled with the app).
struct HelpView: View {
    private let blocks = HelpDocument.load()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(blocks) { block in
                    view(for: block)
                }
            }
            .textSelection(.enabled)
            .padding(24)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .frame(minWidth: 480, idealWidth: 640, minHeight: 400, idealHeight: 720)
    }

    @ViewBuilder
    private func view(for block: HelpDocument.Block) -> some View {
        switch block.kind {
        case .heading(1):
            Text(block.text).font(.largeTitle.bold())
        case .heading(2):
            Text(block.text).font(.title2.bold()).padding(.top, 14)
        case .heading:
            Text(block.text).font(.headline).padding(.top, 6)
        case .paragraph:
            Text(block.text).fixedSize(horizontal: false, vertical: true)
        case .listItem:
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•")
                Text(block.text).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 8)
        }
    }
}

/// Just enough Markdown for the guide: headings, paragraphs and "- " lists, with inline
/// emphasis, code and links (which SwiftUI's Text renders itself).
enum HelpDocument {
    struct Block: Identifiable {
        enum Kind { case heading(Int), paragraph, listItem }
        let id: Int
        let kind: Kind
        let text: AttributedString
    }

    static func load() -> [Block] {
        guard let url = Bundle.main.url(forResource: "USER", withExtension: "md"),
              let markdown = try? String(contentsOf: url, encoding: .utf8) else {
            return parse("# EPS Viewer Help\n\nThe help file is missing from this copy of the app.")
        }
        return parse(markdown)
    }

    static func parse(_ markdown: String) -> [Block] {
        var blocks: [Block] = []
        var pending: (kind: Block.Kind, lines: [String])?

        func flush() {
            guard let current = pending else { return }
            let source = current.lines.joined(separator: " ")
            let text = (try? AttributedString(
                markdown: source,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(source)
            blocks.append(Block(id: blocks.count, kind: current.kind, text: text))
            pending = nil
        }

        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flush()
            } else if line.hasPrefix("#") {
                flush()
                let level = line.prefix { $0 == "#" }.count
                pending = (.heading(level), [line.dropFirst(level).trimmingCharacters(in: .whitespaces)])
                flush()
            } else if line.hasPrefix("- ") {
                flush()
                pending = (.listItem, [String(line.dropFirst(2))])
            } else if pending != nil {
                pending!.lines.append(line)  // continuation of a paragraph or list item
            } else {
                pending = (.paragraph, [line])
            }
        }
        flush()
        return blocks
    }
}
