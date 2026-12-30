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
    /// The file somebody is asked about. Only this one may be replaced.
    @State private var existing: URL?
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
                Inspector(project: $project, live: live, identity: $identity, app: scene.app, volumeIcon: scene.volumeIcon, base: base, commit: commit, chooseApp: chooseApp)
                    .inspectorColumnWidth(min: 300, ideal: 330, max: 420)
            }
            .toolbar { toolbar }
            .dropDestination(for: URL.self) { urls, _ in take(urls) } isTargeted: { isTargeted = $0 }
            .task(id: PreviewScene.Input(project: shown, base: base, isActive: isActive)) { await scene.update(shown, base: base) }
            .onAppear(perform: adoptDuplicate)
            .onChange(of: file) { old, new in follow(from: old, to: new) }
            .onChange(of: isActive, initial: true) { if isActive, let file { Self.lastFolder = file.deletingLastPathComponent() } }
            .focusedSceneValue(\.projectActions, ProjectActions(chooseApp: chooseApp, create: scene.app == nil ? nil : { create() }))
            .sheet(item: $job) { PackingSheet(job: $0) }
            .confirmationDialog(Text("“\(existing?.lastPathComponent ?? "")” already exists. Do you want to replace it?"),
                                isPresented: Binding { existing != nil } set: { if !$0 { existing = nil } }, presenting: existing) { file in
                Button("Replace", role: .destructive) { create(replacing: file) }
            } message: { _ in Text("The old image can’t be restored.") }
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
                try changed.takeApp(at: url, base: base)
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

    /// Paths start at the project file, so they change when it is saved somewhere else.
    private func follow(from old: URL?, to new: URL?) {
        guard let new else { return }
        let root = URL(filePath: "/")
        var moved = project
        moved.rebase(from: old?.deletingLastPathComponent() ?? root, to: new.deletingLastPathComponent())
        guard moved != project else { return }
        project = moved
        // Right away, because the file was written with the old paths a moment ago.
        DispatchQueue.main.async { NSDocumentController.shared.document(for: new)?.save(nil) }
    }

    private static var lastFolder: URL?

    /// "Duplicate" makes a project without a file. Its paths still start at the original, which was in front until now.
    private func adoptDuplicate() {
        guard file == nil, project.hasRelativePaths, let folder = Self.lastFolder else { return }
        project.rebase(from: folder, to: base)
    }

    // MARK: Create

    private func create(replacing approved: URL? = nil) {
        commit()
        // A text field may still hold what was typed last.
        NSApp.keyWindow?.makeFirstResponder(nil)
        DispatchQueue.main.async {
            var packer = Packer(project: project, base: base, identity: project.signingIdentity == identity?.name ? identity : nil)
            do {
                let output = try packer.outputURL(for: try packer.appInfo())
                packer.overwrite = output == approved
                if !packer.overwrite, FileManager.default.fileExists(atPath: output.path) { existing = output; return }
                job = PackingJob(packer, name: output.lastPathComponent)
            } catch { problem = (error as? PackError)?.message }
        }
    }
}

extension Project {
    mutating func takeApp(at url: URL, base: URL) throws {
        guard url.pathExtension.lowercased() == "app" else { throw PackError.notAnApp(url.lastPathComponent) }
        let bundle = try AppInfo(url: url)
        // Keep the output folder when replacing an app.
        if app.isEmpty {
            let folder = bundle.url.deletingLastPathComponent()
            let isInstalled = folder.path.hasPrefix("/Applications") || !FileManager.default.isWritableFile(atPath: folder.path)
            outputFolder = Self.relative(isInstalled ? .downloadsDirectory : folder, to: base)
        }
        app = Self.relative(bundle.url, to: base)
    }
}

extension View {
    /// The one main button.
    @ViewBuilder func prominent() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glassProminent).buttonBorderShape(.capsule) } else { buttonStyle(.borderedProminent) }
    }
    @ViewBuilder func glass(shape: ButtonBorderShape? = nil) -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glass).buttonBorderShape(shape ?? .capsule)
        } else {
            buttonStyle(.bordered).buttonBorderShape(shape ?? .automatic)
        }
    }
}
