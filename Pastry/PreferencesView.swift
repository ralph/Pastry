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
                // Steppers rather than free text fields: the range is the
                // whole of the validation, and a stepper cannot express a
                // value outside it.
                Stepper(value: $preferences.rememberCount, in: Preferences.countRange) {
                    LabeledContent(
                        Strings.settingsRememberLabel.text,
                        value: Strings.settingsClippingsValue.text(count: preferences.rememberCount)
                    )
                }
                Stepper(value: $preferences.displayCount, in: Preferences.countRange) {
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
