import AppKit

// A full-screen image, above every ordinary window but below the menu bar and
// below pop-up menus, so a status menu can be captured over a known backdrop
// without hiding anything the user has open.
let args = CommandLine.arguments
guard args.count > 1, let image = NSImage(contentsOfFile: args[1]) else {
    FileHandle.standardError.write(Data("usage: backdrop <image.png>\n".utf8))
    exit(1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

final class Delegate: NSObject, NSApplicationDelegate {
    let image: NSImage
    var window: NSWindow?
    init(image: NSImage) { self.image = image }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let screen = NSScreen.main else { exit(1) }
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        // Just below the menu bar: covers ordinary windows and panels, leaves
        // the bar and the pop-up menu we are here to photograph on top.
        window.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue - 1)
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
        self.window = window
    }
}

let delegate = Delegate(image: image)
app.delegate = delegate
app.run()
