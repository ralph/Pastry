# History window: plan

**Goal:** a window on the history: list, search, detail, and put on the
clipboard, edit and delete. Second of two pull requests for
[the history window](../specs/2026-12-26-history-window-design.md); this one
covers its sections 5, 6 and 8 and builds on the
[database](2026-12-26-history-database.md).

## What the throwaway check showed

A small agent app, run on macOS 27 and thrown away:

- `NSHostingController.sceneBridgingOptions` puts the SwiftUI toolbar, the
  sidebar button and the title into an `NSWindow`, and the toolbar follows the
  state of the view.
- `.regular` before showing and `.accessory` after closing works, repeatedly.
  Closing gives up the front by itself.
- `NSRunningApplication.activate()` returns the front within 200 ms, and the
  window stays visible.
- `copy:` from the list reaches the window's delegate. So ⌘C needs no command
  of its own: in the text the text view answers it, in the list the window.

## Tasks

Each ends with a green test run and a commit.

1. **Clipboard and paste.** `ClipboardMonitor` remembers the text of the last
   change and gets `replace(_:with:)`. `Paster.paste` gets `typing:`, so that
   putting a clip on the clipboard holds the same claim a paste does, and hands
   the target to `yieldFocus`.
2. **Model.** `HistoryModel`: selection, search off the main actor, draft,
   leaving a draft. `ClipStore` becomes `@Observable`. `ClipSearch` matches.
3. **Window.** `HistoryWindowController`, `HistoryView`, `ClipTextView`,
   `DockPresence`, the menu row, the main menu, the strings.
4. **Texts.** README, CHANGELOG, support and privacy pages, store texts.

## Decided on the way

- A draft is compared with the original only when it is being left, not on
  every keystroke: for a clipping of several megabytes that would be felt.
- While a draft is open the detail shows the draft, whatever the list selects.
  So the selection can move before the question about unsaved changes is
  answered, and move back on Cancel.
- Quitting waits for the clipboard to be replaced, for a few seconds at most.
