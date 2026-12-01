import AppKit
import Carbon.HIToolbox

/// What a keystroke means to the bezel.
enum BezelAction: Equatable {
    case older
    case newer
    case tenOlder
    case tenNewer
    case first
    case last
    case paste
    case delete
    case cancel
    case preferences
    case ignored
}

/// Turns a keystroke into an action.
///
/// Takes the pieces of the event rather than an `NSEvent`, so every row of the
/// key table in the design spec is a plain test with no event loop involved.
enum BezelKeyMap {
    static func action(
        character: Character?,
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags,
        hotKey: HotKeyCombination
    ) -> BezelAction {
        // Tapping the hotkey's own key with part of its combination still
        // held walks one clip older. Never newer: a "shift reverses it" row
        // cannot work for a combination that contains shift, which ⇧⌘V does,
        // and the taps made with the whole combination held never arrive here
        // at all — Carbon swallows the registered combination and calls the
        // hotkey handler instead. What reaches this window is the tap made
        // after letting go of part of it, ⌘V with shift released. ↑, ← and k
        // are how the user walks back the other way.
        if keyCode == hotKey.keyCode, !modifiers.intersection(hotKey.modifiers).isEmpty {
            return .older
        }

        switch Int(keyCode) {
        case kVK_DownArrow, kVK_RightArrow: return .older
        case kVK_UpArrow, kVK_LeftArrow: return .newer
        case kVK_PageDown: return .tenOlder
        case kVK_PageUp: return .tenNewer
        case kVK_Home: return .first
        case kVK_End: return .last
        case kVK_Return, kVK_ANSI_KeypadEnter: return .paste
        case kVK_Delete, kVK_ForwardDelete: return .delete
        case kVK_Escape: return .cancel
        case kVK_ANSI_Comma where modifiers.contains(.command): return .preferences
        default: break
        }

        // The number row used to jump to one of the first ten clippings.
        // It is gone: the bezel is walked with the hotkey's modifiers held,
        // so those taps arrive as ⇧⌘3, ⇧⌘4, ⇧⌘5 — which are how macOS takes
        // a screenshot. A shortcut that fires the system's instead of its own
        // is worse than no shortcut, and the arrows, j/k, Home, End and the
        // page keys already reach every clipping.

        // Lowercased because with shift held, j arrives as "J".
        guard let character else { return .ignored }
        switch character.lowercased() {
        case "j": return .older
        case "k": return .newer
        default: return .ignored
        }
    }
}
