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
                rememberField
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

    /// A field beside the stepper, because the range is too long to click
    /// through.
    ///
    /// `format:` hands over a number only once it has been typed out and
    /// confirmed. That matters: lowering this count deletes clippings, and
    /// typing 100 passes through 1.
    private var rememberField: some View {
        LabeledContent(Strings.settingsRememberLabel.text) {
            HStack(spacing: 6) {
                TextField(
                    Strings.settingsRememberLabel.text,
                    value: $preferences.rememberCount,
                    format: .number
                )
                .multilineTextAlignment(.trailing)
                .frame(width: 64)
                Stepper(
                    Strings.settingsRememberLabel.text,
                    value: $preferences.rememberCount,
                    in: Preferences.rememberRange,
                    step: 10
                )
            }
            .labelsHidden()
        }
    }
}
