# A command line tool, and actions for Shortcuts

Target: **1.2.0**. Built after the template in the skill `app-cli`
(`~/.claude/skills/app-cli`), without its parts for Siri.

## 1. Goal

The history can be read in the terminal, by people and by agents such as
Claude, and used in the Shortcuts app.

### Not in scope

Changing the history from the terminal, and Siri: no phrases and no
`ToolIntent`.

## 2. The command

| Call | Prints |
| --- | --- |
| `pastry list [--limit n] [--json]` | the newest clippings, 20 unless told otherwise |
| `pastry search <words> [--limit n] [--json]` | the same, for the clippings the window's search finds |
| `pastry show <number\|id> [--json]` | the whole text of one clipping |
| `pastry --help`, `--version` | |

- **Numbers** are places in the history: 1 is the newest, also in the results
  of a search. They shift with everything that is copied, so the JSON has the
  clipping's `id` too, and `show` takes either.
- **`show` prints the text as it is**, without adding a line break, so that
  `pastry show 3 | pbcopy` gives back the same text. Only a terminal window
  gets one, or the prompt would follow the text, and there `show` leaves out
  control characters as well.
- **`list` and `search` print one line per clipping**, shortened, and without
  control characters: a clipping can contain sequences that change the
  terminal. The JSON has a longer `preview` and the size, not the text, which
  can be megabytes.
- Output is in English. Exit codes: 0 worked, 1 failed (also: no such
  clipping, access is off), 64 wrong usage, 130 cancelled or nobody reads on.
- Ctrl-C and `kill` end the command at once, unlike in our other apps'
  commands: it only reads, so there is nothing to finish.

### How it reads

The app's executable is the command; `Launcher` decides which one it is. It
reads `history.sqlite` itself, opened read-only, so it works while Pastry is
not running, and needs no connection to the app and no new entitlement. Both
have the same sandbox container in the App Store version.

It reads the ids of all clippings, but the texts only of those it shows or
searches: a full history can be hundreds of megabytes.

It never writes. The file only mirrors `ClipStore`, so the running app would
not notice a change and would write over it. Commands that change something
would need a connection to the app.

## 3. Access is off until the user turns it on

A clipboard history can contain passwords. macOS keeps other programs out of
the App Store version's container; the command opens a way in for every
program the user runs. So there is a switch, **off** by default, and while it
is off the command says where it is.

- `--help` and `--version` work without it.
- The switch is a file beside the history, not one of the app's settings.
  Every program can change those with `defaults write`, for a sandboxed app
  too. As a file it is as well protected as the history: whoever can turn it
  on could read the history anyway.
- It is no protection in the version from GitHub, which has no sandbox: there,
  any program of the user can read the file directly, as before.

It does not cover Shortcuts, where the user picks the actions.

## 4. Setting it up

A tab **Command Line Tool** in the Settings window: the switch, and the ways
to install the command. The main menu has **Install Command Line Tool…**,
which opens that tab. The template's separate window is left out: Pastry's
Settings are a window of its own already, and there would be two for the same
thing.

Three tabs need a wider window: they are in its title bar, and macOS hides
all of them if they do not fit. The window is as high as the tab, and never
lower than the first one.

## 5. Shortcuts

- **Find Clippings**, which the system makes from the entity `ClippingEntity`
  and its `EnumerableEntityQuery`: filter by text, application and date, sort,
  limit. Handed to another action, a clipping is its text.
- **Delete Clippings**, which asks first.

Both work on `ClipStore` in the running app, so the window and the menu follow.
The system starts Pastry in the background if necessary, and can ask before
the history has been read, so `ClippingActions` waits for that. Answering with
an empty history would be wrong, and deleting from one would lose the change.

The names of types, parameters and properties are stored in people's
shortcuts: once released, they stay.

The clippings are not indexed in Spotlight. `authenticationPolicy` on the
entity exists from the 27.3 SDK on, which CI and the release build do not use
yet; the action has it.

## 6. Delivery

Two pull requests. This one is the app. The second has the README, the
website and `llms.txt`, and is merged only after the release, or people would
look for a command they do not have.
