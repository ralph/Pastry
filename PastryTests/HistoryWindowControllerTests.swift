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

        /// Waits for SwiftUI to have caught up.
        func until(_ condition: () -> Bool) async -> Bool {
            for _ in 0..<100 {
                if condition() { return true }
                try? await Task.sleep(for: .milliseconds(20))
            }
            return false
        }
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
        #expect(fixture.controller.window === first)
        #expect(fixture.policies == [.regular, .accessory, .regular])
        first?.close()
    }

    @Test("asks about unsaved changes before closing")
    func closingAsks() {
        let fixture = Fixture()
        fixture.model.askAboutDraft = { _ in .stay }
        fixture.controller.show()
        fixture.model.edit()
        fixture.model.draftChanged(to: "changed")
        fixture.controller.window?.performClose(nil)
        #expect(fixture.controller.isOpen)

        fixture.model.askAboutDraft = { _ in .save }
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
        #expect(await fixture.until { fixture.textView?.string == "one" })
        #expect(fixture.textView?.isEditable == false)

        fixture.model.edit()
        #expect(await fixture.until { fixture.textView?.isEditable == true })
        let textView = try #require(fixture.textView)
        textView.insertText("\"x\" -- ", replacementRange: NSRange(location: 0, length: 0))
        #expect(fixture.model.draft?.text == "\"x\" -- one", "typed as it is, without substitutions")

        textView.cancelOperation(nil)
        #expect(fixture.model.draft == nil)
        #expect(await fixture.until { fixture.textView?.string == "one" && fixture.textView?.isEditable == false })

        fixture.model.select(fixture.store.clips[1].id)
        #expect(await fixture.until { fixture.textView?.string == "two" })
        fixture.controller.window?.close()
    }
}

private extension NSView {
    func firstView<T: NSView>(_ type: T.Type) -> T? {
        if let self = self as? T { return self }
        for view in subviews { if let found = view.firstView(type) { return found } }
        return nil
    }
}
