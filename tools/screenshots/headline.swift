import AppKit

// Draws a screenshot's headline onto a background, for a set that has no
// earlier shot to copy it from — a new language, usually.
//
// A reshoot does not need this: `compose.py` lifts the headline out of the
// picture it is replacing, which is both exact and free. This is for the
// first German set, where there is nothing to lift.
//
//   headline <width>x<height> <out.png> --head "line" [--head "line"] …
//                                        [--sub "line"] …
//
// It writes the text on transparency and nothing else. Drawing onto the
// gradient here instead would be one step shorter and wrong: AppKit renders
// into the display's colour space, so the background would come back with a
// few units knocked off its red and meet the capture in a visible vertical
// seam. ImageMagick composites it over the gradient instead, which leaves
// every pixel it does not draw on exactly as it was.
//
// The metrics match the English set and are recorded in README.md. They are
// here rather than on the command line because matching them is the whole
// point: a headline half a line off sits visibly differently from the three
// shots beside it on the store page.
let headSize: CGFloat = 45          // drawn at 2x, so 90px tall glyphs
let headWeight = NSFont.Weight.bold
let headKern: CGFloat = -0.5
let headLeading: CGFloat = 65       // 130px between baselines at 2x
let subSize: CGFloat = 19.5
let subWeight = NSFont.Weight.regular
let subLeading: CGFloat = 29        // 58px at 2x
let left: CGFloat = 95.5            // x = 191 in the finished image
// Defaults for shots 1 and 3, whose text is a left-hand column. Shots 2 and 4
// centre theirs across the full width and sit higher, so they pass their own.
var headTop: CGFloat = 358.5        // cap top y = 745; this is
                                    // the draw origin, which sits above it
var subTop: CGFloat = 496           // block top y = 1020, likewise
var centred = false

var arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else {
    FileHandle.standardError.write(Data(
        "usage: headline <width>x<height> <out.png> --head \"…\" [--sub \"…\"]\n".utf8))
    exit(1)
}
let sizeArgument = arguments.removeFirst()
let outPath = arguments.removeFirst()
let parts = sizeArgument.split(separator: "x").compactMap { Int($0) }
guard parts.count == 2, parts[0] > 0, parts[1] > 0 else {
    FileHandle.standardError.write(Data("size wants <width>x<height> in pixels\n".utf8))
    exit(1)
}

var head: [String] = []
var sub: [String] = []
var index = 0
while index < arguments.count {
    let flag = arguments[index]
    guard index + 1 < arguments.count else {
        FileHandle.standardError.write(Data("\(flag) wants a line of text\n".utf8))
        exit(1)
    }
    let value = arguments[index + 1]
    switch flag {
    case "--head": head.append(value)
    case "--sub": sub.append(value)
    // In pixels of the finished shot, as measured off it; halved here
    // because drawing is in points.
    case "--head-top": headTop = CGFloat(Double(value)!) / 2 - 14
    case "--sub-top": subTop = CGFloat(Double(value)!) / 2 - 14
    case "--align": centred = (value == "center")
    default:
        FileHandle.standardError.write(Data("unknown option \(flag)\n".utf8))
        exit(1)
    }
    index += 2
}
guard !head.isEmpty else {
    FileHandle.standardError.write(Data("nothing to draw: pass at least one --head\n".utf8))
    exit(1)
}

// The finished shot is 2x, so its point size is half its pixels — and
// drawing happens in points.
let pixels = NSSize(width: parts[0], height: parts[1])
let points = NSSize(width: pixels.width / 2, height: pixels.height / 2)

let canvas = NSImage(size: points)
canvas.lockFocus()

// The same colour the English set uses, which is the menu's own text colour
// rather than pure black.
let ink = NSColor(red: 35 / 255, green: 26 / 255, blue: 29 / 255, alpha: 1)

func draw(_ lines: [String], size: CGFloat, weight: NSFont.Weight,
          kern: CGFloat, leading: CGFloat, top: CGFloat) {
    for (row, line) in lines.enumerated() {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: ink,
            .kern: kern,
        ]
        let string = NSAttributedString(string: line, attributes: attributes)
        // AppKit's origin is bottom-left and these positions are measured
        // from the top, which is how the shots themselves are measured.
        let y = points.height - top - leading * CGFloat(row + 1)
        let x = centred ? (points.width - string.size().width) / 2 : left
        string.draw(at: NSPoint(x: x, y: y))
    }
}

draw(head, size: headSize, weight: headWeight, kern: headKern,
     leading: headLeading, top: headTop)
draw(sub, size: subSize, weight: subWeight, kern: 0,
     leading: subLeading, top: subTop)

canvas.unlockFocus()

guard let data = NSBitmapImageRep(data: canvas.tiffRepresentation!)?
    .representation(using: .png, properties: [:]) else { exit(1) }
try! data.write(to: URL(fileURLWithPath: outPath))
print("\(outPath): \(parts[0])x\(parts[1])")
