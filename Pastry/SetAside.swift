import Foundation

extension URL {
    /// Renames a file that is no use as it is but may be worth recovering,
    /// taking the place of one set aside earlier.
    func setAside(as name: String) {
        let destination = deletingLastPathComponent().appending(path: name)
        try? FileManager.default.removeItem(at: destination)
        do {
            try FileManager.default.moveItem(at: self, to: destination)
        } catch {
            Log.clipboard.error("could not set a file aside: \((error as NSError).code)")
        }
    }
}
