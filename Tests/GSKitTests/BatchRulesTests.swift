import Foundation
import Testing
@testable import GSKit

@Suite("Convert to PDF: naming")
struct PDFNamingTests {
    private func name(_ file: String) -> String {
        PDFNaming.shortPDFURL(for: URL(fileURLWithPath: "/archive/\(file)")).lastPathComponent
    }

    @Test(arguments: [
        ("figure.eps", "figure.pdf"),
        ("FIGURE.EPS", "FIGURE.pdf"),
        ("paper.ps", "paper.pdf"),
        ("art.epsi", "art.pdf"),
        ("moraf EPS", "moraf EPS.pdf"),
        ("likelihood", "likelihood.pdf"),
        ("Af-values.eps-mt", "Af-values.eps-mt.pdf"),
    ])
    func shortName(_ source: String, _ expected: String) {
        #expect(name(source) == expected)
    }

    @Test func collidingNamesKeepTheirFullName() {
        let sources = ["likelihood", "likelihood.eps", "likelihood.ps", "other.eps"]
            .map { URL(fileURLWithPath: "/archive/\($0)") }
        let destinations = PDFNaming.destinations(for: sources)
        let names = sources.map { destinations[$0]!.lastPathComponent }
        #expect(names == ["likelihood.pdf", "likelihood.eps.pdf", "likelihood.ps.pdf", "other.pdf"])
        #expect(Set(destinations.values).count == sources.count)
    }

    @Test func sameNameInDifferentFoldersDoesNotCollide() {
        let a = URL(fileURLWithPath: "/archive/a/fig.eps"), b = URL(fileURLWithPath: "/archive/b/fig.eps")
        let destinations = PDFNaming.destinations(for: [a, b])
        #expect(destinations[a]?.path == "/archive/a/fig.pdf")
        #expect(destinations[b]?.path == "/archive/b/fig.pdf")
    }
}

@Suite("Repair EPS Files: type codes")
struct EPSRepairTests {
    @Test func decisions() {
        #expect(EPSRepair.decide(kind: .eps, recognised: true) == .alreadyRecognised)
        #expect(EPSRepair.decide(kind: .postScript, recognised: true) == .alreadyRecognised)
        #expect(EPSRepair.decide(kind: .eps, recognised: false) == .setTypeCode)
        #expect(EPSRepair.decide(kind: .postScript, recognised: false) == .noTypeCodeForPostScript)
    }

    /// The real thing: an extensionless EPS typed 'TEXT' becomes EPS to macOS once typed 'EPSF'.
    @Test func settingEPSFMakesMacOSRecogniseTheFile() throws {
        let dir = try TemporaryDirectory()
        defer { dir.remove() }
        let file = try dir.file("moraf EPS", contents: Fixture.data("simple.eps"))
        try EPSRepair.setTypeCode(0x5445_5854, of: file)  // 'TEXT', as on the classic Mac
        #expect(!EPSRepair.isRecognised(file))

        let previous = try EPSRepair.typeCode(of: file)
        try EPSRepair.setTypeCode(EPSRepair.epsfTypeCode, of: file)
        #expect(EPSRepair.isRecognised(file))
        #expect(try EPSRepair.typeCode(of: file) == EPSRepair.epsfTypeCode)

        // Undo restores the old type code.
        try EPSRepair.setTypeCode(previous, of: file)
        #expect(try EPSRepair.typeCode(of: file) == 0x5445_5854)
        #expect(!EPSRepair.isRecognised(file))
    }

    @Test func extensionAloneIsRecognised() throws {
        let dir = try TemporaryDirectory()
        defer { dir.remove() }
        #expect(EPSRepair.isRecognised(try dir.file("fig.eps", contents: Fixture.data("simple.eps"))))
        #expect(EPSRepair.isRecognised(try dir.file("doc.ps", contents: Fixture.data("two-pages.ps"))))
        #expect(!EPSRepair.isRecognised(try dir.file("notes.txt", contents: Fixture.data("not-postscript.txt"))))
    }
}
