import PackdropKit
import SwiftUI
import UniformTypeIdentifiers

enum OnboardingInk {
    static let accent = Color(red: 44 / 255, green: 196 / 255, blue: 198 / 255)
    static let mint = Color(red: 201 / 255, green: 242 / 255, blue: 236 / 255)
    static let secondary = Color(red: 163 / 255, green: 196 / 255, blue: 196 / 255)
    static let surface = Color(red: 15 / 255, green: 42 / 255, blue: 45 / 255)
}

struct OnboardingWindow: View {
    static let id = "welcome"
    static let width: CGFloat = 1000
    // SwiftUI measures content below the title bar, even when the title is hidden.
    static let titleBarHeight = NSWindow.frameRect(forContentRect: .zero, styleMask: [.titled, .closable]).height
    static let contentHeight = 620 - titleBarHeight

    let delegate: AppDelegate

    var body: some View {
        Onboarding(delegate: delegate)
            .id(delegate.welcomeSession)
            .windowMinimizeBehavior(.disabled)
            .windowFullScreenBehavior(.disabled)
    }
}

private struct Onboarding: View {
    private enum Page: Int, CaseIterable {
        case welcome, features, firstApp
    }

    let delegate: AppDelegate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.newDocument) private var newDocument
    @Environment(\.openDocument) private var openDocument
    @AppStorage("WelcomeFinished") private var welcomeFinished = false
    @State private var page = Page.welcome
    @State private var direction: CGFloat = 1
    @State private var hasLanded = false
    @State private var isSkipped = false
    @State private var isTargeted = false
    @State private var finished = false
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                content.id(page).transition(pageTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if hasLanded {
                bottomBar.transition(reveal)
            }
        }
        .frame(width: OnboardingWindow.width, height: OnboardingWindow.contentHeight)
        .foregroundStyle(.white)
        .background {
            ZStack {
                NightSky(showsHorizon: page != .welcome)
                if page == .welcome {
                    WelcomeSky(isSkipped: isSkipped) {
                        guard !hasLanded else { return }
                        withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.45)) { hasLanded = true }
                        InstallerQuestion.askOnFirstLaunch()        // not during the animation
                    }
                    .transition(.opacity)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .overlay {
            if !hasLanded {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { isSkipped = true }
                    .accessibilityHidden(true)
                    .ignoresSafeArea()
            }
        }
        .background { OnboardingWindowEvents(skip: skip, closed: closed) }
        .alert(Text(verbatim: problem ?? ""), isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {}
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .welcome:
            GeometryReader { geometry in
                if hasLanded {
                    introduction(
                        "From app to disk image.",
                        "Packdrop turns a finished Mac app into a disk image that looks good in Finder.",
                        alignment: .center
                    )
                    .frame(maxWidth: 580)
                    .position(x: geometry.size.width / 2, y: 409 - OnboardingWindow.titleBarHeight)
                    .transition(reveal)
                }
            }
        case .features:
            split(
                "The preview shows what Finder will show",
                "Packdrop writes the window layout itself. It works on a copy, and never changes your app."
            ) { OnboardingTiles() }
        case .firstApp:
            split(
                "Which app do you want to pack?",
                "Packdrop fills in the name and the version. Nothing is written until you click Create."
            ) { firstApp }
        }
    }

    private func introduction(
        _ title: LocalizedStringKey, _ detail: LocalizedStringKey, alignment: HorizontalAlignment = .leading
    ) -> some View {
        VStack(alignment: alignment, spacing: 15) {
            Text(title)
                .font(.system(size: 34, weight: .semibold))
                .tracking(-0.65)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.system(size: 16))
                .lineSpacing(4)
                .foregroundStyle(OnboardingInk.secondary)
        }
        .multilineTextAlignment(alignment == .center ? .center : .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func split(
        _ title: LocalizedStringKey, _ detail: LocalizedStringKey, @ViewBuilder right: () -> some View
    ) -> some View {
        HStack(spacing: 54) {
            introduction(title, detail)
                .frame(width: 320, alignment: .leading)
            right().frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 53)
    }

    private var bottomBar: some View {
        HStack(spacing: 14) {
            if page != .welcome {
                Button(action: { move(by: -1) }) {
                    Image(systemName: "chevron.left")
                }
                .glass(shape: .circle)
                .accessibilityLabel("Back")
                .keyboardShortcut("[", modifiers: .command)
                .help("Back")
            }
            HStack(spacing: 5) {
                ForEach(Page.allCases, id: \.rawValue) { step in
                    Capsule()
                        .fill(step == page ? OnboardingInk.accent : OnboardingInk.mint.opacity(step.rawValue < page.rawValue ? 0.46 : 0.20))
                        .frame(width: step == page ? 32 : 12, height: 3)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Step \(page.rawValue + 1) of \(Page.allCases.count)"))

            Spacer()

            if page == .firstApp {
                Button("Start Empty") { dismissWindow(id: OnboardingWindow.id) }.glass()
            } else {
                Button { move(by: 1) } label: {
                    nextLabel(page == .welcome ? "Get Started" : "Continue")
                }
                .prominent()
                .keyboardShortcut(.defaultAction)
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .controlSize(.large)
        .padding(.horizontal, 27)
        .frame(height: 68)
    }

    private func nextLabel(_ title: LocalizedStringKey) -> some View {
        HStack(spacing: 9) {
            Text(title)
            Image(systemName: "return")
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 20, height: 19)
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.primary.opacity(0.25)) }
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 4)
    }

    private var firstApp: some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        return VStack(spacing: 14) {
            VStack(spacing: 16) {
                Group {
                    if let image = DitheredSky.tray {
                        StillDots(image: image, cell: 1)
                            .opacity(isTargeted ? 1 : 0.66)
                    }
                }
                .frame(height: 130)
                .accessibilityHidden(true)

                Text("Drop an app here").font(.headline)
                Button("Choose App…", action: chooseApp)
                    .prominent()
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
            .background(OnboardingInk.surface.opacity(isTargeted ? 1 : 0.65), in: shape)
            .overlay {
                shape.strokeBorder(OnboardingInk.accent.opacity(isTargeted ? 0.9 : 0.24), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                return takeApp(url)
            } isTargeted: { isTargeted = $0 }

            Button("Open a Project…", action: chooseProject).glass()
        }
    }

    private var reveal: AnyTransition {
        reduceMotion ? .opacity : .offset(y: 9).combined(with: .opacity)
    }

    private var pageTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .offset(x: 22 * direction).combined(with: .opacity),
            removal: .offset(x: -22 * direction).combined(with: .opacity)
        )
    }

    private func skip() -> Bool {
        guard !hasLanded else { return false }
        isSkipped = true
        return true
    }

    private func move(by offset: Int) {
        guard let next = Page(rawValue: page.rawValue + offset) else { return }
        isSkipped = true
        withAnimation(.easeOut(duration: 0.28)) {
            direction = CGFloat(offset)
            page = next
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        if panel.runModal() == .OK, let url = panel.url { _ = takeApp(url) }
    }

    private func takeApp(_ url: URL) -> Bool {
        var project = Project()
        do {
            try project.takeApp(at: url, base: URL(filePath: "/"))
        } catch {
            show(error)
            return false
        }
        let document = ProjectDocument(project: project)
        finish()
        newDocument(document)
        return true
    }

    private func chooseProject() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ProjectDocument.readableContentTypes
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openProject(at: url)
    }

    private func openProject(at url: URL) {
        Task {
            do {
                try await openDocument(at: url)
                finish()
            } catch {
                show(error)
            }
        }
    }

    private func show(_ error: Error) {
        problem = (error as? PackError).map { String(localized: $0.message) } ?? error.localizedDescription
    }

    private func finish() {
        finished = true
        welcomeFinished = true
        dismissWindow(id: OnboardingWindow.id)
    }

    private func closed() {
        guard !finished, !delegate.isTerminating else { return }
        welcomeFinished = true
        // Let AppKit finish closing the welcome window before opening a document.
        Task {
            if NSDocumentController.shared.documents.isEmpty { newDocument(ProjectDocument()) }
        }
    }
}

/// Observes the native close button and catches the intro keys before they reach a button.
private struct OnboardingWindowEvents: NSViewRepresentable {
    let skip: () -> Bool
    let closed: () -> Void

    func makeNSView(context: Context) -> Observer { Observer() }

    func updateNSView(_ view: Observer, context: Context) {
        view.skip = skip
        view.closed = closed
    }

    final class Observer: NSView {
        var skip: (() -> Bool)?
        var closed: (() -> Void)?
        private var monitor: Any?
        private var skippedKey: UInt16?

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            NotificationCenter.default.removeObserver(self)
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard let newWindow else { return }
            NotificationCenter.default.addObserver(self, selector: #selector(windowClosed), name: NSWindow.willCloseNotification, object: newWindow)
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
                guard let self, event.window === window else { return event }
                return handle(event)
            }
        }

        @objc private func windowClosed(_ notification: Notification) { closed?() }

        private func handle(_ event: NSEvent) -> NSEvent? {
            if skippedKey == event.keyCode {
                if event.type == .keyUp {
                    skippedKey = nil
                    return nil
                }
                if event.isARepeat { return nil }
                skippedKey = nil
            }
            guard event.type == .keyDown,
                  event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
                  let characters = event.charactersIgnoringModifiers,
                  ["\r", "\u{3}", " ", "\u{1b}"].contains(characters),
                  skip?() == true else { return event }
            skippedKey = event.keyCode
            return nil
        }
    }
}
