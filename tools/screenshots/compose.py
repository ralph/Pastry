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
import time
from pathlib import Path

# Ten clippings that fill the menu without saying anything about anyone. The
# lengths are load-bearing: the first, third, fourth, fifth and ninth run past
# the forty characters a row shows, so the shots demonstrate the ellipsis, and
# exactly five of them contain "re", which is what the filtered shot types.
DEMO_CLIPS = [
    ("https://developer.apple.com/design/human-interface-guidelines/menus", "Safari", 4),
    ("git rebase --interactive origin/main", "Terminal", 11),
    ("func previewText(for clip: Clip) -> String", "Xcode", 23),
    ("Rehearsal moved to Thursday, 19:00. Bring the score.", "Messages", 47),
    ("The signed copy is attached — let me know if anything reads wrong.", "Mail", 68),
    ("Table booked for four at eight.", "Notes", 95),
    ("xcrun stapler validate Pastry-0.1.0.dmg", "Terminal", 140),
    ("rgba(126, 87, 194, 0.18)", "Xcode", 185),
    ("It remembers what you copy, and gives it back when you need it.", "Notes", 240),
    ("CGEventPost(kCGHIDEventTap, event)", "Xcode", 310),
]

DEMO_APPS = {
    "Safari": "/Applications/Safari.app",
    "Terminal": "/System/Applications/Utilities/Terminal.app",
    "Xcode": "/Applications/Xcode.app",
    "Messages": "/System/Applications/Messages.app",
    "Mail": "/System/Applications/Mail.app",
    "Notes": "/System/Applications/Notes.app",
}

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


def magick(*args, stdout=None):
    return subprocess.run(["magick", *map(str, args)], check=True,
                          capture_output=stdout is None, text=True).stdout


def size(path):
    out = subprocess.run(["magick", "identify", "-format", "%w %h", str(path)],
                         check=True, capture_output=True, text=True).stdout
    w, h = out.split()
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
    txt = subprocess.run(["magick", str(path), "txt:"], check=True,
                         capture_output=True, text=True).stdout
    rows = {}
    for line in txt.splitlines()[1:]:
        m = re.match(r"\s*0,(\d+):\s*\(([\d.]+),([\d.]+),([\d.]+)", line)
        if m:
            rows[int(m.group(1))] = tuple(float(m.group(i)) for i in (2, 3, 4))
    return [rows[y] for y in sorted(rows)]


def extrapolate(values, fit_from=1500):
    """Carries the gradient past the bottom of the reference.

    Only needed for the rows below the crop, which are thrown away again; they
    exist so that nothing on the screen gives away where the backdrop ends
    while the capture is taken.
    """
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
    now = time.time() - REFERENCE_DATE
    clips = [{"text": text,
              "appName": app,
              "appBundleURL": "file://" + DEMO_APPS[app] + "/",
              "date": now - minutes * 60}
             for text, app, minutes in DEMO_CLIPS]
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(clips, ensure_ascii=False))
    # The app writes its own history 0600 inside a 0700 directory; a demo one
    # is no secret, but matching it keeps the app from quietly fixing it.
    out.parent.chmod(0o700)
    out.chmod(0o600)
    print(f"{out}: {len(clips)} clippings")


def cmd_backdrop(args):
    """Writes the image to put on the screen behind the menu.

    It is the reference's own gradient, squashed by 4/3 so that the upscale in
    `compose` stretches it back to exactly the gradient the reference has. Get
    this wrong and the two halves of the finished shot — one from the
    reference, one from the capture — meet in a visible vertical seam.
    """
    tmp = Path(args.out).with_suffix(".column.png")
    gradient_column(args.reference, tmp)
    values = read_column(tmp)
    at = extrapolate(values)
    width, height = (int(n) for n in args.screen.split("x"))

    lines = [f"# ImageMagick pixel enumeration: 1,{height},65535,srgb"]
    for y in range(height):
        t = y * SCALE
        i = int(t)
        frac = t - i
        a, b = at(i), at(i + 1)
        c = [a[k] + (b[k] - a[k]) * frac for k in range(3)]
        lines.append(f"0,{y}: ({int(round(c[0]))},{int(round(c[1]))},"
                     f"{int(round(c[2]))})  #000000  srgb")
    text = tmp.with_suffix(".txt")
    text.write_text("\n".join(lines) + "\n")
    magick(text, "-depth", "16", tmp)
    magick(tmp, "-colorspace", "RGB", "-resize", f"{width}x{height}!",
           "-colorspace", "sRGB", "-depth", "8", args.out)
    text.unlink()
    tmp.unlink()
    print(f"{args.out}: {width}x{height}")


def transform(raw, crop_x, out):
    magick(raw, "-crop", f"{CROP[0]}x{CROP[1]}+{crop_x}+0", "+repage",
           "-filter", "Lanczos", "-resize", f"{FINAL[0]}x{FINAL[1]}!", out)


def mean_difference(a, b):
    out = subprocess.run(["magick", str(a), str(b), "-compose", "difference",
                          "-composite", "-colorspace", "Gray",
                          "-format", "%[fx:mean*255]", "info:"],
                         check=True, capture_output=True, text=True).stdout
    return float(out)


def align(raw, reference, work):
    """Finds the crop that puts the new menu where the old one was.

    The menu opens under the status item, and the status item sits wherever the
    other menu bar icons leave it, so its position is not ours to choose and
    differs from one session to the next. The rows above the search field are
    the same in both shots, so the crop is simply the one that makes them
    coincide.
    """
    box = ("1060x776+1500+124", 1060, 776)
    want = work / "reference-rows.png"
    magick(reference, "-crop", box[0], "+repage", want)
    best = None
    for crop_x in range(0, size(raw)[0] - CROP[0] + 1, 2):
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


def cmd_compose(args):
    work = Path(args.out).parent
    srgb = work / "capture-srgb.png"
    to_srgb(args.raw, srgb)
    crop_x, score = align(srgb, args.reference, work)
    print(f"aligned at x={crop_x} (mean difference {score:.2f}/255)")
    transform(srgb, crop_x, work / "t.png")
    magick(args.reference, "-crop", f"{HEADLINE_COLS}x{FINAL[1]}+0+0", "+repage",
           work / "left.png")
    magick(args.reference, "-crop", f"{FINAL[0]}x{BAR_ROWS}+0+0", "+repage",
           work / "top.png")
    magick(work / "t.png",
           work / "left.png", "-geometry", "+0+0", "-compose", "over", "-composite",
           work / "top.png", "-geometry", "+0+0", "-compose", "over", "-composite",
           # App Store Connect rejects an alpha channel outright, even when
           # every pixel in it is opaque, which a screencapture's always is.
           "-alpha", "remove", "-alpha", "off", "-strip", args.out)
    for leftover in ("t.png", "left.png", "top.png", "n.png",
                     "reference-rows.png", "capture-srgb.png"):
        (work / leftover).unlink(missing_ok=True)
    print(f"{args.out}: {size(args.out)[0]}x{size(args.out)[1]}")


def cmd_site(args):
    """The site's crop is the same capture at its own scale, not scaled up.

    So it is cut straight from the capture, and only the menu bar strip comes
    from the reference.
    """
    work = Path(args.out).parent
    srgb = work / "capture-srgb.png"
    to_srgb(args.raw, srgb)
    reference = work / "reference-site.png"
    magick(args.reference, "-strip", reference)
    w, h = size(reference)
    crop_x, crop_y = (int(n) for n in args.at.split(","))
    magick(srgb, "-crop", f"{w}x{h}+{crop_x}+{crop_y}", "+repage", work / "body.png")
    bar = int(BAR_ROWS / SCALE)
    magick(reference, "-crop", f"{w}x{bar}+0+0", "+repage", work / "bar.png")
    magick(work / "body.png",
           work / "bar.png", "-geometry", "+0+0", "-compose", "over", "-composite",
           "-alpha", "remove", "-alpha", "off", "-strip", args.out)
    for leftover in ("body.png", "bar.png", "reference-site.png", "capture-srgb.png"):
        (work / leftover).unlink(missing_ok=True)
    print(f"{args.out}: {w}x{h}")


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    p = sub.add_parser("history", help="the demo clippings")
    p.add_argument("--out", required=True,
                   help="<throwaway home>/Library/Application Support/Pastry/history.json")
    p.set_defaults(func=cmd_history)

    p = sub.add_parser("backdrop", help="the image to put on the screen")
    p.add_argument("reference")
    p.add_argument("--out", default="backdrop.png")
    p.add_argument("--screen", default="2940x1912",
                   help="the screen's size in pixels, not points")
    p.set_defaults(func=cmd_backdrop)

    p = sub.add_parser("compose", help="an App Store screenshot")
    p.add_argument("raw")
    p.add_argument("reference")
    p.add_argument("--out", required=True)
    p.set_defaults(func=cmd_compose)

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
