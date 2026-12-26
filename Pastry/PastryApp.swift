import SwiftUI

@main
struct PastryApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commands {
            HistoryCommands(
                model: appDelegate.historyModel,
                openSettings: { [appDelegate] in appDelegate.showPreferences() },
                quit: { [appDelegate] in appDelegate.quitQuestion.quit() }
            )
        }
    }
}
