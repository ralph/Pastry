import AppKit
import SwiftUI
import Testing
@testable import Pastry

@Suite("PreferencesView")
@MainActor
struct PreferencesViewTests {
    /// Lowering Remember deletes clippings at once, and typing 100 passes
    /// through 1. Only the finished number may count.
    @Test("a number being typed changes nothing until it is confirmed")
    func rememberFieldWaitsForReturn() async throws {
        let preferences = Preferences(defaults: makeTestDefaults(), loginItem: FakeLoginItem())
        var seen: [Int] = []
        preferences.onChange = { seen.append(preferences.rememberCount) }

        let window = NSWindow(contentViewController: NSHostingController(
            rootView: GeneralSettingsView(preferences: preferences)
        ))
        window.isReleasedWhenClosed = false
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        defer { window.close() }
        let field = try #require(window.contentView?.firstTextField)
        #expect(field.stringValue == "200")

        func enter(_ text: String) async throws {
            #expect(window.makeFirstResponder(field))
            let editor = try #require(field.currentEditor() as? NSTextView)
            editor.selectAll(nil)
            for character in text {
                editor.insertText(String(character), replacementRange: editor.selectedRange())
                try await Task.sleep(for: .milliseconds(30))
            }
            #expect(field.currentEditor() === editor, "still editing")
        }
        func confirm() async throws {
            (field.currentEditor() as? NSTextView)?.insertNewline(nil)
            try await Task.sleep(for: .milliseconds(100))
        }

        try await enter("100")
        #expect(seen.isEmpty)
        try await confirm()
        #expect(seen == [100])

        try await enter("5000")
        try await confirm()
        #expect(seen == [100, 1_000])
        #expect(field.stringValue.filter(\.isNumber) == "1000")

        // Clamps to what it already is, so nothing changes to redraw it.
        try await enter("7000")
        try await confirm()
        #expect(field.stringValue.filter(\.isNumber) == "1000")

        try await enter("abc")
        try await confirm()
        #expect(seen == [100, 1_000])

        // The digit is gone again, so there is nothing to confirm.
        try await enter("1")
        (field.currentEditor() as? NSTextView)?.deleteBackward(nil)
        try await confirm()
        #expect(seen == [100, 1_000])
        #expect(field.stringValue.filter(\.isNumber) == "1000")

        try await enter("50")
        #expect(seen == [100, 1_000])
        #expect(window.makeFirstResponder(nil))
        try await Task.sleep(for: .milliseconds(100))
        #expect(seen == [100, 1_000, 50], "leaving the field confirms as well")

        // Without a pause, as when somebody types fast on a busy Mac.
        #expect(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.selectAll(nil)
        for digit in ["7", "0", "0"] {
            editor.insertText(digit, replacementRange: editor.selectedRange())
        }
        #expect(window.makeFirstResponder(nil))
        try await Task.sleep(for: .milliseconds(100))
        #expect(seen == [100, 1_000, 50, 700])

        // The stepper beside it, with the field still being edited.
        #expect(window.makeFirstResponder(field))
        preferences.rememberCount = 690
        try await Task.sleep(for: .milliseconds(100))
        #expect(field.stringValue == "690")
    }
}

private extension NSView {
    var firstTextField: NSTextField? {
        if let field = self as? NSTextField, field.isEditable { return field }
        return subviews.lazy.compactMap(\.firstTextField).first
    }
}
