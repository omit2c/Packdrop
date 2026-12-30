import PackdropKit
import SwiftUI
import UniformTypeIdentifiers

@main struct PackdropApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    init() {
        // Start with an empty window to drop an app on, not with a panel to open files.
        UserDefaults.standard.register(defaults: ["NSShowAppCentricOpenPanelInsteadOfUntitledFile": false])
    }

    var body: some Scene {
        DocumentGroup(newDocument: ProjectDocument()) { file in
            MainView(project: file.$document.project, file: file.fileURL)
        }
        .defaultSize(width: 1120, height: 700)
        .commands {
            CommandGroup(replacing: .appInfo) { AboutCommand() }
            CommandGroup(after: .saveItem) { ProjectCommands() }
            InspectorCommands()
        }

        Window("About Packdrop", id: AboutView.window) { AboutView() }
            .windowStyle(.hiddenTitleBar).windowResizability(.contentSize).defaultPosition(.center)
            .defaultLaunchBehavior(.suppressed).restorationBehavior(.disabled)
            .commandsRemoved()                              // it belongs in the app menu only
    }
}

/// A `.packdrop` file. Undo, autosave and recent files come with it.
struct ProjectDocument: FileDocument {
    static let readableContentTypes = [UTType(exportedAs: "io.github.omit2c.packdrop.project", conformingTo: .json)]
    var project = Project()

    init() {}
    init(configuration: ReadConfiguration) throws {
        project = try Project(json: configuration.file.regularFileContents ?? Data())
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try project.json())
    }
}

/// Lets a running job eject its disks before the app quits.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let jobs = PackingJob.running
        guard !jobs.isEmpty else { return .terminateNow }
        Task {
            for job in jobs { job.cancel() }                // all at once, or the last one could still finish
            for job in jobs { await job.wait() }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

private struct AboutCommand: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View { Button("About Packdrop") { openWindow(id: AboutView.window) } }
}

/// The front window's actions, for the menu bar.
struct ProjectActions {
    var chooseApp: () -> Void
    var create: (() -> Void)?
}

extension FocusedValues { @Entry var projectActions: ProjectActions? }

private struct ProjectCommands: View {
    @FocusedValue(\.projectActions) private var actions

    var body: some View {
        Divider()
        Button("Choose App…") { actions?.chooseApp() }
            .keyboardShortcut("o", modifiers: [.command, .shift]).disabled(actions == nil)
        Button("Create Disk Image") { actions?.create?() }
            .keyboardShortcut(.return).disabled(actions?.create == nil)
    }
}
