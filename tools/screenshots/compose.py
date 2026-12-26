#!/usr/bin/env python3
"""Build App Store and site screenshots from a live capture of the menu.

Four steps, each its own subcommand, because the capture itself happens on a
screen the script cannot drive:

    history   -> the demo clippings the shots show
    backdrop  reference.png            -> backdrop.png, to put on the screen
    (capture by hand: see README.md)   -> raw.png
    compose   raw.png reference.png    -> 2880x1800 App Store screenshot
    site      raw.png reference.webp   -> the tighter crop the site uses

A reference is the shot being replaced. Everything outside the menu — the
gradient, the headline, the scissors in the menu bar — is carried over from it
unchanged, so a reshoot of one screenshot cannot drift away from the three
beside it on the store page.

Needs ImageMagick (`magick`) on PATH. Nothing else.
"""

import argparse
import json
import re
import subprocess
import sys
import tempfile
import time
from fractions import Fraction
from pathlib import Path

# Ten clippings that fill the menu without saying anything about anyone. The
# lengths are load-bearing: the first, third, fourth, fifth and ninth run past
# the forty characters a row shows, so the shots demonstrate the ellipsis, and
# exactly five of them contain "re", which is what the filtered shot types.
# The bezel shows a clipping whole, so one of them has to be more than a line
# or that shot is a mostly empty card. Collapsed to a single line for a menu
# row it reads the same as the one-line version did, so shots 1 and 3 are
# unchanged by it.
PREVIEW_TEXT = """func previewText(for clip: Clip) -> String {
    let head = text.prefix(previewLength)
    guard head.endIndex < text.endIndex else {
        return text
    }
    return String(head) + "\u2026"
}"""

DEMO_CLIPS = [
    ("https://developer.apple.com/design/human-interface-guidelines/menus", "Safari", 4),
    ("git rebase --interactive origin/main", "Terminal", 11),
    (PREVIEW_TEXT, "Xcode", 23),
    ("Rehearsal moved to Thursday, 19:00. Bring the score.", "Messages", 47),
    ("The signed copy is attached — let me know if anything reads wrong.", "Mail", 68),
    ("Table booked for four at eight.", "Notes", 95),
    ("xcrun stapler validate Pastry-0.1.0.dmg", "Terminal", 140),
    ("rgba(126, 87, 194, 0.18)", "Xcode", 185),
    ("It remembers what you copy, and gives it back when you need it.", "Notes", 240),
    ("CGEventPost(kCGHIDEventTap, event)", "Xcode", 310),
]

# The German set is not a translation of the English one. Shot 3 types a
# query, and what makes that shot work is how much of the list it leaves
# standing: five of these ten contain "er", as five of the ten above contain
# "re". The lengths are picked the same way, and so that none of them is
# cut mid-space.
DEMO_CLIPS_DE = [
    ("https://developer.apple.com/design/human-interface-guidelines/menus", "Safari", 4),
    ("git rebase --interactive origin/main", "Terminal", 11),
    (PREVIEW_TEXT, "Xcode", 23),
    ("Probe ist auf Donnerstag verschoben, 19:00 Uhr.", "Messages", 47),
    ("Die unterschriebene Fassung hängt an, sag kurz Bescheid.", "Mail", 68),
    ("Tisch für zwei um acht gebucht.", "Notes", 95),
    ("xcrun notarytool submit Pastry-0.2.0.dmg", "Terminal", 140),
    ("rgba(126, 87, 194, 0.18)", "Xcode", 185),
    ("Pastry merkt sich, was du kopierst, und gibt es dir zurück.", "Notes", 240),
    ("CGEventPost(kCGHIDEventTap, event)", "Xcode", 310),
]

# What the history window's two shots open on, put in front of the ten: the
# window selects the newest clipping, so whatever is first is what the detail
# shows. The code fills it for shot 5. Shot 6 takes the password out of this
# one; it is made up, and `example.com` is nobody's.
LOGIN = {
    "en": "Host: db.example.com\nUser: bakery\nPassword: c1nnam0n-r0ll\nDatabase: orders",
    "de": "Host: db.example.com\nBenutzer: bakery\nPasswort: z1mtschn3cke\nDatenbank: orders",
}

DEMO_APPS = {
    "Safari": "/Applications/Safari.app",
    "Terminal": "/System/Applications/Utilities/Terminal.app",
    "Xcode": "/Applications/Xcode.app",
    "Messages": "/System/Applications/Messages.app",
    "Mail": "/System/Applications/Mail.app",
    "Notes": "/System/Applications/Notes.app",
}

# As a German Mac names them, which is the name Pastry stores.
APP_NAMES_DE = {"Messages": "Nachrichten", "Notes": "Notizen"}

# Foundation counts from 2001-01-01, and a Clip's date is encoded with the
# default strategy, which is that count as a plain number.
REFERENCE_DATE = 978307200

# A Mac screenshot has to be one of four sizes and 2880x1800 is the one this
# app uses. The screen it is captured on is smaller than that in points, so the
# capture is cropped to 2160x1350 and scaled up by 4/3 — which is why the
# backdrop has to be squashed by the same factor first (see `backdrop`).
FINAL = (2880, 1800)
SCALE = 4 / 3
CROP = (int(FINAL[0] / SCALE), int(FINAL[1] / SCALE))  # 2160 x 1350

# Rows of the finished image that come from the reference rather than the
# capture: the menu bar, which a real screen fills with other apps' icons.
# The reference has the same strip already cleaned down to pure gradient with
# the scissors left in place.
BAR_ROWS = 80
# Columns left of the menu, which hold the headline. Also from the reference.
HEADLINE_COLS = 1400

SRGB = "/System/Library/ColorSync/Profiles/sRGB Profile.icc"


def run(*args):
    """One ImageMagick call, with its own complaint repeated if it fails.

    A run is twenty-odd of these and the alignment pass is hundreds, so a
    failure that carries only an exit status is a failure you have to go and
    reproduce by hand to learn anything about.
    """
    done = subprocess.run(["magick", *map(str, args)], capture_output=True, text=True)
    if done.returncode != 0:
        message = done.stderr.strip() or f"magick exited {done.returncode}"
        raise SystemExit(f"magick {' '.join(map(str, args))}\n{message}")
    return done.stdout


def magick(*args):
    return run(*args)


def size(path):
    w, h = run("identify", "-format", "%w %h", path).split()
    return int(w), int(h)


def to_srgb(src, dst):
    """A capture carries the display's profile; the shots on the store do not.

    Converting rather than stripping is what makes the gradient in a new shot
    identical to the gradient in an old one, down to a unit or two of dither.
    """
    magick(src, "-profile", SRGB, "-strip", dst)


def gradient_column(reference, out, samples=221):
    """The reference's gradient, as one column, free of its dither.

    Sampled from the right edge, which is clear of the menu in every shot, and
    averaged in linear light so the mean is the colour the eye would call the
    average rather than the one the encoding happens to land on.
    """
    w, h = size(reference)
    x = w - samples - 60
    magick(reference, "-crop", f"{samples}x{h}+{x}+0", "+repage",
           "-colorspace", "RGB", "-resize", f"1x{h}!", "-colorspace", "sRGB",
           "-depth", "16", out)


def read_column(path):
    txt = run(path, "txt:")
    header, *lines = txt.splitlines()
    # "# ImageMagick pixel enumeration: 1,1800,0,255,srgb". The scale is 255
    # or 65535, depending on ImageMagick's version and on what the column
    # happens to hold; everything after this counts to 65535.
    scale = 65535 / int(header.split(",")[-2])
    rows = {}
    for line in lines:
        m = re.match(r"\s*0,(\d+):\s*\(([\d.]+),([\d.]+),([\d.]+)", line)
        if m:
            rows[int(m.group(1))] = tuple(float(m.group(i)) * scale for i in (2, 3, 4))
    return [rows[y] for y in sorted(rows)]


def extrapolate(values, samples=300):
    """Carries the gradient past the bottom of the reference.

    Only needed for the rows below the crop, which are thrown away again; they
    exist so that nothing on the screen gives away where the backdrop ends
    while the capture is taken.

    The line is fitted over the last `samples` rows, counted from the end
    rather than from a fixed row, so a reference shorter than that — the
    site's own crop, say — fits over what it has instead of dividing by an
    empty range.
    """
    if len(values) < 2:
        raise SystemExit(f"the reference is {len(values)} rows tall; "
                         "there is no gradient to read from it")
    fit_from = max(0, len(values) - samples)
    fit = []
    for channel in range(3):
        ys = range(fit_from, len(values))
        xs = [values[y][channel] for y in ys]
        n = len(xs)
        my = sum(ys) / n
        mx = sum(xs) / n
        slope = (sum((y - my) * (x - mx) for y, x in zip(ys, xs))
                 / sum((y - my) ** 2 for y in ys))
        fit.append((my, mx, slope))

    def at(y):
        if y < len(values):
            return values[y]
        return tuple(min(65535.0, max(0.0, mx + slope * (y - my)))
                     for my, mx, slope in fit)

    return at


def cmd_history(args):
    """Writes the demo history the shots are taken of.

    Dated from now rather than committed with fixed dates, because the bezel
    shows how long ago a clipping was copied and a stored date would read as
    years old by the next reshoot.
    """
    out = Path(args.out).expanduser()
    # The path this wants differs from the user's own clipboard history only
    # by the home directory in front of it, and the one in the README is that
    # shape, so losing the prefix points this straight at their file.
    real = Path.home() / "Library/Application Support/Pastry/history.json"
    if out.resolve() == real.resolve():
        raise SystemExit(f"{out} is the real clipboard history, not a demo one. "
                         "Point --out inside a throwaway home.")
    if out.exists() and not args.force:
        raise SystemExit(f"{out} already exists. Pass --force to replace it.")

    now = time.time() - REFERENCE_DATE
    source = DEMO_CLIPS_DE if args.language == "de" else DEMO_CLIPS
    names = APP_NAMES_DE if args.language == "de" else {}
    if args.first == "code":
        source = [(PREVIEW_TEXT, "Xcode", 1)] + [c for c in source if c[0] != PREVIEW_TEXT]
    elif args.first == "login":
        source = [(LOGIN[args.language], "Notes", 1)] + source
    clips = [{"text": text,
              "appName": names.get(app, app),
              # Resolved, because Safari's place in /Applications is a
              # symbolic link, and the icon of one has an arrow on it.
              "appBundleURL": Path(DEMO_APPS[app]).resolve().as_uri() + "/",
              "date": now - minutes * 60}
             for text, app, minutes in source]
    fresh = not out.parent.exists()
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(clips, ensure_ascii=False))
    # The app writes its own history 0600 inside a 0700 directory; a demo one
    # is no secret, but matching it keeps the app from quietly fixing it. Only
    # a directory this made, though — narrowing one that was already there is
    # not ours to do.
    if fresh:
        out.parent.chmod(0o700)
    out.chmod(0o600)
    print(f"{out}: {len(clips)} clippings")


def write_gradient(reference, width, height, squash, out):
    """The reference's gradient on a canvas of its own.

    `squash` is 4/3 for a backdrop, which the upscale in `compose` stretches
    back out, and 1 for anything that is already at the finished scale.
    """
    with tempfile.TemporaryDirectory(prefix="pastry-shots-") as scratch:
        column = Path(scratch) / "column.png"
        gradient_column(reference, column)
        values = read_column(column)
        at = extrapolate(values)

        lines = [f"# ImageMagick pixel enumeration: 1,{height},65535,srgb"]
        for y in range(height):
            t = y * squash
            i = int(t)
            frac = t - i
            a, b = at(i), at(i + 1)
            c = [a[k] + (b[k] - a[k]) * frac for k in range(3)]
            lines.append(f"0,{y}: ({int(round(c[0]))},{int(round(c[1]))},"
                         f"{int(round(c[2]))})  #000000  srgb")
        text = Path(scratch) / "column.txt"
        text.write_text("\n".join(lines) + "\n")
        magick(text, "-depth", "16", column)
        magick(column, "-colorspace", "RGB", "-resize", f"{width}x{height}!",
               "-colorspace", "sRGB", "-depth", "8", out)


def cmd_backdrop(args):
    """Writes the image to put on the screen behind the menu.

    It is the reference's own gradient, squashed by 4/3 so that the upscale in
    `compose` stretches it back to exactly the gradient the reference has. Get
    this wrong and the two halves of the finished shot — one from the
    reference, one from the capture — meet in a visible vertical seam.
    """
    width, height = (int(n) for n in args.screen.split("x"))
    if width < CROP[0] or height < CROP[1]:
        raise SystemExit(f"--screen {width}x{height} is smaller than the "
                         f"{CROP[0]}x{CROP[1]} a screenshot is cut from.")
    write_gradient(args.reference, width, height, SCALE, args.out)
    wrote(args.out, (width, height))


def cmd_panel(args):
    """The left-hand side of a shot, with a headline that is not in any shot yet.

    `compose` normally lifts those columns straight out of the picture it is
    replacing, headline and all. A first set in a new language has nothing to
    lift, so this lays the same gradient down and draws on it instead.
    """
    with tempfile.TemporaryDirectory(prefix="pastry-shots-") as scratch:
        width, height = (int(n) for n in args.region.split("x"))
        plain = Path(scratch) / "plain.png"
        write_gradient(args.reference, width, height, 1, plain)
        text = Path(scratch) / "text.png"
        command = [args.renderer, f"{width}x{height}", str(text), "--align", args.align]
        if args.head_top:
            command += ["--head-top", str(args.head_top)]
        if args.sub_top:
            command += ["--sub-top", str(args.sub_top)]
        for line in args.head:
            command += ["--head", line]
        for line in args.sub:
            command += ["--sub", line]
        done = subprocess.run(command, capture_output=True, text=True)
        if done.returncode != 0:
            raise SystemExit(done.stderr.strip() or "the headline renderer failed")
        # Composited here rather than drawn in Swift, so the gradient keeps
        # the exact values the capture beside it has.
        magick(plain, text, "-geometry", "+0+0", "-compose", "over", "-composite",
               "-alpha", "remove", "-alpha", "off", args.out)
    wrote(args.out, (width, height))


def transform(raw, crop_x, out):
    magick(raw, "-crop", f"{CROP[0]}x{CROP[1]}+{crop_x}+0", "+repage",
           "-filter", "Lanczos", "-resize", f"{FINAL[0]}x{FINAL[1]}!", out)


def mean_difference(a, b):
    return float(run(a, b, "-compose", "difference", "-composite",
                     "-colorspace", "Gray", "-format", "%[fx:mean*255]", "info:"))


def align(raw, reference, work):
    """Finds the crop that puts the new menu where the old one was.

    The menu opens under the status item, and the status item sits wherever the
    other menu bar icons leave it, so its position is not ours to choose and
    differs from one session to the next. The rows above the search field are
    the same in both shots, so the crop is simply the one that makes them
    coincide.
    """
    width, height = size(raw)
    if width < CROP[0] or height < CROP[1]:
        raise SystemExit(
            f"the capture is {width}x{height}; it has to be at least "
            f"{CROP[0]}x{CROP[1]} for a {FINAL[0]}x{FINAL[1]} screenshot. "
            "Take it on a screen with more room, or in a scaled mode that has.")

    box = ("1060x776+1500+124", 1060, 776)
    want = work / "reference-rows.png"
    magick(reference, "-crop", box[0], "+repage", want)
    best = None
    for crop_x in range(0, width - CROP[0] + 1, 2):
        transform(raw, crop_x, work / "t.png")
        magick(work / "t.png", "-crop", box[0], "+repage", work / "n.png")
        score = mean_difference(want, work / "n.png")
        if best is None or score < best[0]:
            best = (score, crop_x)
    # The coarse pass steps by two; the answer is worth having exactly.
    for crop_x in range(max(0, best[1] - 2), best[1] + 3):
        transform(raw, crop_x, work / "t.png")
        magick(work / "t.png", "-crop", box[0], "+repage", work / "n.png")
        score = mean_difference(want, work / "n.png")
        if score < best[0]:
            best = (score, crop_x)
    return best[1], best[0]


def wrote(out, expected):
    """Says what landed on disk, and refuses to be quiet about a surprise.

    ImageMagick clips a crop that runs off the edge to the intersection rather
    than failing, so an output of the wrong size is a thing that happens
    silently and has to be looked for.
    """
    actual = size(out)
    if actual != expected:
        raise SystemExit(f"{out} came out {actual[0]}x{actual[1]}, not "
                         f"{expected[0]}x{expected[1]}. A crop ran off the "
                         "edge of the capture.")
    print(f"{out}: {actual[0]}x{actual[1]}")


def cmd_compose(args):
    with tempfile.TemporaryDirectory(prefix="pastry-shots-") as scratch:
        work = Path(scratch)
        srgb = work / "capture-srgb.png"
        to_srgb(args.raw, srgb)
        if args.at is not None:
            crop_x = args.at
            print(f"cropping at x={crop_x}, as told")
        else:
            crop_x, score = align(srgb, args.reference, work)
            print(f"aligned at x={crop_x} (mean difference {score:.2f}/255)")
            # Searching for the crop only works when the two shots say the
            # same thing. A set in another language does not, and the search
            # will happily settle on the edge of its range — so it says so
            # rather than letting a misaligned shot through.
            if score > 15:
                raise SystemExit(
                    f"the best crop still differs by {score:.1f}/255, which "
                    "is not a match. If this is a new language, the reference "
                    "says something else and there is nothing to align to: "
                    "pass --at with the crop the matching English shot used.")
        transform(srgb, crop_x, work / "t.png")
        if args.left:
            # A panel drawn by `panel`, for a set whose headline is in no
            # earlier shot.
            magick(args.left, work / "left.png")
        else:
            magick(args.reference, "-crop", f"{HEADLINE_COLS}x{FINAL[1]}+0+0",
                   "+repage", work / "left.png")
        layers = [work / "left.png", "-geometry", "+0+0", "-compose", "over", "-composite"]
        # The menu bar strip, for a shot that has one. A full-width panel —
        # shots 2 and 4, whose text is a band across the top — already covers
        # those rows, and laying the strip over it would put a scissors in a
        # picture that has no menu open.
        if size(work / "left.png")[0] < FINAL[0]:
            magick(args.reference, "-crop", f"{FINAL[0]}x{BAR_ROWS}+0+0", "+repage",
                   work / "top.png")
            layers += [work / "top.png", "-geometry", "+0+0",
                       "-compose", "over", "-composite"]
        magick(work / "t.png", *layers,
               # App Store Connect rejects an alpha channel outright, even when
               # every pixel in it is opaque, which a screencapture's always is.
               "-alpha", "remove", "-alpha", "off", "-strip", args.out)
    wrote(args.out, FINAL)


def cmd_window(args):
    """A window on a full-size panel, centred.

    The shots that are not cut from a full-screen capture: `screencapture -l`
    gets the window alone, with its shadow, and neither window has anything
    translucent enough to miss what is behind it. The history window is shown
    at the capture's own scale. Settings is small, and takes `--scale 15/14`,
    the size it has always had in shot 4.
    """
    with tempfile.TemporaryDirectory(prefix="pastry-shots-") as scratch:
        srgb = Path(scratch) / "window-srgb.png"
        to_srgb(args.raw, srgb)
        if args.scale != 1:
            magick(srgb, "-filter", "Lanczos", "-resize", f"{args.scale * 100}%", srgb)
        magick(args.panel, srgb, "-gravity", "north", "-geometry", f"+0+{args.top}",
               "-compose", "over", "-composite",
               "-alpha", "remove", "-alpha", "off", "-strip", args.out)
    wrote(args.out, FINAL)


def cmd_site(args):
    """The site's crop is the same capture at its own scale, not scaled up.

    So it is cut straight from the capture, and only the menu bar strip comes
    from the reference.
    """
    with tempfile.TemporaryDirectory(prefix="pastry-shots-") as scratch:
        work = Path(scratch)
        srgb = work / "capture-srgb.png"
        to_srgb(args.raw, srgb)
        reference = work / "reference-site.png"
        magick(args.reference, "-strip", reference)
        w, h = size(reference)
        crop_x, crop_y = (int(n) for n in args.at.split(","))
        capture = size(srgb)
        if crop_x + w > capture[0] or crop_y + h > capture[1]:
            raise SystemExit(
                f"--at {crop_x},{crop_y} wants {w}x{h} out of a "
                f"{capture[0]}x{capture[1]} capture, which runs off the edge.")
        magick(srgb, "-crop", f"{w}x{h}+{crop_x}+{crop_y}", "+repage", work / "body.png")
        bar = int(BAR_ROWS / SCALE)
        magick(reference, "-crop", f"{w}x{bar}+0+0", "+repage", work / "bar.png")
        magick(work / "body.png",
               work / "bar.png", "-geometry", "+0+0", "-compose", "over", "-composite",
               "-alpha", "remove", "-alpha", "off", "-strip", args.out)
    wrote(args.out, (w, h))


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    p = sub.add_parser("history", help="the demo clippings")
    p.add_argument("--out", required=True,
                   help="<throwaway home>/Library/Application Support/Pastry/history.json")
    p.add_argument("--force", action="store_true",
                   help="replace a file that is already there")
    p.add_argument("--language", choices=("en", "de"), default="en",
                   help="which set of demo clippings to write")
    p.add_argument("--first", choices=("code", "login"),
                   help="what the history window opens on: code for shot 5, "
                        "login for shot 6")
    p.set_defaults(func=cmd_history)

    p = sub.add_parser("backdrop", help="the image to put on the screen")
    p.add_argument("reference")
    p.add_argument("--out", default="backdrop.png")
    p.add_argument("--screen", default="2940x1912",
                   help="the screen's size in pixels, not points")
    p.set_defaults(func=cmd_backdrop)

    p = sub.add_parser("panel", help="a left-hand side with a new headline")
    p.add_argument("reference")
    p.add_argument("--out", required=True)
    p.add_argument("--head", action="append", default=[],
                   help="a line of the headline; repeat for more")
    p.add_argument("--sub", action="append", default=[],
                   help="a line of the subtitle; repeat for more")
    p.add_argument("--renderer", default="./headline",
                   help="the compiled headline.swift")
    p.add_argument("--region", default=f"{HEADLINE_COLS}x{FINAL[1]}",
                   help="the panel's size; shots 1 and 3 take a left-hand "
                        "column, 2 and 4 a full-width band")
    p.add_argument("--align", choices=("left", "center"), default="left")
    p.add_argument("--head-top", type=int, help="cap top of the headline, in "
                   "pixels of the finished shot")
    p.add_argument("--sub-top", type=int, help="top of the subtitle, likewise")
    p.set_defaults(func=cmd_panel)

    p = sub.add_parser("compose", help="an App Store screenshot")
    p.add_argument("raw")
    p.add_argument("reference")
    p.add_argument("--out", required=True)
    p.add_argument("--left",
                   help="a panel from `panel`, instead of the reference's own "
                        "headline")
    p.add_argument("--at", type=int,
                   help="the crop's x, skipping the search; needed when the "
                        "reference is in another language")
    p.set_defaults(func=cmd_compose)

    p = sub.add_parser("window", help="an App Store screenshot of a window")
    p.add_argument("raw", help="from `screencapture -l`, shadow included")
    p.add_argument("panel", help="from `panel --region 2880x1800`")
    p.add_argument("--out", required=True)
    p.add_argument("--top", type=int, default=400,
                   help="where the capture starts, shadow included")
    p.add_argument("--scale", type=lambda s: float(Fraction(s)), default=1,
                   help="how much to enlarge the capture, e.g. 15/14")
    p.set_defaults(func=cmd_window)

    p = sub.add_parser("site", help="the site's crop")
    p.add_argument("raw")
    p.add_argument("reference")
    p.add_argument("--out", required=True)
    p.add_argument("--at", required=True,
                   help="x,y of the crop in the capture (see README.md)")
    p.set_defaults(func=cmd_site)

    args = parser.parse_args()
    args.func(args)
    return 0


if __name__ == "__main__":
    sys.exit(main())
