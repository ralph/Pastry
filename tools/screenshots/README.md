# Reshooting the menu screenshots

The App Store set and the two pictures on the site are real captures of the
shipped app, so anything that changes the menu — a row added or taken away, a
new piece of chrome — makes them wrong and they have to be taken again.

Everything here exists because the menu cannot be photographed on its own:
`screencapture -l` renders a window's vibrancy as flat grey, so the menu has
to be caught in a full-screen capture, over something real, and cut out
afterwards.

## What is automated and what is not

`compose.py` does the parts that are arithmetic. The capture in the middle is
a few lines of shell, below, because it drives a live screen.

The shot being replaced is the script's *reference*: everything outside the
menu — the gradient, the headline, the scissors in the menu bar — is carried
over from it unchanged. That is what keeps a reshot screenshot from drifting
away from the ones beside it on the store page, and it means the headline
needs no fonts and the menu bar needs no cleaning up.

## 1. A throwaway home

The app keeps its history in `~/Library/Application Support/Pastry`, so the
shots are taken of a history that is not the user's. It is a database since
1.1.0, but the first launch still imports the `history.json` of the versions
before, and that is what the script writes. First launch only: for another
history, start from an empty home.

```bash
RIG=/tmp/pastry-shots
python3 tools/screenshots/compose.py history \
  --out "$RIG/home/Library/Application Support/Pastry/history.json"
```

`HOME` alone does **not** redirect it — `FileManager.urls(for:
.applicationSupportDirectory, …)` resolves the real home regardless.
`CFFIXED_USER_HOME` does, and it takes the preferences with it, so the demo
instance cannot write to the real ones either.

Note how little stands between that `--out` and the real history: one missing
`$RIG`. So `history` refuses the real path outright, and refuses to replace
any file that is already there without `--force`.

## 2. A backdrop

```bash
python3 tools/screenshots/compose.py backdrop docs/appstore/screenshots/01-menu.png \
  --out "$RIG/backdrop.png" --screen 2940x1912
swiftc -O -o "$RIG/backdrop" tools/screenshots/backdrop.swift
```

`--screen` is the screen's size in **pixels**, not points: a 1470×956 display
at 2x is 2940×1912. It has to be at least 2160×1350, because that is the region
the finished 2880×1800 shot is scaled up from.

The backdrop sits just below the menu bar and above every ordinary window, so
nothing of the user's is on screen while the capture is taken and nothing has
to be closed first. It covers **every** display, not only the one the shot is
taken on: `screencapture` writes a file per display, so an uncovered second
screen would be photographed along with everything on it.

It also takes the whole screen and ignores the mouse, so while it is up there
is nothing to click and nothing to drag it out of the way by. It therefore
quits by itself after two minutes — raise that with `--seconds` when working
by hand, and **kill it by the PID you started it with**, never by a pattern
match on its path: started as `./backdrop` its command line says `./backdrop`,
and a `pkill -f "$RIG/backdrop"` matches nothing, reports success, and leaves
the screen covered.

## 3. The capture

```bash
CFFIXED_USER_HOME="$RIG/home" /Applications/Pastry.app/Contents/MacOS/Pastry \
  -AppleLanguages '(en)' -AppleLocale en_US & DEMO=$!
"$RIG/backdrop" "$RIG/backdrop.png" & BACKDROP=$!
sleep 3
osascript <<EOF
tell application "System Events"
  repeat with p in (every process whose name is "Pastry")
    if (unix id of p) is $DEMO then click menu bar item 1 of menu bar 2 of p
  end repeat
end tell
EOF
sleep 1.5
screencapture -x -t png "$RIG/raw-menu.png"
osascript -e 'tell application "System Events" to keystroke "re"'
sleep 1.2
screencapture -x -t png "$RIG/raw-search.png"
osascript -e 'tell application "System Events" to key code 53'
kill $DEMO $BACKDROP
ps -o pid=,command= -ax | grep "[b]ackdrop"   # must print nothing
```

Four things that are easy to get wrong:

- **The language.** The app follows the system, so on a German Mac the English
  shots need `-AppleLanguages '(en)'`. The same switch is how a German set
  would be taken without changing the system language.
- **Which Pastry.** The user's own copy is usually running, and both instances
  answer to the name "Pastry": `every process whose name is "Pastry"` filtered
  on `unix id` picks the right one, where `first process whose unix id is …`
  quietly picks the wrong one and photographs the user's clipboard.
- **Where the keystrokes go.** They go to whatever has focus, which is the open
  menu — and the frontmost *application* is still whatever it was, so checking
  that first proves nothing. Type only after the click has opened the menu, or
  the filter lands in somebody else's window.
- **The second scissors.** Two instances put two icons in the menu bar. It does
  not matter: the whole strip comes from the reference anyway.

**If the scissors are not in the menu bar**, there is nothing to click. macOS
hides the icons that do not fit beside the notch, and a second Pastry is the
first to go: `menu bar 2` is then missing altogether. Shots 1 and 3 for 1.1.0
were taken from a throwaway copy of the source that opens its own menu, with
`statusMenu.menu.popUp(positioning: nil, at: NSPoint(x: 822, y: 917), in: nil)`
in place of both the click and the button's `performClick`. It is the same menu
in the same place under the bar. Four points higher and it loses its bottom
margin.

And check the screen is yours again by listing the process, not by re-running
the pattern you killed with: a pattern that matched nothing kills nothing and
then reports that nothing is running.

## 4. The finished shots

```bash
python3 tools/screenshots/compose.py compose "$RIG/raw-menu.png" \
  docs/appstore/screenshots/01-menu.png --out "$RIG/01-menu.png"
python3 tools/screenshots/compose.py site "$RIG/raw-menu.png" \
  site/assets/shot-menu.webp --out "$RIG/shot-menu.png" --at 1404,0
cwebp -q 90 "$RIG/shot-menu.png" -o site/assets/shot-menu.webp
```

`compose` finds its own crop — the menu opens wherever the other menu bar icons
leave the status item, which is not ours to choose, so the crop is the one that
makes the rows above the search field land on the reference's. It prints the
offset it picked and how close the match is; a mean difference of a few units
out of 255 is the dither and the rescaling, and anything much larger means it
matched the wrong thing. The search takes minutes. When you know where the menu
was, pass the crop with `--at` instead: the menu's left edge belongs at x = 1570
in shot 1 and x = 1588 in shot 3, right under the scissors.

`site` cannot do the same, because its crop is the capture at its own scale and
has no second copy of the menu to line up with. `--at` is the top-left corner
of the crop in the capture; read it off `compose`'s offset the first time, or
measure it against the picture being replaced.

Then, before committing or uploading, run the PNGs through **ImageOptim** —
around 12% off these, losslessly. It leaves WebP alone, which `cwebp -q 90`
has already handled.

## The windows, shots 4, 5 and 6

These three need no backdrop. The history window is nearly opaque, so
`screencapture -l` gets it right, alone and with its shadow, whatever is
behind it. Its first clipping is the one it opens on, which is what `--first`
is for: `code` for shot 5, `login` for shot 6.

```bash
python3 tools/screenshots/compose.py history --language de --first code \
  --out "$RIG/window/Library/Application Support/Pastry/history.json"
CFFIXED_USER_HOME="$RIG/window" /Applications/Pastry.app/Contents/MacOS/Pastry \
  -AppleLanguages '(de)' -AppleLocale de_DE & DEMO=$!
# Open the window from the menu. For shot 6, press ⌘E and select the password.
screencapture -x -l "$WINDOW_ID" "$RIG/raw-window.png"
kill $DEMO

swiftc -O -o "$RIG/headline" tools/screenshots/headline.swift
python3 tools/screenshots/compose.py panel docs/appstore/screenshots/01-menu.png \
  --out "$RIG/panel.png" --region 2880x1800 --align center \
  --head-top 170 --sub-top 325 --renderer "$RIG/headline" \
  --head "Alles auf einen Blick." --sub "…"
python3 tools/screenshots/compose.py window "$RIG/raw-window.png" "$RIG/panel.png" \
  --out docs/appstore/screenshots/de/05-window.png
```

`$WINDOW_ID` is the window's `kCGWindowNumber`, from `CGWindowListCopyWindowInfo`
filtered on `$DEMO`'s process id. The window has to be the active one, or its
three buttons are grey. The words are in `docs/appstore/metadata.md` and
`metadata-de.md`.

Shot 4 is Settings, taken the same way, with `--head-top 283 --sub-top 470` for
the panel and `--scale 15/14 --top 601` for the window. **Launch Pastry at
login** shows what macOS says about the copy being photographed, and is off for
one that is not a login item. A user finds it on, so the throwaway copy answers
yes there rather than being registered on the Mac it is photographed on.

## The headlines, for a set that has no reference

A reshoot copies the headline from the shot it replaces and needs none of
this. A *new* set — a new language, a new shot — has to typeset it, so here is
what the existing ones are, measured off `01-menu.png` rather than guessed at
a second time:

| | |
| --- | --- |
| Typeface | the system font, i.e. SF Pro. Nothing else heavy is installed here |
| Weight | black (`NSFont.systemFont(ofSize:weight: .black)`) |
| Size | ~45pt drawn at 2x, so ~90px |
| Tracking | about −2.25pt |
| Colour | the menu's own text colour on the gradient |
| Left edge | x = 191 in the finished 2880×1800 image |
| Cap top | y = 745, second line 130px below the first |
| Measures | line 1 of shot 1 is 920×86px, line 2 is 605×84px |

Match the cap height and the left edge and it sits where the others do; the
exact size and tracking matter less than those two. The subtitle under it is
the same face at a regular weight.

## What App Store Connect checks

- **2880×1800**, one of four sizes it accepts for Mac.
- **No alpha channel.** A `screencapture` always has one, every pixel of it
  opaque, and Connect rejects the file anyway. `compose` strips it.
- Screenshots are **per localization** and are not inherited, so a German
  listing needs its own set, taken the same way with `-AppleLanguages '(de)'`
  and a German demo history.
