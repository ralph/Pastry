import Testing
@testable import Pastry

@Suite("ClipboardCorrection")
@MainActor
struct ClipboardCorrectionTests {
    /// Both saved while a paste is still on its way.
    @Test("quick edits arrive in order, after the paste in flight")
    func inOrderAfterAPaste() async {
        let clipboard = FakeClipboard()
        let monitor = ClipboardMonitor(source: clipboard) { _ in }
        clipboard.copy("one")
        await monitor.poll()

        let recorder = Paster.Recorder()
        var duringThePaste: String?
        let paster = Paster.fixture(recorder: recorder, duringWrite: {
            for _ in 0..<5 { await Task.yield() }
            duringThePaste = await clipboard.string()
        })
        let correction = ClipboardCorrection(paster: paster, monitor: monitor)
        let paste = Task { await paster.paste("pasted elsewhere") }
        await until { paster.isPasting }
        correction.replace("one", with: "two")
        correction.replace("two", with: "three")
        _ = await paste.value
        await correction.latest?.value

        #expect(duringThePaste == "one")
        let after = await clipboard.string()
        #expect(after == "three")
    }
}
