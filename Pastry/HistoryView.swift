import SwiftUI

/// The history window's content: the clippings on the left, the selected one
/// on the right.
struct HistoryView: View {
    @Bindable var model: HistoryModel
    @FocusState private var isSearching: Bool

    var body: some View {
        NavigationSplitView {
            ClipList(model: model).navigationSplitViewColumnWidth(min: 220, ideal: 290, max: 480)
        } detail: {
            ClipDetail(model: model).navigationSplitViewColumnWidth(min: 340, ideal: 560)
        }
        .navigationTitle(Text(verbatim: "Pastry"))
        .searchable(text: $model.query, prompt: Strings.historySearch.text)
        .searchFocused($isSearching)
        .onChange(of: model.findRequests) { isSearching = true }
        .toolbar { toolbar }
    }

    /// ⌘E and ⌘S are here as well as in the main menu, which SwiftUI brings up
    /// to date only when it is opened: until then its rows are as disabled as
    /// they were at launch, and so are their shortcuts.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if model.isEditing {
                // Escape is the text view's own. As a shortcut here it would
                // also throw the changes away from inside the search field.
                Button(Strings.historyCancel.text) { model.cancelEditing() }
                Button(Strings.historySave.text) { model.save() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("s")
                    .disabled(!model.canSave)
            } else {
                Group {
                    Button(Strings.historyCopy.text, systemImage: "doc.on.clipboard") { model.putOnClipboard() }
                        .help((model.isAlreadyOnClipboard ? Strings.historyCopied : .historyCopy).text)
                        .disabled(model.isAlreadyOnClipboard)
                    Button(Strings.historyEdit.text, systemImage: "pencil") { model.edit() }
                        .keyboardShortcut("e")
                        .help(Strings.historyEdit.text)
                    Button(Strings.historyDelete.text, systemImage: "trash") { model.delete() }
                        .help(Strings.historyDelete.text)
                }
                .disabled(model.actionableClip == nil)
            }
        }
    }
}

// Views of their own, so that typing in one does not build the others again.

private struct ClipList: View {
    let model: HistoryModel
    @FocusState private var isFocused: Bool

    var body: some View {
        let clips = model.clips
        ScrollViewReader { proxy in
            List(selection: Binding(get: { model.selection }, set: { model.select($0) })) {
                ForEach(clips) { ClipRow(clip: $0) }
            }
            .onDeleteCommand { model.delete() }
            // Where the arrow keys, ⌘C and ⌫ belong, when the window opens and
            // again after editing. Left alone, the text takes the focus.
            .focused($isFocused)
            .onAppear { isFocused = true }
            .onChange(of: model.isEditing) { _, isEditing in
                if !isEditing { isFocused = true }
            }
            // Putting a clipping on the clipboard moves it up, perhaps out of
            // sight. The one the user is working with is worth following.
            .onChange(of: clips.first?.id) { _, first in
                if let first, first == model.selection { proxy.scrollTo(first) }
            }
        }
        .overlay {
            if model.isHistoryEmpty {
                ContentUnavailableView(
                    Strings.historyEmpty.text,
                    systemImage: "scissors",
                    description: Text(Strings.historyEmptyHint.text)
                )
            } else if clips.isEmpty {
                ContentUnavailableView(Strings.menuEmptyNoMatches.text, systemImage: "magnifyingglass")
            }
        }
    }
}

private struct ClipDetail: View {
    let model: HistoryModel

    var body: some View {
        if let clip = model.shownClip {
            VStack(spacing: 0) {
                ClipHeader(clip: clip)
                Divider()
                ClipTextView(
                    text: clip.text,
                    isEditing: model.isEditing,
                    onChange: { model.draftChanged(to: $0) },
                    onCancel: { model.cancelEditing() }
                )
            }
            .id(clip.id)
        } else if !model.isHistoryEmpty {
            Text(Strings.historyNoSelection.text).foregroundStyle(.secondary)
        }
    }
}

private struct SourceIcon: View {
    let clip: Clip
    let size: CGFloat

    var body: some View {
        Image(nsImage: AppIcon.image(for: clip.appBundleURL))
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private struct ClipRow: View {
    let clip: Clip

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            SourceIcon(clip: clip, size: 22)
            VStack(alignment: .leading, spacing: 2) {
                // More than two lines can hold at any width the list has.
                Text(clip.singleLine(limit: 200)).lineLimit(2)
                HStack(spacing: 4) {
                    Text(clip.appName ?? Strings.bezelSourceUnknown.text).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(date).lineLimit(1).layoutPriority(1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }

    private var date: String {
        Calendar.current.isDateInToday(clip.date)
            ? clip.date.formatted(date: .omitted, time: .shortened)
            : clip.date.formatted(date: .numeric, time: .omitted)
    }
}

private struct ClipHeader: View {
    let clip: Clip
    @State private var characters: Int?

    var body: some View {
        HStack(spacing: 10) {
            SourceIcon(clip: clip, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(clip.appName ?? Strings.bezelSourceUnknown.text).font(.headline)
                HStack(spacing: 4) {
                    Text(clip.date.formatted(date: .long, time: .shortened))
                    if let characters {
                        Text(verbatim: "·")
                        Text(Strings.historyCharacters.text(count: characters))
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .task(id: clip) { characters = await Self.count(clip.text) }
    }

    /// Walks the whole text, which for a long one is not for the main actor.
    @concurrent
    private static func count(_ text: String) async -> Int { text.count }
}

/// What the main menu offers while the window is open.
struct HistoryCommands: Commands {
    let model: HistoryModel
    let openSettings: (PreferencesTabs.Tab?) -> Void
    let quit: () -> Void

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(Strings.menuAbout.text) { AboutPanel.show() }
        }
        // SwiftUI's own would open the empty scene `PastryApp` has to have.
        CommandGroup(replacing: .appSettings) {
            Button(Strings.menuSettings.text) { openSettings(nil) }.keyboardShortcut(",")
            Button { openSettings(.commandLine) } label: { CommandLineToolView.menuTitle }
        }
        CommandGroup(replacing: .appTermination) {
            Button(Strings.menuQuit.text, action: quit).keyboardShortcut("q")
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            FindCommand(model: model)
        }
        CommandMenu(Strings.historyMenu.text) { ClippingMenu(model: model) }
        // There is no help book, and the menu would only say so.
        CommandGroup(replacing: .help) {}
    }
}

// Views of their own, so that they follow the model.

private struct FindCommand: View {
    let model: HistoryModel

    var body: some View {
        // Not disabled, for the reason given at the toolbar's shortcuts.
        Button(Strings.historyFind.text) { if model.isWindowKey { model.find() } }
            .keyboardShortcut("f")
    }
}

private struct ClippingMenu: View {
    let model: HistoryModel

    var body: some View {
        // ⌘C is Edit › Copy, which reaches the window when the list has the
        // focus; ⌫ is the list's own. Here they would take the keys away from
        // the text and the search field.
        let hasClip = model.actionableClip != nil
        Group {
            Button(Strings.historyCopy.text) { model.putOnClipboard() }
                .disabled(!hasClip || model.isAlreadyOnClipboard)
            Button(Strings.historyEdit.text) { model.edit() }
                .keyboardShortcut("e")
                .disabled(!hasClip)
            Button(Strings.historySave.text) { model.save() }
                .keyboardShortcut("s")
                .disabled(!model.canSave)
            Divider()
            Button(Strings.historyDelete.text) { model.delete() }.disabled(!hasClip)
        }
        .disabled(!model.isWindowKey)
    }
}
