import PackdropKit
import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @Binding var project: Project
    let file: URL?

    /// What is on the screen while something is dragged. It becomes one undo step when the drag ends.
    @State private var draft: Project?
    @State private var scene = PreviewScene()
    @State private var job: PackingJob?
    @State private var identity: Identity?
    @State private var asksToReplace = false
    @State private var problem: LocalizedStringResource?
    @State private var showsInspector = true
    @State private var isTargeted = false
    @AppStorage("previewIsDark") private var isDark = false
    @Environment(\.appearsActive) private var isActive

    private var base: URL { file?.deletingLastPathComponent() ?? URL(filePath: "/") }
    private var shown: Project { draft ?? project }
    private var live: Binding<Project> { Binding { shown } set: { draft = $0 } }

    var body: some View {
        PreviewArea(project: live, scene: scene, isDark: isDark, isTargeted: isTargeted, commit: commit, chooseApp: chooseApp)
            .frame(minWidth: 460, minHeight: 420)
            .inspector(isPresented: $showsInspector) {
                Inspector(project: $project, live: live, identity: $identity, app: scene.app, base: base, commit: commit, chooseApp: chooseApp)
                    .inspectorColumnWidth(min: 300, ideal: 330, max: 420)
            }
            .toolbar { toolbar }
            .dropDestination(for: URL.self) { urls, _ in take(urls) } isTargeted: { isTargeted = $0 }
            .task(id: PreviewScene.Input(project: shown, base: base, isActive: isActive)) { await scene.update(shown, base: base) }
            .onChange(of: file) { old, new in follow(from: old, to: new) }
            .focusedSceneValue(\.projectActions, ProjectActions(chooseApp: chooseApp, create: scene.app == nil ? nil : { create() }))
            .sheet(item: $job) { PackingSheet(job: $0) }
            .confirmationDialog(Text("“\(outputName)” already exists. Do you want to replace it?"), isPresented: $asksToReplace) {
                Button("Replace", role: .destructive) { create(overwrite: true) }
            } message: { Text("The old image can’t be restored.") }
            .alert(Text(problem ?? ""), isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {}
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem {
            Picker("Preview Appearance", selection: $isDark) {
                Label("Light", systemImage: "sun.max").tag(false)
                Label("Dark", systemImage: "moon").tag(true)
            }
            .pickerStyle(.segmented).help("Show the preview in light or dark mode")
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Create") { create() }
                .prominent().disabled(scene.app == nil).help("Create the disk image (⌘↩)")
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Inspector", systemImage: "sidebar.trailing") { showsInspector.toggle() }.help("Show or hide the settings")
        }
    }

    // MARK: Changes

    private func commit() {
        if let draft, draft != project { project = draft }
        draft = nil
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = project.app.isEmpty ? nil : Project.resolve(project.app, base: base).deletingLastPathComponent()
        if panel.runModal() == .OK, let url = panel.url { _ = take([url]) }
    }

    /// An app is packed, a picture becomes the background.
    private func take(_ urls: [URL]) -> Bool {
        guard let url = urls.first else { return false }
        var changed = project
        if url.pathExtension.lowercased() == "app" {
            do {
                let app = try AppInfo(url: url)
                // Only for the first app. Later ones keep the folder that was chosen.
                if project.app.isEmpty { changed.output = Project.relative(Self.outputFolder(for: app.url), to: base) + "/" + changed.output }
                changed.app = Project.relative(app.url, to: base)
            } catch { problem = (error as? PackError)?.message; return false }
        } else if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true {
            changed.background = .picture(Project.relative(url, to: base))
        } else {
            problem = PackError.notAnApp(url.lastPathComponent).message
            return false
        }
        project = changed
        return true
    }

    /// Next to the app, unless it is installed.
    private static func outputFolder(for app: URL) -> URL {
        let folder = app.deletingLastPathComponent()
        let isInstalled = folder.path.hasPrefix("/Applications") || !FileManager.default.isWritableFile(atPath: folder.path)
        return isInstalled ? .downloadsDirectory : folder
    }

    /// Paths start at the project file, so they change when it is saved somewhere else.
    private func follow(from old: URL?, to new: URL?) {
        guard let new else { return }
        let root = URL(filePath: "/")
        var moved = project
        moved.rebase(from: old?.deletingLastPathComponent() ?? root, to: new.deletingLastPathComponent())
        guard moved != project else { return }
        project = moved
        // Right away, or the first saved version would have the long paths in it.
        DispatchQueue.main.async { NSApp.sendAction(#selector(NSDocument.save(_:)), to: nil, from: nil) }
    }

    // MARK: Create

    private var outputName: String {
        scene.app.flatMap { try? Packer(project: project, base: base).outputURL(for: $0).lastPathComponent } ?? ""
    }

    private func create(overwrite: Bool = false) {
        commit()
        // A text field may still hold what was typed last.
        NSApp.keyWindow?.makeFirstResponder(nil)
        DispatchQueue.main.async {
            let packer = Packer(project: project, base: base, overwrite: overwrite, identity: project.signingIdentity == identity?.name ? identity : nil)
            do {
                let output = try packer.outputURL(for: try packer.appInfo())
                if !overwrite, FileManager.default.fileExists(atPath: output.path) { asksToReplace = true; return }
                job = PackingJob(packer, name: output.lastPathComponent)
            } catch { problem = (error as? PackError)?.message }
        }
    }
}

extension View {
    /// The one main button.
    @ViewBuilder func prominent() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glassProminent).buttonBorderShape(.capsule) } else { buttonStyle(.borderedProminent) }
    }
    @ViewBuilder func glass() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glass).buttonBorderShape(.capsule) } else { buttonStyle(.bordered) }
    }
}
