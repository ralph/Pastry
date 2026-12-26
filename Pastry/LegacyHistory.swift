import Foundation

/// The history as Pastry kept it up to 1.0.0: one JSON file.
///
/// Here only to be moved into the database.
struct LegacyHistory {
    static let unreadableName = "history.unreadable.json"

    let url: URL

    private struct LegacyClip: Decodable {
        let text: String
        let appName: String?
        let appBundleURL: URL?
        let date: Date
    }

    private var exists: Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    /// What the file holds, newest first. Empty when there is none.
    ///
    /// A file that cannot be read is renamed and kept. It is the user's
    /// clipboard history, and leaving it is the only chance of recovering it
    /// by hand; under its old name `delete()` would take it.
    func load() throws -> [Clip] {
        guard exists else { return [] }
        do {
            return try JSONDecoder()
                .decode([LegacyClip].self, from: Data(contentsOf: url))
                .map { clip in
                    Clip(
                        text: clip.text,
                        source: SourceApp(name: clip.appName, bundleURL: clip.appBundleURL),
                        date: clip.date
                    )
                }
        } catch {
            Log.clipboard.error("could not read history.json, setting it aside")
            try url.setAside(as: Self.unreadableName)
            return []
        }
    }

    /// Only once its clips are safely in the database. Left behind, the file
    /// would keep every password the user later edits out of a clipping.
    func delete() {
        guard exists else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            Log.clipboard.error("could not delete history.json: \((error as NSError).code)")
        }
    }
}
