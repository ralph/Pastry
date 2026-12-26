# History database: plan

**Goal:** the history lives in SQLite, holds up to 1000 clippings, and clips
have an identity that survives an edit. First of two pull requests for
[the history window](../specs/2026-12-26-history-window-design.md); this one
covers its sections 3, 4 and 7. The window gets its own plan.

**Constraints:** macOS 26, Swift 6, no third-party dependency. Clipping text
never reaches the log. The user's history must not be lost on the way over.

## Tasks

Each ends with a green test run and a commit.

1. **Identity.** `Clip` gets `id: UUID` and stops being `Codable`. `ClipStore`
   goes by `id` in `remove`, `moveToTop` and `firstIndex(of:)`; `add` still
   deduplicates by text and keeps the existing `id`. New:
   `replaceText(of:with:)`.
   Files: `Clip.swift`, `ClipStore.swift`, `ClipFixtures.swift` (an id derived
   from the text, so suites can go on naming a clip by its text).
2. **SQLite.** `SQLiteConnection.swift`, the only file importing `SQLite3`:
   open, execute, bound statements, rows, transactions. Text is bound with its
   length, because a clipping can contain a NUL.
3. **Database.** `HistoryDatabase.swift` with `load()` and `save(_:)`;
   `LegacyHistory.swift` for `history.json`. Dates are stored as seconds since
   the reference date, which is what `Date` holds, so they come back exactly.
4. **Switch over.** `AppDelegate` saves on every change and at quit.
   `HistoryStore`, `HistoryFile`, `DebouncedSaver`, `ClipStore.Urgency` and
   their tests go.
5. **Limits.** `Preferences.rememberRange` 1...1000 and `displayRange` 1...99,
   default 200, a number field in Settings. README and CHANGELOG.

`@Observable` on `ClipStore` waits for the window, which is its first reader.

## Checked by hand

- A copy of a real 1.0.0 `history.json` moves over, and the file is gone.
- Typing "100" into the number field does not trim the history to 1 on the way.
- 1000 clippings: copying, the menu and the bezel feel as before.
