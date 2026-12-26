import AppKit
import Testing
@testable import Pastry

@Suite("HistoryWindowController", .serialized)
@MainActor
struct HistoryWindowControllerTests {
    @MainActor
    private final class Fixture {
        let store = ClipStore()
        let model: HistoryModel
        var policies: [NSApplication.ActivationPolicy] = []
        private(set) lazy var controller = HistoryWindowController(
            model: model, setActivationPolicy: { [unowned self] in policies.append($0) }
        )

        init(_ clips: [Clip] = [Clip.fixture("one"), Clip.fixture("two")]) {
            model = HistoryModel(store: store)
            store.load(clips)
        }

        var textView: NSTextView? { controller.window?.contentView?.firstView(NSTextView.self) }
    }

    @Test("the Dock icon comes with the window and goes with it")
    func dockIcon() {
        let fixture = Fixture()
        #expect(!fixture.controller.isOpen)
        fixture.controller.show()
        fixture.controller.show()
        #expect(fixture.controller.isOpen)
        #expect(fixture.policies == [.regular])

        let first = fixture.controller.window
        first?.close()
        #expect(!fixture.controller.isOpen)
        #expect(fixture.policies == [.regular, .accessory])

        fixture.controller.show()
        #expect(fixture.controller.window != nil)
        #expect(fixture.policies == [.regular, .accessory, .regular])
        fixture.controller.window?.close()
    }

    /// Without any help from the main menu, which has no Close until the
    /// first time a menu is opened.
    @Test("⌘W closes the window")
    func commandWCloses() throws {
        let fixture = Fixture()
        fixture.controller.show()
        let window = try #require(fixture.controller.window)
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "w",
            charactersIgnoringModifiers: "w", isARepeat: false, keyCode: 13
        ))
        #expect(window.performKeyEquivalent(with: event))
        #expect(!fixture.controller.isOpen)
    }

    @Test("a closed window is gone, and so is its search")
    func closedWindowIsReleased() async {
        let fixture = Fixture()
        weak var window: NSWindow?
        fixture.controller.show()
        window = fixture.controller.window
        fixture.model.query = "two"
        fixture.controller.window?.close()
        #expect(fixture.model.query.isEmpty)
        #expect(await until { window == nil })
    }

    @Test("asks about unsaved changes before closing")
    func closingAsks() {
        let fixture = Fixture()
        fixture.model.askAboutDraft = { .stay }
        fixture.controller.show()
        fixture.model.edit()
        fixture.model.draftChanged(to: "changed")
        fixture.controller.window?.performClose(nil)
        #expect(fixture.controller.isOpen)

        fixture.model.askAboutDraft = { .save }
        fixture.controller.window?.performClose(nil)
        #expect(!fixture.controller.isOpen)
        #expect(fixture.store.clips.first?.text == "changed")
    }

    @Test("⌘C reaches the selected clipping, and nothing while editing")
    func copies() {
        let fixture = Fixture()
        var put: [String] = []
        fixture.model.onPutOnClipboard = { put.append($0.text) }
        fixture.controller.show()
        let copy = NSMenuItem(title: "", action: #selector(HistoryWindowController.copy(_:)), keyEquivalent: "")
        #expect(fixture.controller.validateMenuItem(copy))
        fixture.controller.copy(nil)
        fixture.model.edit()
        #expect(!fixture.controller.validateMenuItem(copy))
        #expect(put == ["one"])
        fixture.controller.window?.close()
    }

    @Test("the text is read-only until edited, and back to the original after Cancel")
    func editsInTheTextView() async throws {
        let fixture = Fixture()
        fixture.controller.show()
        #expect(await until { fixture.textView?.string == "one" })
        #expect(fixture.textView?.isEditable == false)

        fixture.model.edit()
        #expect(await until { fixture.textView?.isEditable == true })
        let textView = try #require(fixture.textView)
        textView.insertText("\"x\" -- ", replacementRange: NSRange(location: 0, length: 0))
        #expect(fixture.model.draft == "\"x\" -- one", "typed as it is, without substitutions")

        textView.cancelOperation(nil)
        #expect(fixture.model.draft == nil)
        #expect(await until { fixture.textView?.string == "one" && fixture.textView?.isEditable == false })

        fixture.model.select(fixture.store.clips[1].id)
        #expect(await until { fixture.textView?.string == "two" })
        fixture.controller.window?.close()
    }
}
