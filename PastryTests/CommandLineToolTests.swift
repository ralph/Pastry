import Foundation
import Testing
@testable import Pastry

@Suite struct CommandLineToolTests {
    private func withFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "CommandLineTool-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    private let name = CommandLineTool.name
    private var script: URL { URL(filePath: "/Applications/Some App.app/Contents/Resources/\(name)") }

    @Test func shipsAnExecutableScript() throws {
        let script = try #require(CommandLineTool.script)
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
    }

    @Test func linksAndReplacesItsOwnLink() throws {
        try withFolder { folder in
            let link = folder.appending(path: name).path
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "/Old/Some App.app/Contents/Resources/\(name)")
            try CommandLineTool.install(in: folder, script: script)
            #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link) == script.path)
        }
    }

    @Test(arguments: [nil, "/bin/ls", "/Applications/Other.app/Contents/Resources/\(CommandLineTool.name)"])
    func leavesOtherFilesAlone(linkedTo destination: String?) throws {
        try withFolder { folder in
            let path = folder.appending(path: name).path
            if let destination {
                try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: destination)
            } else {
                try Data("mine".utf8).write(to: URL(filePath: path))
            }
            #expect(throws: CommandLineTool.InstallError.nameTaken) { try CommandLineTool.install(in: folder, script: script) }
            #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: path)) == destination)
            #expect(throws: Never.self) { try FileManager.default.attributesOfItem(atPath: path) }
        }
    }

    @Test func quotesTheCommandForTheShell() {
        #expect(CommandLineTool.installCommand(script: script.path)
            == "sudo mkdir -p /usr/local/bin && sudo ln -ns '\(script.path)' /usr/local/bin/\(name)")
        #expect(CommandLineTool.quoted("/Ralph's Apps/x") == #"'/Ralph'\''s Apps/x'"#)
    }

    @Test(arguments: [
        ([], false), (["-AppleLanguages", "(de)"], false), (["show", "3"], true), (["--help"], true), (["-h"], true), (["typo"], true),
    ] as [([String], Bool)])
    func opensTheWindowOnlyWithoutACommand(arguments: [String], isCommand: Bool) {
        #expect(Launcher.isCommand(arguments) == isCommand)
    }
}
