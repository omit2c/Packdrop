import PackdropKit
import Sparkle
import SwiftUI

enum SettingsPage: Hashable { case general, agents, about }

/// The pages that somebody has visited, for the back and forward buttons.
struct PageHistory<Page: Hashable> {
    private(set) var page: Page
    private var earlier: [Page] = [], later: [Page] = []

    init(_ page: Page) { self.page = page }

    var canGoBack: Bool { !earlier.isEmpty }
    var canGoForward: Bool { !later.isEmpty }

    mutating func show(_ new: Page) {
        guard new != page else { return }
        earlier.append(page); later = []; page = new
    }
    mutating func goBack() {
        guard let new = earlier.popLast() else { return }
        later.append(page); page = new
    }
    mutating func goForward() {
        guard let new = later.popLast() else { return }
        earlier.append(page); page = new
    }
}

/// Looks like System Settings, and like Glider's: pages on the left, their settings on the right.
struct SettingsView: View {
    static let window = "settings"
    @Bindable var delegate: AppDelegate
    let updater: SPUUpdater?
    @State private var search = ""
    @FocusState private var isListFocused: Bool

    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 190, ideal: 215, max: 280).toolbar(removing: .sidebarToggle)
        } detail: {
            detail.toolbar {
                ToolbarItemGroup(placement: .navigation) {
                    Button("Back", systemImage: "chevron.left") { delegate.settings.goBack() }
                        .keyboardShortcut("[").disabled(!delegate.settings.canGoBack)
                    Button("Forward", systemImage: "chevron.right") { delegate.settings.goForward() }
                        .keyboardShortcut("]").disabled(!delegate.settings.canGoForward)
                }
            }
        }
        .frame(minWidth: 700, minHeight: 440)
    }

    private var sidebar: some View {
        let hasGeneral = matches(GeneralPage.names), hasAgents = matches(AgentsPage.names), hasAbout = matches(AboutPage.names)
        return List(selection: Binding<SettingsPage?> { delegate.settings.page } set: { if let new = $0 { delegate.settings.show(new) } }) {
            if hasGeneral { PageLabel(name: "General", symbol: "gearshape.fill", color: .gray).tag(SettingsPage.general) }
            if hasAgents { PageLabel(name: "AI Agents", symbol: "puzzlepiece.extension.fill", color: .indigo).tag(SettingsPage.agents) }
            if hasAbout { PageLabel(name: "About", symbol: "info", color: .blue).tag(SettingsPage.about) }
        }
        .focused($isListFocused)
        .defaultFocus($isListFocused, true)
        .onAppear { isListFocused = true }
        .searchable(text: $search, placement: .sidebar, prompt: "Search")
        .overlay { if !hasGeneral, !hasAgents, !hasAbout { ContentUnavailableView.search(text: search) } }
    }

    @ViewBuilder private var detail: some View {
        switch delegate.settings.page {
        case .general: GeneralPage(updater: updater).navigationTitle("General")
        case .agents: AgentsPage().navigationTitle("AI Agents")
        case .about: AboutPage().navigationTitle("About")
        }
    }

    private func matches(_ names: [String]) -> Bool {
        let text = search.trimmingCharacters(in: .whitespaces)
        return text.isEmpty || names.contains { $0.localizedStandardContains(text) }
    }
}

private struct PageLabel: View {
    let name: LocalizedStringKey, symbol: String, color: Color

    var body: some View {
        Label { Text(name).lineLimit(1) } icon: {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 20, height: 20).background(color.gradient, in: .rect(cornerRadius: 5, style: .continuous))
        }
    }
}

// MARK: General

private struct GeneralPage: View {
    /// What the search finds on this page.
    static var names: [String] {
        [String(localized: "General"), String(localized: "Updates"), String(localized: "Check for updates automatically"),
         String(localized: "Command Line Tool"), String(localized: "Terminal"), "packdrop"]
    }

    private static let pathLine = #"export PATH="$HOME/.local/bin:$PATH""#

    let updater: SPUUpdater?
    /// Sparkle's own setting. It is changed through Sparkle, which then also cancels a check that is already planned.
    @AppStorage("SUEnableAutomaticChecks") private var checksForUpdates = false
    @State private var linkState = IntegrationState.missing

    var body: some View {
        Form {
            Section("Updates") {
                if let updater {
                    Toggle(isOn: Binding { checksForUpdates } set: { updater.automaticallyChecksForUpdates = $0 }) {
                        Text("Check for updates automatically")
                        Text("Once a day. Packdrop sends nothing about your Mac or your apps, and asks before it installs anything.")
                    }
                    LabeledContent("Check for updates now") { Button("Check Now") { updater.checkForUpdates() }.glass() }
                } else {
                    Text("This copy was built from source, so it does not update itself.").foregroundStyle(.secondary)
                }
            }
            Section("Command Line Tool") {
                IntegrationRow(CommandLink(tool: Bundle.main.commandLineTool), state: $linkState) {
                    Text("“packdrop” in Terminal")
                    Text("For scripts and automated builds. Adds a link in ~/.local/bin that always leads to this version of Packdrop.")
                }
                if linkState == .current {
                    LabeledContent {
                        Button("Copy") {
                            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Self.pathLine, forType: .string)
                        }.glass()
                    } label: {
                        Text("If Terminal doesn’t find it")
                        Text("Add this line to the file ~/.zprofile and open a new window:")
                        Text(verbatim: Self.pathLine).font(.callout.monospaced()).textSelection(.enabled)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: AI agents

private struct AgentsPage: View {
    /// What the search finds on this page.
    static var names: [String] { [String(localized: "AI Agents"), String(localized: "Skills")] + AgentSkill.Agent.allCases.map(\.name) }

    var body: some View {
        Form {
            Section {
                ForEach(AgentSkill.Agent.allCases, id: \.self) { SkillRow(agent: $0) }
            } header: {
                Text("Skills")
            } footer: {
                Text("With the skill, an agent knows how to pack, sign and check your app with Packdrop. Then just ask, for example: “Make a disk image of my app.”")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
    }
}

private struct SkillRow: View {
    private static let template = Bundle.main.url(forResource: "SKILL", withExtension: "md").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    let agent: AgentSkill.Agent
    @State private var state = IntegrationState.missing

    var body: some View {
        IntegrationRow(AgentSkill(agent: agent, template: Self.template, tool: Bundle.main.commandLineTool), state: $state) {
            Text(verbatim: agent.name)
            switch state {
            case .missing: Text("Adds the skill to ~/\(agent.folder).")
            case .current: Text("The skill is in ~/\(agent.folder). New sessions can use it.")
            case .outdated: Text("The skill in ~/\(agent.folder) is not from this version of Packdrop. Updating moves it to the Trash and adds the new one.")
            }
        }
    }
}

// MARK: Installing

/// Something that can be installed, updated and removed, with its state on the right.
private struct IntegrationRow<Name: View>: View {
    private let integration: any Integration
    @Binding private var state: IntegrationState
    private let name: Name
    @State private var failure: String?

    init(_ integration: any Integration, state: Binding<IntegrationState>, @ViewBuilder name: () -> Name) {
        self.integration = integration; _state = state; self.name = name()
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) {
                switch state {
                case .missing: Button("Install") { install() }
                case .outdated:
                    Button("Update") { install() }
                    Button("Remove") { change(integration.remove) }
                case .current:
                    Label { Text("Installed") } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    Button("Remove") { change(integration.remove) }
                }
            }
            .fixedSize().glass()
        } label: { name }
        .onAppear { state = integration.state }
        // The files can change in Finder or Terminal.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in state = integration.state }
        if let failure {
            Label { Text(verbatim: failure) } icon: { Image(systemName: "xmark.octagon.fill").foregroundStyle(.red) }
        }
    }

    private func install() {
        // From a disk image or the Downloads folder, macOS runs a copy whose path is gone after the next start.
        guard !Bundle.main.runsFromReadOnlyDisk else {
            failure = String(localized: "Move Packdrop to the Applications folder first, and open it from there.")
            return
        }
        change(integration.install)
    }

    private func change(_ action: () throws -> Void) {
        failure = nil
        do { try action() } catch { failure = error.localizedDescription }
        state = integration.state
    }
}

extension Bundle {
    var commandLineTool: URL { bundleURL.appending(path: "Contents/Helpers/packdrop") }
    var runsFromReadOnlyDisk: Bool { (try? bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true }
}
