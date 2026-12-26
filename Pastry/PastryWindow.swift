import AppKit

/// Answers ⌘W and ⌘Q itself.
///
/// SwiftUI adds File › Close only once a menu has been opened, and until then
/// the shortcut would do nothing. ⌘Q would quit at once until then, because
/// SwiftUI puts Pastry's own Quit into the menu just as late.
final class PastryWindow: NSWindow {
    var onQuit: () -> Void = { NSApp.terminate(nil) }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // First, so that the recorder in Settings can still be given either.
        if super.performKeyEquivalent(with: event) { return true }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard modifiers == .command else { return false }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "w": performClose(nil)
        case "q": onQuit()
        default: return false
        }
        return true
    }
}
