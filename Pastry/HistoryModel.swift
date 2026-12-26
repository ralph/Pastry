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
    /// An `Int`, to be the tags of an alert's buttons.
    enum LeavingDraft: Int { case stay, save, discard }

    /// Puts a clipping on the clipboard and moves it to the top.
    @ObservationIgnored var onPutOnClipboard: ((Clip) -> Void)?
    /// A clipping's text was changed from the first to the second.
    @ObservationIgnored var onEdited: ((String, String) -> Void)?
    /// Asks what to do with unsaved changes.
    @ObservationIgnored var askAboutDraft: (() -> LeavingDraft)?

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
            let ids = await search.ids(in: store.clips)
            guard !Task.isCancelled else { return }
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
        if searching != nil { search() }
    }

    // MARK: - The selection

    private(set) var selection: Clip.ID?
    /// The list as it was when the selection was last put right: where the
    /// selected clipping stood, once it is gone.
    @ObservationIgnored private var order: [Clip.ID] = []

    /// What the detail shows. A draft stays on screen until it is dealt with,
    /// even when its clipping has left the history or the search results.
    var shownClip: Clip? {
        if let editedClip { return editedClip }
        guard let selection, found?.contains(selection) ?? true else { return nil }
        return store.clips.first { $0.id == selection }
    }

    /// The selected clipping, for as long as something can be done with it.
    var actionableClip: Clip? { isEditing ? nil : shownClip }

    /// Selects a clipping, after dealing with a draft.
    ///
    /// The selection moves first and moves back if the user decides to stay.
    /// The list has already drawn it where the user clicked, and would not
    /// take it back for a selection that never changed.
    func select(_ id: Clip.ID?) {
        selection = id
        guard isEditing, !isLeaving else { return }
        isLeaving = true
        // Not from inside the click: the question is a modal alert. And not
        // from a `Task`, which would keep the main queue to itself for as
        // long as the alert is open, and nothing copied would be noticed.
        RunLoop.main.perform { [self] in
            MainActor.assumeIsolated {
                isLeaving = false
                guard let editedClip, selection != editedClip.id else { return }
                if !finishEditing() { selection = editedClip.id }
            }
        }
    }
    /// Whether the question about the draft is about to be asked. Readable so
    /// that a test can wait for it.
    @ObservationIgnored private(set) var isLeaving = false

    /// For the window being opened.
    func selectNewest() {
        guard !isEditing else { return }
        query = ""
        selection = store.clips.first?.id
        order = clips.map(\.id)
    }

    /// If the selected clipping is gone, selects the next one down, or the one
    /// above if there is none.
    private func keepSelectionInList() {
        // The list may move on under a draft, but not take it away.
        guard !isEditing else { return }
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

    /// The text on the clipboard, as far as it is known.
    var clipboardText: String?

    /// Whether putting the selected clipping on the clipboard would change
    /// nothing. Being the first is not enough: something that is no clipping,
    /// such as an image or a password, may have been copied since.
    var isAlreadyOnClipboard: Bool {
        guard let clip = actionableClip, let clipboardText else { return false }
        return clip.id == store.clips.first?.id && clip.text.hasSameBytes(as: clipboardText)
    }

    func putOnClipboard() {
        guard let clip = actionableClip else { return }
        onPutOnClipboard?(clip)
    }

    func delete() {
        guard let clip = actionableClip else { return }
        store.remove(clip)
    }

    // MARK: - Editing

    /// The clipping being edited, as it was when editing began.
    private var editedClip: Clip?
    /// Its text as it is now. Not observed, and `canSave` set only when it
    /// changes, so that typing does not build the window again.
    @ObservationIgnored private var draftText = ""
    private(set) var canSave = false

    var isEditing: Bool { editedClip != nil }
    var draft: String? { isEditing ? draftText : nil }

    func edit() {
        guard let clip = actionableClip else { return }
        editedClip = clip
        draftChanged(to: clip.text)
    }

    func draftChanged(to text: String) {
        guard isEditing else { return }
        draftText = text
        let canSave = !Clip.isBlank(text)
        if canSave != self.canSave { self.canSave = canSave }
    }

    func save() {
        guard let editedClip, canSave else { return }
        // Text from a text view is not stored as UTF-8, which makes every
        // comparison walk all of it, and the history compares often.
        draftText.makeContiguousUTF8()
        let text = draftText
        let isChanged = !text.hasSameBytes(as: editedClip.text)
        // Before editing ends, which looks for the clipping in the list: it
        // may have left the history, and this is what brings it back.
        if isChanged { store.replaceText(of: editedClip, with: text) }
        cancelEditing()
        if isChanged { onEdited?(editedClip.text, text) }
    }

    func cancelEditing() {
        editedClip = nil
        draftText = ""
        canSave = false
        keepSelectionInList()
    }

    /// Ends editing before something that would end it anyway, asking first if
    /// there is anything to lose.
    ///
    /// - Returns: false if the user would rather stay.
    func finishEditing() -> Bool {
        guard let editedClip else { return true }
        guard !draftText.hasSameBytes(as: editedClip.text) else {
            cancelEditing()
            return true
        }
        switch askAboutDraft?() ?? .stay {
        case .save: save()
        case .discard: cancelEditing()
        case .stay: return false
        }
        return true
    }
}
