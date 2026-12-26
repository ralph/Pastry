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

    /// Copied once more right before saving, and not polled yet: recording it
    /// would put the password straight back into the history.
    @Test("an unseen copy of the old text is replaced, not recorded")
    func doesNotRecordWhatWasEditedOut() async {
        let clipboard = FakeClipboard()
        var captured: [String] = []
        let monitor = ClipboardMonitor(source: clipboard) { captured.append($0.text) }
        let correction = ClipboardCorrection(
            paster: Paster.fixture(recorder: Paster.Recorder()), monitor: monitor
        )
        clipboard.copy("user:hunter2")
        correction.replace("user:hunter2", with: "user:")
        await correction.latest?.value
        let after = await clipboard.string()
        #expect(after == "user:")
        #expect(captured.isEmpty)

        // Only for as long as it takes.
        clipboard.copy("user:hunter2")
        await monitor.poll()
        #expect(captured == ["user:hunter2"])
    }

    @Test("a read that never answers does not hold up the next correction")
    func givesUpOnADeadProvider() async {
        let clipboard = FakeClipboard()
        clipboard.copy("one")
        let monitor = ClipboardMonitor(source: clipboard, catchUpLimit: .milliseconds(50)) { _ in }
        let correction = ClipboardCorrection(
            paster: Paster.fixture(recorder: Paster.Recorder()), monitor: monitor
        )
        clipboard.holdsTheRead = true
        correction.replace("one", with: "two")
        await correction.latest?.value

        clipboard.copy("three")
        correction.replace("three", with: "four")
        await correction.latest?.value
        clipboard.releaseTheRead()
        let after = await clipboard.string()
        #expect(after == "four")
    }

    @Test("text that only looks the same is left alone")
    func comparesBytes() async {
        let clipboard = FakeClipboard()
        clipboard.copy("caf\u{e9}")
        let monitor = ClipboardMonitor(source: clipboard) { _ in }
        await monitor.replace("cafe\u{301}", with: "tea")
        let after = await clipboard.string()
        #expect(after?.utf8.count == 5)
    }
}
