import AppKit

// A full-screen image, above every ordinary window but below the menu bar and
// below pop-up menus, so a status menu can be captured over a known backdrop
// without hiding anything the user has open.
//
// It takes the whole screen and ignores the mouse, so there is nothing to
// click and nothing to drag it away by: if the script that started it goes
// wrong, the only way out is to find the process and kill it. It therefore
// quits by itself after a while. Capturing takes seconds; the default is
// generous, and `--seconds` raises it for anyone working by hand.
let arguments = CommandLine.arguments
var path: String?
var seconds: Double = 120
// Where to sit in the window order. "menu" is just under the menu bar, which
// covers everything the user has open and leaves a pop-up menu on top.
// "panel" is low enough for the bezel, which is a floating panel, and still
// above every ordinary window including the active application's. "normal"
// is below those, and is of little use: the active app's windows stay on top
// of it whatever order they were put in.
var level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue - 1)

var index = 1
while index < arguments.count {
    switch arguments[index] {
    case "--seconds":
        index += 1
        guard index < arguments.count, let value = Double(arguments[index]), value > 0 else {
            FileHandle.standardError.write(Data("--seconds wants a positive number\n".utf8))
            exit(1)
        }
        seconds = value
    case "--level":
        index += 1
        switch index < arguments.count ? arguments[index] : "" {
        case "menu": level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue - 1)
        // Above every ordinary window, including the active application's —
        // which "normal" is not, because macOS keeps the active app's windows
        // above other apps' at the same level — and below a floating panel,
        // which is what the bezel is.
        case "panel": level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
        case "normal": level = .normal
        default:
            FileHandle.standardError.write(Data("--level wants menu, panel or normal\n".utf8))
            exit(1)
        }
    default:
        path = arguments[index]
    }
    index += 1
}

guard let path, let image = NSImage(contentsOfFile: path) else {
    FileHandle.standardError.write(Data("usage: backdrop <image.png> [--seconds N] [--level menu|panel|normal]\n".utf8))
    exit(1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

final class Delegate: NSObject, NSApplicationDelegate {
    let image: NSImage
    let seconds: Double
    let level: NSWindow.Level
    var windows: [NSWindow] = []

    init(image: NSImage, seconds: Double, level: NSWindow.Level) {
        self.image = image
        self.seconds = seconds
        self.level = level
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Every screen, not just the one the shot is taken on. A second
        // display left uncovered goes on showing the user's windows, and
        // `screencapture` writes a file per display, so that one would be
        // photographed too.
        guard !NSScreen.screens.isEmpty else { exit(1) }
        for screen in NSScreen.screens {
            windows.append(cover(screen))
        }

        // The deadline, so that a script which fails to kill this — or never
        // reaches the line that would — cannot leave somebody staring at a
        // screen they cannot use.
        //
        // On a thread of its own, and `exit` rather than `terminate`, because
        // the main queue is the one thing that might be wedged: a deadline
        // that needs the stuck thing to run is no deadline at all. Nothing
        // here owns anything that needs unwinding — the window is the
        // process.
        let thread = Thread { [seconds] in
            Thread.sleep(forTimeInterval: seconds)
            exit(0)
        }
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    private func cover(_ screen: NSScreen) -> NSWindow {
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.level = level
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = true
        window.hasShadow = false
        window.backgroundColor = .black
        let view = NSImageView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.image = image
        view.imageScaling = .scaleAxesIndependently
        view.imageAlignment = .alignCenter
        window.contentView = view
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        return window
    }
}

let delegate = Delegate(image: image, seconds: seconds, level: level)
app.delegate = delegate
app.run()
