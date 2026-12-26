import AppKit
import Testing
@testable import Pastry

extension NSEvent {
    static func command(_ key: String, keyCode: UInt16) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: 0, context: nil, characters: key,
            charactersIgnoringModifiers: key, isARepeat: false, keyCode: keyCode
        ))
    }
}

@Suite("QuitQuestion", .serialized)
@MainActor
struct QuitQuestionTests {
    private func makeWindow(visible: Bool = true) -> NSWindow {
        let window = PastryWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        if visible { window.orderFront(nil) }
        return window
    }

    @Test("quits without asking when no window is open")
    func noWindow() {
        let closed = makeWindow(visible: false)
        var asked = 0, quits = 0
        QuitQuestion(
            windows: { [closed] }, ask: { asked += 1; return .cancel }, terminate: { quits += 1 }
        ).quit()
        #expect(asked == 0)
        #expect(quits == 1)
    }

    @Test("does what was answered", arguments: [
        (QuitQuestion.Answer.closeWindows, false, 0),
        (.quit, true, 1),
        (.cancel, true, 0),
    ])
    func answers(answer: QuitQuestion.Answer, staysOpen: Bool, quitCount: Int) {
        let windows = [makeWindow(), makeWindow()]
        defer { windows.forEach { $0.close() } }
        var quits = 0
        QuitQuestion(windows: { windows }, ask: { answer }, terminate: { quits += 1 }).quit()
        #expect(windows.map(\.isVisible) == [staysOpen, staysOpen])
        #expect(quits == quitCount)
    }

    @Test("Return closes the window, ⌘Q once more quits, Escape does neither")
    func keys() {
        let buttons = QuitQuestion.makeAlert().buttons
        #expect(buttons.map(\.tag) == [1, 2, 3])
        #expect(buttons.map(\.keyEquivalent) == ["\r", "q", "\u{1b}"])
        #expect(buttons[1].keyEquivalentModifierMask == .command)
    }
}
