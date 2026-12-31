# Changelog

Pastry's own history. Flycut's, up to 1.9.7, is in
[that project's repository](https://github.com/TermiT/Flycut).

## 1.2.0 — unreleased

Your clippings in the terminal and in Shortcuts.

- **A command line tool.** `pastry list`, `pastry search terminal curl` and
  `pastry show 3` find and print what you copied, also while Pastry is not
  running, and with `--json` for scripts and assistants such as Claude. It
  never changes the history. Set it up under **Settings… › Command Line
  Tool**. It is off until you turn it on there, because every program you run
  can use it, and a history can hold passwords.
- **Actions for the Shortcuts app**: find clippings by text, app or date and
  hand them on, or delete them. Deleting asks first.

## 1.1.1 — 2026-12-30

Faster with long clippings. Nothing looks or works differently.

- **Searching is several times faster** in the menu and in the window when
  the clippings are plain text without accents or other special characters.
- **Stepping through the history no longer stutters** at a clipping with very
  long paragraphs: Pastry lays out only the lines you can see.
- Lists of clippings in Cyrillic, Chinese or Japanese appear faster.

## 1.1.0 — 2026-12-27

Room for a longer history, and a window to look at it.

- **A window for the history**, under **Open Pastry** in the menu or by opening
  the app again. It lists every clipping with the app it came from, shows the
  selected one in full, and searches text and app names together. Put a
  clipping on the clipboard without pasting it, delete it, or edit it: a
  password can go without the clipping going with it, from the clipboard as
  well if it is still there. Pastry has a Dock icon only while this window is
  open.
- **⌘Q asks while a window is open**, and offers to close only the window, so
  that Pastry goes on remembering what you copy. ⌘Q once more quits. Quit
  Pastry in its menu still quits at once.
- **Pastry can remember up to 1000 clippings**, up from 99. The default is 200
  instead of 40, which also applies to you if you never changed it. The number
  can now be typed in Settings as well as stepped.
- The history moved from a JSON file into a SQLite database, so copying
  something writes that one clipping instead of all of them. Your history
  comes along on the first launch, and the old file is deleted. Text you
  delete is overwritten in the database, not just forgotten.

## 1.0.0 — 2026-12-16

The whole history at once, and a version number that says the app is done.

- **All Clippings**, a new row under Clear All, acts on every clipping
  together. **Paste** puts them into the app you were typing in as one text,
  oldest first and one per line. **Export…** saves the same text to a file
  you pick. Both are greyed out while the history is empty. It replaces Merge
  All, which 0.2.0 removed: that one turned the joined text into a new
  clipping at the top of the history; this pastes or saves it and leaves the
  history as it was.
- The App Store build may now write to a file you choose in a save panel, and
  only that: Export… needs it, and the sandbox allowed no file access before.

## 0.2.1 — 2026-12-02

Pasting is now yours to turn off.

- **Choosing a clipping need not paste it.** A new setting in Settings →
  General, on by default, so nothing changes unless you turn it off. Off, a
  chosen clipping goes to the clipboard and stops there, for when the place it
  is going is not the place you are standing. With it off Pastry also stops
  asking for Accessibility permission, because it no longer needs one: there
  is no keystroke to send.

## 0.2.0 — 2026-12-01

Two fewer ways to do things, and a paste that goes where you meant it.

- **Merge All is gone.** It joined the whole history into one clipping. It
  came over from Flycut rather than being wanted, and went unused: what it
  cost was a menu row, a string in two languages, and — being the one other
  thing that wrote to the pasteboard — a share of the care that keeps writes
  from treading on one another. The rewrite exists to make the app smaller.
- **The number keys are gone from the bezel.** They jumped to one of the
  first ten clippings, but the bezel is walked with the hotkey's modifiers
  held — so tapping 3, 4 or 5 asked macOS for a screenshot instead, because
  the system's shortcut wins. The arrows, `j` and `k`, Home, End and the page
  keys reach every clipping without it.
- **A new icon.** A Danish pastry shaped like a clipboard, with a pair of
  scissors on the icing. The cupcake it replaces said nothing about what the
  app does.
- A clipping is no longer pasted into the wrong application. Choosing one can
  wait a moment while Pastry reads the clipboard first, and if you gave up
  waiting and switched to something else, the keystroke landed there. It is
  withheld now — the clipping is on the clipboard either way, so ⌘V puts it
  where you meant it to go.
- A clipboard read that never finishes can no longer stop pasting. Pastry
  reads the clipboard before writing to it, so a clipping copied a moment
  ago is kept rather than overwritten — but an application that never
  answered that read used to hold the paste open, and pasting and the bezel
  then stayed dead until Pastry was relaunched. The read now gets three
  seconds, after which the paste goes ahead without it — and the read runs
  on a queue of Pastry's own, so one unanswered read can no longer tie up
  the threads the rest of the app needs to do anything at all.
- A clipping copied in the moment before Pastry writes to the pasteboard is
  no longer lost. Choosing a clip replaces what is on the pasteboard, and
  anything copied since the last poll — up to half a second, longer if the
  copy was slow to read — went with it, never reaching the history. Pastry
  now reads the pasteboard before overwriting it, so that clipping is kept.
- Pasting the oldest clipping no longer loses it. With the history full and
  something copied a moment earlier, pasting from the bottom of the list let
  the new clipping in and pushed the one being pasted out — so it was pasted
  and then gone from the history. The clipping you choose is now kept, and
  still ends up at the top of the list where it belongs, whatever arrived
  while it was being pasted.

## 0.1.2 — 2026-12-01

German, and every string in one place.

- Pastry speaks German as well as English, and follows the language macOS is
  set to. There is nothing to choose in Settings.
- Counts read properly in both languages: one clipping and 40 clippings, ein
  Eintrag and 40 Einträge.
- Every piece of text the app shows now comes from `Localizable.xcstrings`
  instead of a literal in a view. The keys are technical — `menu.quit.label`,
  `settings.window.title` — so rewording a sentence is not a rename, and the
  tests fail if either language is missing a string or has lost a placeholder.
- The hotkey recorder no longer gets stuck. Starting a recording and then
  switching to the General tab took the control out of the window, which
  stopped it listening — but it came back still lit and still reading "Press
  a combination…", so it looked ready when it was not.
- A hotkey recording abandoned by closing the Settings window now ends with
  the window. It used to go on listening with nothing on screen, and the
  next key pressed anywhere in Pastry — walking the bezel with `j`, say —
  became the new hotkey without asking.
- Pastry stops watching the pasteboard while the displays are asleep, and
  picks it up again when they wake. It polls twice a second, and for an app
  that runs for weeks that was every hour nobody was at the machine.
  The cost is that a clip copied while the screen is off is not kept —
  whatever is on the pasteboard when it comes back still is.
- A clip copied while Pastry is part-way through reading an older one is no
  longer confused with it. Reading the pasteboard takes a moment — seconds,
  for a large clip arriving from another device — and a copy landing inside
  that moment could be captured under the wrong identity, or lost. Such a
  read is now discarded and the next one takes the new clip.

Nothing else about what Pastry does has changed.

## 0.1.1 — 2026-11-12

An icon of its own, and a menu that lines up.

- A new app icon: a cupcake in three-quarter view — paper case, a sliver of
  cake, three turns of piped frosting and a cherry. Drawn for this app rather
  than assembled out of symbols. The menu-bar glyph is unchanged; it is a flat
  monochrome template and always was a separate thing.
- The search field spans the width of the menu instead of stopping short of
  it.

Nothing about what Pastry does has changed.

## 0.1.0 — 2026-11-11

The first Pastry. A Swift rewrite of Flycut, built from nothing and carrying
over no Objective-C.

### What it does

- Remembers what you copy, newest first, skipping clippings an application
  marks as concealed.
- A menu-bar menu with the recent clippings and a search field to filter them.
  Choosing one pastes it where you were typing.
- A bezel on **⇧⌘V**: hold the modifiers and tap the key to walk back through
  the history, let go to paste. Arrows, `j`/`k`, the number keys, Home, End
  and the page keys all move; Return pastes, Delete removes, Escape dismisses.
- The hotkey is yours to change, in Settings › Hotkeys, and takes effect
  without a relaunch.
- Clear All and Merge All, the latter joining the whole history into one
  clipping.
- The history survives a relaunch, kept in a directory only you can read.
  Deleting anything reaches the disk at once rather than at the next quiet
  moment.
- Settings for how many clippings to remember and how many to show, and for
  launching at login.

### What it does not do, on purpose

No iCloud or cross-device sync, no favourites, no appearance settings, no iOS
app. Everything that was a preference in Flycut but had one sensible answer is
now that answer.

### Needs

macOS 26 or later, and Accessibility permission to paste for you. Without that
permission a chosen clipping still goes on the clipboard.
