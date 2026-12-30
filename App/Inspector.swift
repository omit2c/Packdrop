import PackdropKit
import SwiftUI
import UniformTypeIdentifiers

struct Inspector: View {
    @Binding var project: Project
    /// For sliders: shown at once, saved when they are let go.
    @Binding var live: Project
    @Binding var identity: Identity?
    let app: AppInfo?
    let volumeIcon: NSImage?
    let base: URL
    let commit: () -> Void, chooseApp: () -> Void

    @State private var identities: [Identity] = []
    @State private var isSliding = false

    var body: some View {
        Form {
            appSection
            windowSection
            backgroundSection
            signingSection
        }
        .formStyle(.grouped)
        .task {
            identities = (try? await Identity.all()) ?? []
            findIdentity()
        }
        .onChange(of: project.signingIdentity) { findIdentity() }      // also after undo
    }

    private func findIdentity() {
        guard identity?.name != project.signingIdentity else { return }
        identity = project.signingIdentity.flatMap { try? Identity.find($0, in: identities) }
    }

    // MARK: App

    private var appSection: some View {
        Section("App") {
            LabeledContent {
                Button(app == nil ? "Choose…" : "Change…", action: chooseApp).glass()
            } label: {
                Text(app?.name ?? String(localized: "No app yet"))
                if let app { Text("Version \(app.version)") }
            }
            if let app {
                TextField("Volume", text: text(\.volumeName, app))
                volumeIconRow
                TextField("File", text: Binding {
                    Project.fill(project.outputName, name: app.name, version: app.version)
                } set: { name in
                    // "/" would be another folder.
                    project.outputName = Project.template(from: name.replacingOccurrences(of: "/", with: "-"), name: app.name, version: app.version)
                })
                LabeledContent("Save in") {
                    Button(action: chooseFolder) { Text(verbatim: outputFolder.lastPathComponent).lineLimit(1).truncationMode(.middle) }
                        .glass().help(outputFolder.path)
                }
            }
        }
    }

    private var volumeIconRow: some View {
        LabeledContent {
            Menu {
                Button("App Icon") { project.volumeIcon = nil }.disabled(project.volumeIcon == nil)
                Button("Choose…", action: chooseVolumeIcon)
            } label: {
                if let path = project.volumeIcon { Text(verbatim: (path as NSString).lastPathComponent) } else { Text("App Icon") }
            }
            .glass().fixedSize()
        } label: {
            HStack {
                if let volumeIcon { Image(nsImage: volumeIcon).resizable().scaledToFit().frame(width: 20, height: 20).accessibilityHidden(true) }
                Text("Volume icon")
            }
        }
        .help("Finder shows this icon in the sidebar and on the desktop while the image is open.")
    }

    private func chooseVolumeIcon() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .icns]
        if panel.runModal() == .OK, let url = panel.url { project.volumeIcon = Project.relative(url, to: base) }
    }

    /// Shows "Glider-1.2.dmg" and keeps "{name}-{version}.dmg", so the next version gets the right name by itself.
    private func text(_ field: WritableKeyPath<Project, String>, _ app: AppInfo) -> Binding<String> {
        Binding { Project.fill(project[keyPath: field], name: app.name, version: app.version) }
            set: { project[keyPath: field] = Project.template(from: $0, name: app.name, version: app.version) }
    }

    private var outputFolder: URL { Project.resolve(project.outputFolder.isEmpty ? "." : project.outputFolder, base: base) }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        (panel.canChooseDirectories, panel.canChooseFiles, panel.canCreateDirectories, panel.directoryURL) = (true, false, true, outputFolder)
        if panel.runModal() == .OK, let url = panel.url { project.outputFolder = Project.relative(url, to: base) }
    }

    // MARK: Window

    private var windowSection: some View {
        Section("Window") {
            LabeledContent("Size") {
                pair("Width", number(\.window.width) { project.resize(width: $0, height: project.window.height) },
                     "×", "Height", number(\.window.height) { project.resize(width: project.window.width, height: $0) })
            }
            slider("Icon size", \.iconSize, Project.iconSizes, step: 8)
            slider("Text size", \.textSize, Project.textSizes, step: 1)
            DisclosureGroup("Positions") {
                LabeledContent("App") { position(\.appPosition) }
                LabeledContent("Applications") { position(\.applicationsPosition) }
            }
        }
    }

    private func slider(_ title: LocalizedStringKey, _ field: WritableKeyPath<Project, Int>, _ range: ClosedRange<Int>, step: Double) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: Binding { Double(live[keyPath: field]) } set: {
                    // Arrow keys and VoiceOver do not start a drag.
                    if isSliding { live[keyPath: field] = Int($0) } else { project[keyPath: field] = Int($0) }
                },
                       in: Double(range.lowerBound)...Double(range.upperBound), step: step) { Text(title) } onEditingChanged: { isSliding = $0; if !$0 { commit() } }
                    .labelsHidden()
                Text(live[keyPath: field], format: .number).monospacedDigit().foregroundStyle(.secondary).frame(width: 28, alignment: .trailing)
            }
        }
    }

    private func number(_ field: KeyPath<Project, Int>, set: @escaping (Int) -> Void) -> Binding<Int> {
        Binding { live[keyPath: field] } set: { if $0 != project[keyPath: field] { set($0) } }
    }

    private func position(_ field: WritableKeyPath<Project, Project.Point>) -> some View {
        pair("From the left", number(field.appending(path: \.x)) { project[keyPath: field].x = min(max($0, 0), project.window.width) },
             "/", "From the top", number(field.appending(path: \.y)) { project[keyPath: field].y = min(max($0, 0), project.window.height) })
    }

    private func pair(_ first: LocalizedStringKey, _ a: Binding<Int>, _ sign: String, _ second: LocalizedStringKey, _ b: Binding<Int>) -> some View {
        HStack(spacing: 6) {
            TextField(first, value: a, format: .number.grouping(.never)).frame(width: 52)
            Text(verbatim: sign).foregroundStyle(.secondary).accessibilityHidden(true)
            TextField(second, value: b, format: .number.grouping(.never)).frame(width: 52)
        }
        .labelsHidden().textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).monospacedDigit()
    }

    // MARK: Background

    private enum Kind { case color, picture, automatic }
    private var kind: Kind {
        switch project.background { case .color: .color; case .picture: .picture; case .automatic: .automatic }
    }

    private var backgroundSection: some View {
        Section {
            Picker("Background", selection: Binding { kind } set: { choose($0) }) {
                Text("Color").tag(Kind.color)
                Text("Picture").tag(Kind.picture)
                Text("None").tag(Kind.automatic)
            }
            .pickerStyle(.segmented).labelsHidden()
            switch project.background {
            case .color(let hex):
                ColorPicker("Color", selection: Binding { Color(hex: hex) } set: { project.background = .color($0.hex) }, supportsOpacity: false)
            case .picture(let path):
                LabeledContent {
                    Button("Change…", action: choosePicture).glass()
                } label: {
                    Text(verbatim: (path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                }
            case .automatic: EmptyView()
            }
            if kind != .automatic {
                Toggle("Arrow", isOn: $project.arrow)
                Toggle(isOn: $project.namePlates) {
                    Text("Light plates behind names")
                    Text("Finder writes names in black on colors and pictures.")
                }
            }
        } header: {
            Text("Background")
        } footer: {
            if kind == .automatic { Text("Finder’s own background. It follows light and dark mode.").foregroundStyle(.secondary) }
        }
    }

    private func choose(_ kind: Kind) {
        switch kind {
        case self.kind: break
        case .color: project.background = Project().background
        case .picture: choosePicture()
        case .automatic: project.background = .automatic
        }
    }

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url { project.background = .picture(Project.relative(url, to: base)) }
    }

    // MARK: Signing

    private var signingSection: some View {
        Section("Signing") {
            Picker("Certificate", selection: Binding<Identity?> { identity } set: {
                identity = $0
                project.signingIdentity = $0?.name
                if $0?.isDeveloperID != true { project.notaryProfile = nil }
            }) {
                Text("None").tag(Identity?.none)
                if !identities.isEmpty { Divider() }
                ForEach(identities) { Text(verbatim: label($0)).tag(Identity?.some($0)) }
            }
            if let name = project.signingIdentity, identity == nil {
                Text("The project uses “\(name)”. Choose it again, because it is missing here or exists twice.").foregroundStyle(.secondary)
            }
            Toggle(isOn: Binding { project.notaryProfile != nil } set: { project.notaryProfile = $0 ? "" : nil }) {
                Text("Notarize")
                Text("Apple checks the image, so it opens without a warning. Needs a “Developer ID Application” certificate.")
            }
            .disabled(identity?.isDeveloperID != true && project.notaryProfile == nil)
            if let profile = project.notaryProfile {
                TextField(text: Binding { profile } set: { project.notaryProfile = $0 }, prompt: Text("Name")) {
                    Text("Profile")
                    Text("The name you saved with “notarytool store-credentials”. Your password stays in the keychain.")
                }
            }
        }
    }

    /// Two certificates can have the same name.
    private func label(_ identity: Identity) -> String {
        identities.count { $0.name == identity.name } > 1 ? "\(identity.name) (\(identity.id.prefix(6)))" : identity.name
    }
}

extension Color {
    var hex: String {
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .white
        func byte(_ value: CGFloat) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(color.redComponent), byte(color.greenComponent), byte(color.blueComponent))
    }
}
