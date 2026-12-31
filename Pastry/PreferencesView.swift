import SwiftUI

/// Which tab the Preferences window shows, for a menu item that leads to one.
@MainActor
@Observable
final class PreferencesTabs {
    enum Tab: CaseIterable { case general, hotKeys, commandLine }

    var selected = Tab.general {
        didSet { if selected != oldValue { onSelect?() } }
    }

    /// For the window, which is as high as its tab.
    @ObservationIgnored var onSelect: (() -> Void)?
}

/// The Preferences window's content.
struct PreferencesView: View {
    @Bindable var preferences: Preferences
    @Bindable var tabs: PreferencesTabs

    var body: some View {
        TabView(selection: $tabs.selected) {
            content(of: .general)
                .tabItem { Label(Strings.settingsTabGeneral.text, systemImage: "gearshape") }
                .tag(PreferencesTabs.Tab.general)
            content(of: .hotKeys)
                .tabItem { Label(Strings.settingsTabHotKeys.text, systemImage: "keyboard") }
                .tag(PreferencesTabs.Tab.hotKeys)
            content(of: .commandLine)
                .tabItem { Label { CommandLineToolView.title } icon: { Image(systemName: "terminal") } }
                .tag(PreferencesTabs.Tab.commandLine)
        }
        .padding(Self.padding)
        .frame(width: Self.width)
    }

    /// The tabs are in the title bar. If they do not fit beside the window's
    /// buttons, macOS hides them all behind a chevron, and German has the
    /// longest names.
    private static let width: CGFloat = 580
    private static let padding: CGFloat = 20

    @ViewBuilder
    private func content(of tab: PreferencesTabs.Tab) -> some View {
        switch tab {
        case .general: GeneralSettingsView(preferences: preferences)
        case .hotKeys: HotKeysSettingsView(preferences: preferences)
        case .commandLine: CommandLineToolView(preferences: preferences)
        }
    }

    /// How much room a tab needs to show everything without scrolling. Never
    /// less than the first: the others can get a warning later.
    func size(for tab: PreferencesTabs.Tab) -> CGSize {
        let sizes = Set([.general, tab]).map(fittingSize(of:))
        return CGSize(width: Self.width, height: sizes.map(\.height).max() ?? 0)
    }

    private func fittingSize(of tab: PreferencesTabs.Tab) -> CGSize {
        NSHostingController(
            rootView: content(of: tab)
                .fixedSize(horizontal: false, vertical: true)
                .padding(Self.padding)
                .frame(width: Self.width)
        ).view.fittingSize
    }
}

struct GeneralSettingsView: View {
    @Bindable var preferences: Preferences

    var body: some View {
        Form {
            Section {
                RememberField(preferences: preferences)
                Stepper(value: $preferences.displayCount, in: Preferences.displayRange) {
                    LabeledContent(
                        Strings.settingsDisplayLabel.text,
                        value: Strings.settingsClippingsValue.text(count: preferences.displayCount)
                    )
                }
            } footer: {
                Text(Strings.settingsCountsFooter.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(Strings.settingsPasteImmediately.text, isOn: $preferences.pastesImmediately)
            } footer: {
                Text(Strings.settingsPasteImmediatelyFooter.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(Strings.settingsLaunchAtLogin.text, isOn: $preferences.launchAtLogin)
                if preferences.loginItemNeedsApproval {
                    // macOS answers register() with "waiting for approval"
                    // rather than an error, and nothing happens at login
                    // until the user allows it — so say so rather than
                    // showing a toggle that looks done.
                    HStack(spacing: 8) {
                        // Wraps rather than truncating: this sentence is
                        // the longest in the window, and a translation of it
                        // can be half again as wide as the English.
                        Text(Strings.settingsLoginItemPending.text)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(Strings.settingsLoginItemOpen.text) { preferences.openLoginItemSettings() }
                            .buttonStyle(.link)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// How many clippings to keep: a field beside the stepper, because the range
/// is too long to click through.
private struct RememberField: View {
    @Bindable var preferences: Preferences

    var body: some View {
        LabeledContent(Strings.settingsRememberLabel.text) {
            HStack(spacing: 6) {
                CountField(label: Strings.settingsRememberLabel.text, count: $preferences.rememberCount)
                    .frame(width: 64)
                Stepper(
                    Strings.settingsRememberLabel.text,
                    value: $preferences.rememberCount,
                    in: Preferences.rememberRange,
                    step: 10
                )
                .labelsHidden()
            }
        }
    }
}

/// A number that counts only once it has been typed out: at Return, or when
/// the field is left.
///
/// Lowering Remember deletes clippings, and typing 100 passes through 1. A
/// SwiftUI `TextField` with a format hands over every step of that. One with
/// text and a focus state did better, but on losing the focus it could still
/// see the text of a moment before. AppKit says when editing ended, and by
/// then the field holds what the user typed.
private struct CountField: NSViewRepresentable {
    let label: String
    @Binding var count: Int

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: "")
        field.alignment = .right
        field.setAccessibilityLabel(label)
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.count = $count
        // Not on every update, which would take away what is being typed.
        if context.coordinator.shown != count { context.coordinator.show(count, in: field) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(count: $count) }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var count: Binding<Int>
        private(set) var shown: Int?

        init(count: Binding<Int>) {
            self.count = count
        }

        func show(_ count: Int, in field: NSTextField) {
            shown = count
            field.stringValue = count.formatted(.number)
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            if let typed = try? Int(field.stringValue, format: .number) { count.wrappedValue = typed }
            // Clamped, or not a number at all: say what counts now.
            show(count.wrappedValue, in: field)
        }
    }
}
