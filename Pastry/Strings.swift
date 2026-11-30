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
    case menuClearAll = "menu.clearall.label"
    case menuEmptyNoClippings = "menu.empty.noclippings.label"
    case menuEmptyNoMatches = "menu.empty.nomatches.label"
    case menuMergeAll = "menu.mergeall.label"
    case menuQuit = "menu.quit.label"
    case menuSettings = "menu.settings.label"
    case settingsClippingsValue = "settings.general.clippings.value"
    case settingsCountsFooter = "settings.general.counts.footer"
    case settingsDisplayLabel = "settings.general.display.label"
    case settingsLaunchAtLogin = "settings.general.launchatlogin.label"
    case settingsLoginItemOpen = "settings.general.loginitem.open.button"
    case settingsLoginItemPending = "settings.general.loginitem.pending.label"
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

    /// The bundle the catalog is compiled into.
    ///
    /// Found through a type in this target rather than as `Bundle.main`: under
    /// `xcodebuild test` the test code is injected into the app, and resolving
    /// by type keeps that from mattering.
    static let bundle = Bundle(for: BundleMarker.self)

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
    /// `localizedStringWithFormat` rather than `String(format:)`, because only
    /// it resolves the plural variations the catalog compiles into a
    /// `.stringsdict`; `String(format:)` would return the `%#@…@` scaffolding.
    func text(count: Int) -> String {
        String.localizedStringWithFormat(text, count)
    }

    /// The text with its positional placeholders filled in.
    func text(_ arguments: CVarArg...) -> String {
        String(format: text, locale: .current, arguments: arguments)
    }
}

/// Only ever used as a `Bundle(for:)` argument — see `Strings.bundle`.
private final class BundleMarker {}
