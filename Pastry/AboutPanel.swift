import AppKit

@MainActor
enum AboutPanel {
    static func show() {
        // Ignoring other apps on purpose: the cooperative form does not
        // activate an agent app, and the panel would open behind everything.
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }
}
