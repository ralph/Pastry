import Foundation

/// The switch in the settings that lets the `pastry` command read the history.
enum CommandLineAccess {
    static let key = "allowsCommandLine"

    /// What the user has stored, and nothing else. `UserDefaults` would also take the value from the arguments of the
    /// process: `pastry search -- -allowsCommandLine YES` would turn the switch on for itself.
    static func isAllowed(
        in defaults: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier
    ) -> Bool {
        guard let domain else { return false }
        return defaults.persistentDomain(forName: domain)?[key] as? Bool ?? false
    }
}
