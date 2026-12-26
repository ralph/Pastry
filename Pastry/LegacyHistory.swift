import Foundation

/// The history as Pastry kept it up to 1.0.0: one JSON file.
///
/// Here only to be moved into the database.
struct LegacyHistory {
    static let name = "history.json"
    /// What the file is called from the moment it is being moved over.
    ///
    /// So that `delete()` takes the file that was imported and no other: going
    /// back to 1.0.0 for a while writes a new history.json, with clips that
    /// are nowhere else.
    static let importedName = "history.imported.json"
    static let unreadableName = "history.unreadable.json"

    let directory: URL

    private var url: URL { directory.appending(path: Self.name) }
    private var importedURL: URL { directory.appending(path: Self.importedName) }

    private struct LegacyClip: Decodable {
        let text: String
        let appName: String?
        let appBundleURL: URL?
        let date: Date
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    /// What the file holds, newest first. Empty when there is none.
    ///
    /// A file that cannot be read is renamed and kept. It is the user's
    /// clipboard history, and leaving it is the only chance of recovering it
    /// by hand; under the name it has `delete()` would take it.
    func load() throws -> [Clip] {
        // Already there if an earlier launch was cut short before the commit.
        if !exists(importedURL) {
            guard exists(url) else { return [] }
            try url.setAside(as: Self.importedName)
        }
        do {
            return try JSONDecoder()
                .decode([LegacyClip].self, from: Data(contentsOf: importedURL))
                .map { clip in
                    Clip(
                        text: clip.text,
                        source: SourceApp(name: clip.appName, bundleURL: clip.appBundleURL),
                        date: clip.date
                    )
                }
        } catch {
            Log.clipboard.error("could not read history.json, setting it aside")
            try importedURL.setAside(as: Self.unreadableName)
            return []
        }
    }

    /// Only once its clips are safely in the database. Left behind, the file
    /// would keep every password the user later edits out of a clipping.
    func delete() {
        guard exists(importedURL) else { return }
        do {
            try FileManager.default.removeItem(at: importedURL)
        } catch {
            Log.clipboard.error("could not delete the imported history.json: \((error as NSError).code)")
        }
    }
}
