import Foundation
import Testing
@testable import Pastry

@Suite("ClippingsExport")
@MainActor
struct ClippingsExportTests {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ClippingsExportTests-\(UUID().uuidString).txt")
    }

    @Test("writes the text as UTF-8, byte for byte")
    func writesUTF8() throws {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let text = "Grüße\n日本語\n🥐"

        try ClippingsExport.write(text, to: url)

        #expect(try Data(contentsOf: url) == Data(text.utf8))
    }

    @Test("replaces a file that is already there")
    func replacesAnExistingFile() throws {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("an older, longer export".utf8).write(to: url)

        try ClippingsExport.write("new", to: url)

        #expect(try String(contentsOf: url, encoding: .utf8) == "new")
    }

    @Test("throws when the folder is not there")
    func throwsForAMissingFolder() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("no-such-folder-\(UUID().uuidString)")
            .appendingPathComponent("clippings.txt")
        #expect(throws: (any Error).self) { try ClippingsExport.write("x", to: url) }
    }
}
