import Foundation

/// The history for the `pastry` command, read from the file. The app doesn't have to be running, and nothing is changed.
@MainActor
struct HistoryReader {
    enum Failure: Error {
        case accessIsOff, unreadable, notFound
    }

    /// A clipping and its place in the history: 1 is the newest.
    struct Entry: Equatable {
        let number: Int
        let clip: Clip
    }

    enum Reference: Equatable {
        case number(Int)
        case id(Clip.ID)
    }

    var url = HistoryDatabase.defaultURL
    var access = CommandLineAccess()

    /// What is shown, and how many there are without a limit.
    struct Excerpt {
        let entries: [Entry]
        let total: Int
    }

    func newest(_ limit: Int) throws(Failure) -> Excerpt {
        try read { 0..<min(limit, $0.count) }
    }

    func entries(matching search: ClipSearch, limit: Int) async throws(Failure) -> Excerpt {
        let entries = try read(\.indices).entries
        let ids = await search.ids(in: entries.map(\.clip))
        let found = entries.filter { ids.contains($0.clip.id) }
        return Excerpt(entries: Array(found.prefix(limit)), total: found.count)
    }

    func entry(_ reference: Reference) throws(Failure) -> Entry {
        let found = try read { ids in
            let position = switch reference {
            case .number(let number): number - 1
            case .id(let id): ids.firstIndex(of: id.uuidString) ?? ids.count
            }
            return position < ids.count ? position..<position + 1 : 0..<0
        }
        guard let entry = found.entries.first else { throw .notFound }
        return entry
    }

    private func read(_ choose: ([String]) -> Range<Int>) throws(Failure) -> Excerpt {
        guard access.isAllowed else { throw .accessIsOff }
        guard let (clips, total) = try? HistoryDatabase.clips(in: url, choose: choose) else { throw .unreadable }
        return Excerpt(entries: clips.map { Entry(number: $0.position + 1, clip: $0.clip) }, total: total)
    }
}
