import AppKit
import SwiftUI

/// The tab in the settings that sets up the `pastry` command.
struct CommandLineToolView: View {
    @Bindable var preferences: Preferences
    /// Puts a text on the clipboard, without Pastry recording it.
    let copy: (String) async -> Void

    static let title = Text(Texts.title)
    static let menuTitle = Text(Texts.menuTitle)

    @State private var isChoosingFolder = false
    @State private var message: Message?

    private enum Message {
        case success(LocalizedStringResource)
        case failure(LocalizedStringResource)
    }

    var body: some View {
        Form {
            Section {
                Text(Texts.intro)
                Toggle(isOn: $preferences.allowsCommandLine) { Text(Texts.access) }
            } footer: {
                Text(Texts.accessFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                row(Texts.folder, hint: Texts.folderHint, button: Texts.chooseFolder) {
                    isChoosingFolder = true
                }
                row(Texts.admin, hint: Texts.adminHint, button: Texts.copyCommand) {
                    copyToClipboard(CommandLineTool.installCommand(script: scriptPath))
                }
                row(Texts.direct, hint: Texts.directHint, button: Texts.copyPath) {
                    copyToClipboard(CommandLineTool.quoted(scriptPath))
                }
            } footer: {
                // In place of the footer, because the window is only as high
                // as the tab was without a message.
                Group {
                    if let message {
                        label(for: message)
                    } else {
                        Text(Texts.uninstall).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder], onCompletion: install)
        .fileDialogDefaultDirectory(URL(filePath: "/opt/homebrew/bin", directoryHint: .isDirectory))
        .fileDialogMessage(Text(Texts.panelMessage))
        .fileDialogConfirmationLabel(Text(Texts.panelConfirm))
    }

    private func row(
        _ title: LocalizedStringResource, hint: LocalizedStringResource, button: LocalizedStringResource,
        action: @escaping () -> Void
    ) -> some View {
        LabeledContent {
            Button(button, action: action)
        } label: {
            Text(title)
            Text(hint)
        }
    }

    @ViewBuilder
    private func label(for message: Message) -> some View {
        switch message {
        case let .success(text):
            Label { Text(text) } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
        case let .failure(text):
            Label { Text(text) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
        }
    }

    private var scriptPath: String { CommandLineTool.script?.path(percentEncoded: false) ?? "" }

    private func copyToClipboard(_ text: String) {
        Task {
            await copy(text)
            message = .success(Texts.copied)
        }
    }

    private func install(_ result: Result<URL, any Error>) {
        guard let folder = try? result.get(), let script = CommandLineTool.script else { return }
        let hasAccess = folder.startAccessingSecurityScopedResource()
        defer { if hasAccess { folder.stopAccessingSecurityScopedResource() } }
        // Foundation's own abbreviation takes the sandbox container for the home folder.
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        let fullPath = folder.path(percentEncoded: false)
        let path = fullPath.hasPrefix(home + "/") ? "~" + fullPath.dropFirst(home.count) : fullPath
        do {
            try CommandLineTool.install(in: folder, script: script)
            message = .success(Texts.installed(path))
        } catch .nameTaken {
            message = .failure(Texts.nameTaken(path))
        } catch {
            message = .failure(Texts.notWritable(path))
        }
    }
}

/// The texts are in CommandLineTool.xcstrings, so the app's own catalog stays as it is.
private nonisolated enum Texts {
    static let title = LocalizedStringResource("title", defaultValue: "Command Line Tool", table: "CommandLineTool")
    static let menuTitle = LocalizedStringResource("menuTitle", defaultValue: "Install Command Line Tool…", table: "CommandLineTool")
    static let access = LocalizedStringResource("access", defaultValue: "Let the command read the history", table: "CommandLineTool")
    static let accessFooter = LocalizedStringResource("accessFooter", defaultValue: "On, every program you run can read your clippings with the command, including any passwords among them. The command never changes them.", table: "CommandLineTool")
    static let intro = LocalizedStringResource("intro", defaultValue: "Use Pastry in the terminal with the command “pastry”. Assistants such as Claude can use it too.", table: "CommandLineTool")
    static let folder = LocalizedStringResource("folder", defaultValue: "Install in a folder", table: "CommandLineTool")
    static let folderHint = LocalizedStringResource("folderHint", defaultValue: "Choose a folder your terminal searches, such as /opt/homebrew/bin.", table: "CommandLineTool")
    static let chooseFolder = LocalizedStringResource("chooseFolder", defaultValue: "Choose Folder…", table: "CommandLineTool")
    static let admin = LocalizedStringResource("admin", defaultValue: "Install for every shell", table: "CommandLineTool")
    static let adminHint = LocalizedStringResource("adminHint", defaultValue: "Run the command in the terminal. It asks for your Mac password.", table: "CommandLineTool")
    static let copyCommand = LocalizedStringResource("copyCommand", defaultValue: "Copy Command", table: "CommandLineTool")
    static let direct = LocalizedStringResource("direct", defaultValue: "Use without installing", table: "CommandLineTool")
    static let directHint = LocalizedStringResource("directHint", defaultValue: "The full path always works.", table: "CommandLineTool")
    static let copyPath = LocalizedStringResource("copyPath", defaultValue: "Copy Path", table: "CommandLineTool")
    static let uninstall = LocalizedStringResource("uninstall", defaultValue: "“pastry --help” shows what the command can do. To uninstall it, delete the file “pastry” from the folder.", table: "CommandLineTool")
    static let panelMessage = LocalizedStringResource("panelMessage", defaultValue: "Choose a folder for the command “pastry”.", table: "CommandLineTool")
    static let panelConfirm = LocalizedStringResource("panelConfirm", defaultValue: "Install", table: "CommandLineTool")
    static let copied = LocalizedStringResource("copied", defaultValue: "Copied. Paste it into the terminal.", table: "CommandLineTool")
    static func installed(_ folder: String) -> LocalizedStringResource {
        LocalizedStringResource("installed", defaultValue: "“pastry” is installed in \(folder).", table: "CommandLineTool")
    }
    static func nameTaken(_ folder: String) -> LocalizedStringResource {
        LocalizedStringResource("nameTaken", defaultValue: "\(folder) already has another file named “pastry”. Choose a different folder.", table: "CommandLineTool")
    }
    static func notWritable(_ folder: String) -> LocalizedStringResource {
        LocalizedStringResource("notWritable", defaultValue: "Pastry can’t write to \(folder). Choose a different folder or copy the command for the terminal.", table: "CommandLineTool")
    }
}

#Preview {
    CommandLineToolView(preferences: Preferences(loginItem: SystemLoginItem())) { _ in }
}
