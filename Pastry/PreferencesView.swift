import SwiftUI

/// The Preferences window's content.
struct PreferencesView: View {
    @Bindable var preferences: Preferences

    var body: some View {
        TabView {
            GeneralSettingsView(preferences: preferences)
                .tabItem { Label(Strings.settingsTabGeneral.text, systemImage: "gearshape") }
            HotKeysSettingsView(preferences: preferences)
                .tabItem { Label(Strings.settingsTabHotKeys.text, systemImage: "keyboard") }
        }
        .padding(20)
        .frame(width: 440)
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
///
/// What is being typed stays in the field until Return is pressed or the
/// field is left, and it stays text: a `TextField` with a format hands over
/// every keystroke that makes a number, and keeps the last one when the field
/// is emptied. Lowering this count deletes clippings, and typing 100 passes
/// through 1.
private struct RememberField: View {
    @Bindable var preferences: Preferences
    @State private var typed = ""
    @FocusState private var isEditing: Bool

    var body: some View {
        LabeledContent(Strings.settingsRememberLabel.text) {
            HStack(spacing: 6) {
                TextField(Strings.settingsRememberLabel.text, text: $typed)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                    .focused($isEditing)
                    .onSubmit(confirm)
                    .onChange(of: isEditing) { if !isEditing { confirm() } }
                Stepper(
                    Strings.settingsRememberLabel.text,
                    value: $preferences.rememberCount,
                    in: Preferences.rememberRange,
                    step: 10
                )
            }
            .labelsHidden()
        }
        .onChange(of: preferences.rememberCount, initial: true) { showCount() }
    }

    private func confirm() {
        if let count = try? Int(typed, format: .number) { preferences.rememberCount = count }
        // Clamped, or not a number at all: say what counts now.
        showCount()
    }

    private func showCount() {
        typed = preferences.rememberCount.formatted(.number)
    }
}
