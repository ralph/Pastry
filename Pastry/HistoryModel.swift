import Foundation
import Observation

/// What the history window shows and does: which clippings are listed, which
/// one is selected, and the one being edited.
///
/// Free of AppKit, so that all of it can be tested. What reaches outside the
/// history goes through the closures.
@MainActor
@Observable
final class HistoryModel {
    /// A clipping being edited.
    struct Draft: Equatable {
        /// As it was when editing began.
        let clip: Clip
        var text: String

        /// Text with nothing to show cannot be a clipping; see `ClipStore.add`.
        var isBlank: Bool { text.allSatisfy(\.isWhitespace) }
        /// Compares the whole text, so not something to ask on every keystroke.
        var isChanged: Bool { text != clip.text || text.utf8.count != clip.text.utf8.count }
    }

    enum LeavingDraft { case save, discard, stay }

    /// Puts a clipping on the clipboard and moves it to the top.
    @ObservationIgnored var onPutOnClipboard: ((Clip) -> Void)?
    /// A clipping's text was changed from the first to the second.
    @ObservationIgnored var onEdited: ((String, String) -> Void)?
    /// Asks what to do with unsaved changes, and whether saving is on offer.
    @ObservationIgnored var askAboutDraft: ((_ canSave: Bool) -> LeavingDraft)?

    private let store: ClipStore

    init(store: ClipStore) {
        self.store = store
    }

    // MARK: - The list

    var query = "" {
        didSet { if query != oldValue { search() } }
    }
    /// The clippings the search found, or nil when nothing is searched for.
    private var found: Set<Clip.ID>?
    /// Readable so that a test can wait for it.
    @ObservationIgnored private(set) var searching: Task<Void, Never>?

    var clips: [Clip] {
        guard let found else { return store.clips }
        return store.clips.filter { found.contains($0.id) }
    }

    /// Whether the window is the one being typed into. The main menu is also
    /// there for the settings window, where its commands must not reach over.
    var isWindowKey = false

    /// Counts up to ask the view for its search field.
    private(set) var findRequests = 0

    func find() { findRequests += 1 }

    var isHistoryEmpty: Bool { store.clips.isEmpty }

    private func search() {
        searching?.cancel()
        guard let search = ClipSearch(query) else {
            searching = nil
            found = nil
            keepSelectionInList()
            return
        }
        searching = Task {
            // Not the results of a search the user has typed past.
            guard let ids = await search.ids(in: store.clips), !Task.isCancelled else { return }
            found = ids
            // The first result, because the neighbours of the clipping that
            // was selected before mean nothing among the results.
            order = []
            keepSelectionInList()
        }
    }

    /// To be called whenever the history has changed.
    func historyChanged() {
        keepSelectionInList()
        if found != nil { search() }
    }

    // MARK: - The selection

    private(set) var selection: Clip.ID?
    /// The list as it was when the selection was last put right: where the
    /// selected clipping stood, once it is gone.
    @ObservationIgnored private var order: [Clip.ID] = []

    /// What the detail shows. A draft stays on screen until it is dealt with,
    /// even when its clipping has left the history or the search results.
    var shownClip: Clip? {
        if let draft { return draft.clip }
        return clips.first { $0.id == selection }
    }

    /// The selected clipping, for as long as something can be done with it.
    var actionableClip: Clip? { draft == nil ? shownClip : nil }

    /// Selects a clipping, after dealing with a draft.
    ///
    /// The selection moves first and moves back if the user decides to stay.
    /// The list has already drawn it where the user clicked, and would not
    /// take it back for a selection that never changed.
    func select(_ id: Clip.ID?) {
        selection = id
        guard let draft, id != draft.clip.id else { return }
        // Not from inside the click: the question is a modal alert.
        leaving = Task { if !finishEditing() { selection = draft.clip.id } }
    }
    /// Readable so that a test can wait for it.
    @ObservationIgnored private(set) var leaving: Task<Void, Never>?

    /// For the window being opened.
    func selectNewest() {
        guard draft == nil else { return }
        query = ""
        selection = store.clips.first?.id
        order = clips.map(\.id)
    }

    /// If the selected clipping is gone, selects the next one down, or the one
    /// above if there is none.
    private func keepSelectionInList() {
        // The list may move on under a draft, but not take it away.
        guard draft == nil else { return }
        let listed = clips.map(\.id)
        defer { order = listed }

        if let selection, listed.contains(selection) { return }
        let present = Set(listed)
        let position = selection.flatMap { order.firstIndex(of: $0) }
        selection = position.flatMap { position in
            order[position...].first(where: present.contains)
                ?? order[..<position].last(where: present.contains)
        } ?? listed.first
    }

    // MARK: - Actions

    func putOnClipboard() {
        guard let clip = actionableClip else { return }
        onPutOnClipboard?(clip)
    }

    func delete() {
        guard let clip = actionableClip else { return }
        store.remove(clip)
    }

    // MARK: - Editing

    private(set) var draft: Draft?

    var canSave: Bool { draft.map { !$0.isBlank } ?? false }

    func edit() {
        guard let clip = actionableClip else { return }
        draft = Draft(clip: clip, text: clip.text)
    }

    func draftChanged(to text: String) {
        draft?.text = text
    }

    func save() {
        guard let draft, canSave else { return }
        self.draft = nil
        if draft.isChanged {
            store.replaceText(of: draft.clip, with: draft.text)
            onEdited?(draft.clip.text, draft.text)
        }
        keepSelectionInList()
    }

    func cancelEditing() {
        draft = nil
        keepSelectionInList()
    }

    /// Ends editing before something that would end it anyway, asking first if
    /// there is anything to lose.
    ///
    /// - Returns: false if the user would rather stay.
    func finishEditing() -> Bool {
        guard let draft else { return true }
        guard draft.isChanged else {
            cancelEditing()
            return true
        }
        switch askAboutDraft?(canSave) ?? .stay {
        case .save: save()
        case .discard: cancelEditing()
        case .stay: return false
        }
        return true
    }
}
