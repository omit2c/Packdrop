import PackdropKit
import Sparkle
import SwiftUI
import UniformTypeIdentifiers

@main struct PackdropApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @AppStorage("WelcomeFinished") private var welcomeFinished = false
    /// Only released copies have an address to look for updates. One built from source would replace itself with a release.
    private let updater = (Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? "").isEmpty ? nil
        : SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil).updater

    init() {
        // After welcome, launch into an empty project instead of the Open panel.
        UserDefaults.standard.register(defaults: ["NSShowAppCentricOpenPanelInsteadOfUntitledFile": false])
    }

    var body: some Scene {
        DocumentGroup(newDocument: ProjectDocument()) { file in
            MainView(project: file.$document.project, file: file.fileURL)
                .onAppear(perform: InstallerQuestion.askOnFirstLaunch)
        }
        .defaultSize(width: 1120, height: 700)
        .commands {
            CommandGroup(replacing: .appInfo) {
                SettingsCommand(title: "About Packdrop", delegate: delegate, page: .about)
                if let updater { Button("Check for Updates…") { updater.checkForUpdates() } }
            }
            CommandGroup(replacing: .appSettings) { SettingsCommand(title: "Settings…", delegate: delegate).keyboardShortcut(",") }
            CommandGroup(after: .saveItem) { ProjectCommands() }
            CommandGroup(after: .help) { WelcomeCommand(delegate: delegate) }
            InspectorCommands()
        }

        Window("Welcome to Packdrop", id: OnboardingWindow.id) {
            OnboardingWindow(delegate: delegate)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar).windowResizability(.contentSize).defaultPosition(.center)
        .defaultLaunchBehavior(welcomeFinished ? .suppressed : .presented)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        // Not a `Settings` scene, because that one cannot have a toolbar next to its title.
        Window("Settings", id: SettingsView.window) { SettingsView(delegate: delegate, updater: updater) }
            .defaultSize(width: 800, height: 620).windowToolbarStyle(.unified)
            .defaultLaunchBehavior(.suppressed).restorationBehavior(.disabled)
            .commandsRemoved()                              // it belongs in the app menu only
    }
}

/// A `.packdrop` file. Undo, autosave and recent files come with it.
struct ProjectDocument: FileDocument {
    static let readableContentTypes = [UTType(exportedAs: "io.github.omit2c.packdrop.project", conformingTo: .json)]
    var project = Project()

    init(project: Project = Project()) { self.project = project }
    init(configuration: ReadConfiguration) throws {
        project = try Project(json: configuration.file.regularFileContents ?? Data())
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try project.json())
    }
}

/// Lets a running job eject its disks before the app quits.
@MainActor @Observable final class AppDelegate: NSObject, NSApplicationDelegate {
    var welcomeSession = UUID()
    var settings = PageHistory(SettingsPage.general)
    private(set) var isTerminating = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        isTerminating = true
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

private struct WelcomeCommand: View {
    let delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Welcome to Packdrop") {
            delegate.welcomeSession = UUID()
            openWindow(id: OnboardingWindow.id)
        }
    }
}

private struct SettingsCommand: View {
    let title: LocalizedStringKey
    let delegate: AppDelegate
    var page: SettingsPage?
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(title) {
            if let page { delegate.settings.show(page) }
            openWindow(id: SettingsView.window)
        }
    }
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
