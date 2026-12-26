# A history window, and a database under it

Target: **1.1.0**. Supersedes two parts of
[the rewrite's design](2026-11-11-pastry-swift-rewrite-design.md): "no main
window" in its architecture section, and §7, Persistence.

## 1. Goal

Pastry gets a window for the whole history: a list on the left, the selected
clipping on the right. It is for the things the menu and the bezel are too
small for:

- finding a clipping by its text or by the application it came from;
- putting an old one, say number 17, back on the clipboard;
- deleting a single one;
- editing one: fixing two characters before using it, or taking a password
  out of a clipping worth keeping.

Pastry stays an unobtrusive menu-bar app by default. The Dock icon is there
only while the window is.

### Not in scope

iCloud sync, images or rich text, favourites, an "always in the Dock" setting,
undo for deletions, and any change to how the menu's search or the bezel work.

## 2. Decisions

| Question | Decision |
| --- | --- |
| Storage | SQLite, through the system's `SQLite3`. No third-party dependency |
| History size | up to 1000; default 200 where nothing was ever set |
| Editing | overwrites the clipping; its application and date stay |
| Edited text still on the clipboard | replaced there too |
| Putting back | one action: on the clipboard, and to the top of the history |
| Deleting | no confirmation, as in the bezel |
| Closing the window | leaves Pastry running; ⌘Q asks whether to quit or only close the window |
| Delivery | two pull requests: the database, then the window |

Two alternatives were considered and set aside:

- **JSON, as today.** Fast enough for 1000 text clippings (4 ms to save 1000
  of 500 bytes, 74 ms with five of 5 MB among them), but it rewrites
  everything for every change. SQLite was chosen for the room it leaves.
- **`sqlite-data`, as in the time tracker.** Worth its dependency for iCloud
  sync, which is not planned. The row ids are UUIDs, so adopting it later
  would not need new identities.

## 3. Identity

Today a clip *is* its text: `remove`, `moveToTop` and `firstIndex(of:)` all
look it up that way. An edit changes the text, so that no longer works.

- `Clip` gets `let id: UUID`.
- `remove`, `moveToTop` and `firstIndex(of:)` go by `id`.
- `add(_:)` still deduplicates by text. When the text is already there, the
  existing `id` is kept and takes the new application and date, so a selection
  in the window survives copying the same text again.

`ClipStore` gains one operation:

    func replaceText(of clip: Clip, with text: String)

- Position, application and date stay.
- If another clip already has exactly the new text, that other one is removed.
- Text that is blank or only whitespace is refused, by the rule `add` uses.
- If the clip has been trimmed or cleared away in the meantime, the edited
  version is inserted at the top. Losing what the user just typed is worse
  than bringing back a clip.

`ClipStore` becomes `@Observable` so the window follows it. `rememberCount` is
`@ObservationIgnored`: its `didSet` assigns to itself, which is safe only on a
plain stored property.

## 4. Storage

### 4.1 Shape

The list in memory stays the source of truth while Pastry runs, and
`ClipStore` keeps every rule about it. The database mirrors it.

`HistoryDatabase` replaces `HistoryStore`, `HistoryFile` and `DebouncedSaver`:

    func load() -> [Clip]
    func save(_ clips: [Clip])

`save` compares the list with what it last wrote and writes only the
difference, in one transaction. The store therefore does not have to describe
its changes, and a write that failed is repaired by the next one, because the
difference is still there. The rule to test is: after `save(x)`, a fresh
`load()` returns `x`.

Every change is saved at once, on the main actor, in order. There is no
debounce and so nothing pending at quit, and `ClipStore.Urgency` goes away.
The reason for staying on one actor is unchanged: writes cannot land out of
order.

A thin `SQLiteConnection` wraps the C interface (open, execute, prepare, bind,
step) and is the only file importing `SQLite3`. Values are always bound, never
put into SQL text.

### 4.2 Schema

`~/Library/Application Support/Pastry/history.sqlite`, `user_version` 1:

    CREATE TABLE clip (
        id           TEXT PRIMARY KEY NOT NULL,
        text         TEXT NOT NULL,
        appName      TEXT,
        appBundleURL TEXT,
        date         REAL NOT NULL,
        rank         INTEGER NOT NULL
    );

`rank` is the order: highest first. A clip moved or added to the top gets the
highest rank plus one, so that is a one-row write. If the order ever changed
in another way, `save` renumbers as many rows as it takes.

### 4.3 Deleted text

`PRAGMA secure_delete = ON` overwrites deleted and replaced text inside the
file, and `journal_mode = DELETE` keeps no write-ahead log in which old text
could linger. The rollback journal exists only during a transaction.

The limit of this, which the privacy page must not overstate: it covers
Pastry's own file. It does not reach backups, or blocks the file system has
already released.

Permissions stay as they are: the directory 0700, the file 0600.

### 4.4 Moving from `history.json`

On a launch where the database does not exist yet, or has `user_version` 0
because an earlier attempt was cut short:

1. Rename `history.json` to `history.imported.json` and read it through a
   separate `LegacyClip` type; each clip gets a new `id`. `Clip` itself no
   longer needs `Codable`.
2. Create the table, insert everything and set `user_version`, in one
   transaction.
3. Only after the commit, delete `history.imported.json`. Left behind, it would keep
   every password the user later edits out.

A crash before the commit leaves no version set, and the next launch starts
over. If only the deletion failed, the next launch sees a finished database
and deletes the file without importing it again. A `history.json` found beside
a finished database is from going back to 1.0.0 since; it is left alone.

A `history.json` that cannot be read is renamed to `history.unreadable.json`
and kept, and Pastry starts empty.

### 4.5 When the database cannot be used

- **Damaged:** renamed to `history.damaged.sqlite`; Pastry starts with a new
  one. If the damage shows only on a write, the new one gets the clips in
  memory. Clear All deletes this file and every old JSON file.
- **Cannot be opened for another reason, or has a newer `user_version`:**
  Pastry starts empty, runs from memory for this session and writes nothing.
  Opening it later and saving the difference against an empty list would delete the
  history.
- **A write fails:** logged, and retried by the next change and at quit.

Logs carry SQLite's result code, never SQL or clipping text.

## 5. The window

### 5.1 Opening, closing, the Dock

`HistoryWindowController` owns an `NSWindow` hosting SwiftUI, as
`PreferencesWindowController` does, with `sceneBridgingOptions` for the
toolbar and title. Not a SwiftUI `Window` scene: `openWindow` is reachable
only from a view that already exists, and Pastry starts without one.

It opens from:

- **Open Pastry** / **Pastry öffnen**, a new menu row above Settings…;
- starting Pastry again while it is running, and clicking its Dock icon
  (`applicationShouldHandleReopen`).

It does not open at launch or at login. Size and position are remembered.

`DockPresence` sets the activation policy: `.regular` before the window is
shown, `.accessory` when it closes. A minimised window still counts as open.
The Settings window alone does not bring up a Dock icon.

### 5.2 The main menu

With a Dock icon comes a menu bar, which nobody has seen in Pastry so far:

- **Settings…** has to open Pastry's own window. SwiftUI's default would open
  the empty `Settings` scene.
- **About Pastry** does what the status menu's row does.
- **Edit** is the standard menu, which editing needs for undo and paste.
- A **Clipping** menu carries the three actions below with their shortcuts.

### 5.3 List

Newest first, in the order of the history. Each row shows the application's
icon, up to two lines of text, the application's name and when it was copied.
Rows read a bounded prefix, as menu rows do, so megabytes of text cost nothing.

- Opening the window selects the newest clipping.
- A new copy appears at the top and does not move the selection.
- After a deletion the next clipping down is selected, or the one above if it
  was the last.

An unknown application gets a generic icon and "Unknown application". So does
one whose bundle has gone, except that its name is still shown.

### 5.4 Search

A search field in the toolbar, focused by ⌘F. The query is split at spaces, and
every word has to occur in the text **or** the application's name, ignoring
case and accents. "terminal curl" finds curl commands copied from Terminal.

It runs off the main actor, and a new keystroke cancels the search before it.
If the selected clipping is not among the results, the first result is
selected. No results shows a plain "nothing found" state.

The menu's own search is unchanged and still looks at text only.

### 5.5 Detail and actions

Above the text: icon, application, date and time copied, number of characters.
The text itself is an `NSTextView`, read-only until editing starts. It is plain
text in every respect: no smart quotes, dashes, replacements or spelling
corrections, because clippings are often code.

| Action | Shortcut | What it does |
| --- | --- | --- |
| Put on Clipboard / In die Zwischenablage | ⌘C in the list | writes the clipping and moves it to the top; pastes nothing |
| Edit / Bearbeiten | ⌘E | makes the text editable |
| Delete / Löschen | ⌫ in the list | removes the clipping |

⌘C inside the text copies the selected text as anywhere else, and becomes a new
clipping from Pastry.

Putting on the clipboard goes through `ClipboardMonitor.write`, so it is not
captured again, and promotes the clip before and after for the reason
`ClipChoice.choose` gives. It does nothing while a paste is in flight, because
the paste's ⌘V would then type the wrong text.

### 5.6 Editing

While editing, the toolbar shows **Save** (⌘S) and **Cancel** (Escape) in place
of the three actions. Save is off while the text is blank.

Selecting another clipping, closing the window or quitting with unsaved changes
asks: Save, Discard or Cancel. Without changes, editing just ends.

**The clipboard follows.** If the text being edited is what the clipboard holds
right now, saving replaces it there as well; otherwise the password would still
be one ⌘V away. `ClipboardMonitor` remembers the text belonging to the last
change it saw, so it can usually answer without a read. After a launch it does
not know yet and reads once. If something else has been copied since, the
clipboard is left alone.

## 6. Pasting while the window is open

`Paster` hands focus back with `NSApp.hide(nil)`. With the window open that
would make it vanish on every paste from the menu or the bezel.

- Window open, another application in front: Pastry activates that application
  instead of hiding itself. The window stays where it was.
- Window open and Pastry itself in front: the clipping goes on the clipboard
  and nothing is typed. There is no other application the user meant.
- Window closed: exactly as today.

## 7. Settings

The one range for both counts becomes two: 1 to 1000 for remembering, 1 to 99
for the menu, which has to fit on a screen. Remembering gets a number field
beside its stepper, clamped to the range.

The default rises from 40 to 200. It applies wherever no value was ever set,
including existing installations; a stored value stays.

"All Clippings → Paste" keeps pasting the whole history, which can now be 1000
clippings.

## 8. Text outside the app

Everything new in English and German. To be corrected, because each says there
is no window, no Dock icon or a JSON file: `README.md`, `review-notes.txt`,
`metadata.md`, `metadata-de.md` and the support page. The privacy page gets the
wording from 4.3. The store listing gets a screenshot of the window, taken with
made-up clippings.

1.1.0 is not submitted while 1.0.0 is still in review.

## 9. Testing

Unit tests, with Swift Testing as today:

- **Store:** identity by `id`; the `id` surviving a repeated copy; every rule of
  `replaceText`.
- **Database**, against a temporary directory: `save` then `load` after adding,
  moving, editing, trimming and clearing; only changed rows written; a failed
  write repaired; edited and deleted text no longer in the file's bytes;
  permissions.
- **Moving:** a real 1.0.0 file; a second launch; an unreadable file; a crash
  before the commit; a deletion that failed.
- **Search:** several words, application names, case and accents, a clip without
  an application.
- **Window model:** selection after deleting, searching and copying; leaving an
  edit with and without changes.
- **Clipboard on save:** still the old text, something newer, unknown after a
  launch.
- **Paster:** the three cases in section 6.
- **Dock:** the policy for open, minimised, closed, and Settings alone.

By hand, because AppKit does not show it to a test:

- the Dock icon and menu bar appearing and going away;
- the status menu's search field and the bezel while the window is open;
- a paste into TextEdit with the window open;
- the toolbar bridged from SwiftUI, and ⌘C in the list against ⌘C in the text;
- a clipping of 5 MB: saving it, showing it, editing it;
- all of it once in the sandboxed App Store build.

## 10. Order of work

1. **Database.** Sections 3, 4 and 7. Nothing to see except the higher limit.
2. **Window.** Sections 5, 6 and 8. It starts with a throwaway check of the
   three things not yet proven here: the bridged toolbar, switching the
   activation policy, and handing focus back without hiding.
