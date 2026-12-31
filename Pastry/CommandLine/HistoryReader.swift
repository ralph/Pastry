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
    var isAllowed = { CommandLineAccess.isAllowed() }

    func all() throws(Failure) -> [Entry] {
        guard isAllowed() else { throw .accessIsOff }
        guard let clips = try? HistoryDatabase.clips(in: url) else { throw .unreadable }
        return clips.enumerated().map { Entry(number: $0.offset + 1, clip: $0.element) }
    }

    func entries(matching search: ClipSearch) async throws(Failure) -> [Entry] {
        let entries = try all()
        let found = await search.ids(in: entries.map(\.clip))
        return entries.filter { found.contains($0.clip.id) }
    }

    func entry(_ reference: Reference) throws(Failure) -> Entry {
        let entry = try all().first {
            switch reference {
            case .number(let number): $0.number == number
            case .id(let id): $0.clip.id == id
            }
        }
        guard let entry else { throw .notFound }
        return entry
    }
}
