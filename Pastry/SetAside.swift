import Foundation

extension URL {
    /// Renames a file that is no use as it is but may be worth recovering,
    /// taking the place of one set aside earlier.
    ///
    /// Throws, so that nobody goes on to delete or replace a file that is
    /// still where it was.
    func setAside(as name: String) throws {
        let destination = deletingLastPathComponent().appending(path: name)
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: self, to: destination)
    }
}
