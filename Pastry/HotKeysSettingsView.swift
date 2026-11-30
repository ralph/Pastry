import SwiftUI

/// The Hotkeys tab: one recorder, for the combination that summons the bezel.
struct HotKeysSettingsView: View {
    @Bindable var preferences: Preferences

    /// Set when a keystroke was refused, and cleared by the next recording.
    /// Separate from `preferences.hotKeyIsUnavailable`, which is about a
    /// combination Carbon would not give us rather than one we would not
    /// accept.
    @State private var rejection: String?

    var body: some View {
        Form {
            Section {
                LabeledContent(Strings.settingsHotKeysRecorder.text) {
                    KeyRecorder(title: preferences.hotKey.displayString, onOutcome: handle)
                        .frame(width: 160, height: 24)
                }
            } footer: {
                Text(footerText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var footerText: String {
        if let rejection { return rejection }
        if preferences.hotKeyIsUnavailable {
            // Not "another app is using it": macOS does not report hotkey
            // conflicts at all — verified, both ordinary and exclusive
            // registration succeed while another application holds the same
            // combination — so this only ever means the registration itself
            // failed, and we cannot say why.
            return Strings.settingsHotKeysUnavailable.text
        }
        return Strings.settingsHotKeysHint.text
    }

    private func handle(_ outcome: HotKeyRecordingOutcome) {
        switch outcome {
        case .recorded(let combination):
            rejection = nil
            preferences.hotKey = combination
        case .cancelled:
            rejection = nil
        case .needsAModifier:
            rejection = Strings.settingsHotKeysNeedsModifier.text
        }
    }
}
