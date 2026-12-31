import SwiftUI

/// Started by `Launcher`, which has the `@main`.
struct PastryApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commands {
            HistoryCommands(
                model: appDelegate.historyModel,
                openSettings: { [appDelegate] in appDelegate.showPreferences($0) },
                quit: { [appDelegate] in appDelegate.quitQuestion.quit() }
            )
        }
    }
}
