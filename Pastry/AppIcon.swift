import AppKit
import UniformTypeIdentifiers

/// Icons of the applications clippings came from, for lists that ask for the
/// same few again and again.
@MainActor
enum AppIcon {
    private static var known: [URL: NSImage] = [:]
    private static let generic = NSWorkspace.shared.icon(for: .applicationBundle)

    /// The generic icon for an application that is unknown, or gone since.
    static func image(for bundle: URL?) -> NSImage {
        guard let bundle else { return generic }
        if let icon = known[bundle] { return icon }
        let path = bundle.path(percentEncoded: false)
        guard FileManager.default.fileExists(atPath: path) else { return generic }
        let icon = NSWorkspace.shared.icon(forFile: path)
        known[bundle] = icon
        return icon
    }
}
