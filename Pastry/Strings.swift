import Foundation

/// Every piece of text the app shows a person, keyed into
/// `Localizable.xcstrings`.
///
/// One case per string, and the case's raw value *is* the catalog key, so the
/// code and the catalog have a single source of truth: a key that exists in
/// one and not the other is caught by `StringsTests` rather than by a user
/// reading `settings.window.title` in a title bar. `CaseIterable` is what
/// lets that test walk the whole set without a list to keep in step.
///
/// Keys are `area.thing.role` and deliberately say nothing about the English
/// wording, so rephrasing a sentence is not a rename. The one exception is
/// noted in the catalog: `settings.general.counts.footer` quotes
/// `settings.general.remember.label`, and a translator who changes one has to
/// change the other.
enum Strings: String, CaseIterable {
    case bezelClipEmpty = "bezel.clip.empty.label"
    case bezelPosition = "bezel.position.label"
    case bezelSourceUnknown = "bezel.source.unknown.label"
    case exportFileName = "export.filename.label"
    case historyCancel = "history.cancel.button"
    case historyCharacters = "history.characters.value"
    case historyCopied = "history.copied.hint"
    case historyCopy = "history.copy.button"
    case historyDelete = "history.delete.button"
    case historyDiscard = "history.discard.button"
    case historyEdit = "history.edit.button"
    case historyEmptyHint = "history.empty.hint"
    case historyEmpty = "history.empty.label"
    case historyFind = "history.find.label"
    case historyMenu = "history.menu.title"
    case historyNoSelection = "history.noselection.label"
    case historySave = "history.save.button"
    case historySearch = "history.search.placeholder"
    case historyUnsavedMessage = "history.unsaved.message"
    case historyUnsavedTitle = "history.unsaved.title"
    case keyEnd = "key.end.label"
    case keyEnter = "key.enter.label"
    case keyEscape = "key.escape.label"
    case keyHome = "key.home.label"
    case keyPageDown = "key.pagedown.label"
    case keyPageUp = "key.pageup.label"
    case keyReturn = "key.return.label"
    case keySpace = "key.space.label"
    case keyTab = "key.tab.label"
    case keyUnknown = "key.unknown.label"
    case menuAbout = "menu.about.label"
    case menuAllClippings = "menu.allclippings.label"
    case menuAllClippingsExport = "menu.allclippings.export.label"
    case menuAllClippingsPaste = "menu.allclippings.paste.label"
    case menuClearAll = "menu.clearall.label"
    case menuEmptyNoClippings = "menu.empty.noclippings.label"
    case menuEmptyNoMatches = "menu.empty.nomatches.label"
    case menuOpen = "menu.open.label"
    case menuQuit = "menu.quit.label"
    case menuSettings = "menu.settings.label"
    case quitCloseWindow = "quit.closewindow.button"
    case quitMessage = "quit.confirm.message"
    case quitTitle = "quit.confirm.title"
    case settingsClippingsValue = "settings.general.clippings.value"
    case settingsCountsFooter = "settings.general.counts.footer"
    case settingsDisplayLabel = "settings.general.display.label"
    case settingsLaunchAtLogin = "settings.general.launchatlogin.label"
    case settingsLoginItemOpen = "settings.general.loginitem.open.button"
    case settingsLoginItemPending = "settings.general.loginitem.pending.label"
    case settingsPasteImmediately = "settings.general.pasteimmediately.label"
    case settingsPasteImmediatelyFooter = "settings.general.pasteimmediately.footer"
    case settingsRememberLabel = "settings.general.remember.label"
    case settingsHotKeysHint = "settings.hotkeys.hint.footer"
    case settingsHotKeysNeedsModifier = "settings.hotkeys.needsmodifier.footer"
    case settingsHotKeysRecorder = "settings.hotkeys.recorder.label"
    case settingsHotKeysRecording = "settings.hotkeys.recording.placeholder"
    case settingsHotKeysUnavailable = "settings.hotkeys.unavailable.footer"
    case settingsTabGeneral = "settings.tab.general.label"
    case settingsTabHotKeys = "settings.tab.hotkeys.label"
    case settingsWindowTitle = "settings.window.title"

    /// The catalog's name, which is also the name of the `.strings` table
    /// Xcode compiles it into. Internal so the tests can read the same table.
    static let table = "Localizable"

    /// The bundle the catalog is compiled into: this module's own, which
    /// under `xcodebuild test` is the app the test code is injected into
    /// rather than the test bundle.
    static let bundle = #bundle

    /// The text for the language the app is running in.
    ///
    /// A resolved `String`, not a `LocalizedStringKey`: AppKit — the menu, the
    /// window title, the recorder's button — can only take one, and SwiftUI
    /// renders a `String` verbatim, which is right for text that has already
    /// been looked up.
    var text: String {
        Self.bundle.localizedString(forKey: rawValue, value: nil, table: Self.table)
    }

    /// The text for a number of things, in the plural form that number takes.
    ///
    /// The same call as `text(_:)` — `localizedStringWithFormat` is defined as
    /// `String(format:locale:arguments:)`, and both resolve the `%#@…@` a
    /// plural compiles to. The label is the whole point: at the call site it
    /// says a plural form is being chosen, not a number substituted.
    func text(count: Int) -> String {
        String.localizedStringWithFormat(text, count)
    }

    /// The text with its positional placeholders filled in.
    func text(_ arguments: CVarArg...) -> String {
        String(format: text, locale: .current, arguments: arguments)
    }
}
