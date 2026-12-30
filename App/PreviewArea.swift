import PackdropKit
import SwiftUI

/// The Finder window as other people will see it, in the middle of ours.
struct PreviewArea: View {
    @Binding var project: Project
    let scene: PreviewScene
    let isDark: Bool, isTargeted: Bool
    let commit: () -> Void, chooseApp: () -> Void

    /// How it was when a drag of the corner started. The scale stays put meanwhile, or the corner would run away.
    @State private var frozen: Project?

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { area in
                let size = (frozen ?? project).window, margin = 36.0
                let scale = max(0.1, min(1, (area.size.width - 2 * margin) / Double(size.width), (area.size.height - 2 * margin) / (Double(size.height) + WindowLayout.titleBar)))
                FinderWindow(project: $project, scene: scene, isDark: isDark, scale: scale, frozen: $frozen, commit: commit, chooseApp: chooseApp)
                    .frame(width: Double(project.window.width), height: Double(project.window.height) + WindowLayout.titleBar)
                    .scaleEffect(scale)
                    .frame(width: area.size.width, height: area.size.height)
            }
            footer.padding(.horizontal, 24).padding(.bottom, 24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: 12).strokeBorder(.tint, lineWidth: 3).padding(6).allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder private var footer: some View {
        if let problem = scene.problem {
            HStack {
                Label { Text(problem) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow) }
                if scene.app == nil { Button("Choose App…", action: chooseApp).glass() }
            }
        } else if scene.app == nil {
            VStack(spacing: 12) {
                Text("Drop a finished app here").font(.title3.weight(.semibold))
                Button("Choose App…", action: chooseApp).glass().controlSize(.large)
            }
        } else if !scene.namesAreReadable {
            HStack {
                Label { Text("The names are hard to read. Finder writes them in black, also in dark mode.") } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                }
                if !project.namePlates { Button("Add Light Plates") { project.namePlates = true; commit() }.glass() }
            }
        } else {
            Text("Drag the icons or the corner of the window. Drop a picture to use it as the background.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }
}

private struct FinderWindow: View {
    @Binding var project: Project
    let scene: PreviewScene
    let isDark: Bool
    let scale: Double
    @Binding var frozen: Project?
    let commit: () -> Void, chooseApp: () -> Void

    enum Icon: Hashable { case app, applications }
    @FocusState private var focus: Icon?
    @State private var isSettled = false
    @State private var start: Project.Point?
    @State private var guides: (x: Bool, y: Bool) = (false, false)

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            ZStack(alignment: .topLeading) {
                background
                if guides.x { Rectangle().fill(.tint).frame(width: 1).frame(maxWidth: .infinity) }
                if guides.y { Rectangle().fill(.tint).frame(height: 1).offset(y: Double(project.appPosition.y)) }
                icon(.app)
                icon(.applications)
            }
            .frame(width: Double(project.window.width), height: Double(project.window.height), alignment: .topLeading)
            .clipped()
        }
        .clipShape(.rect(cornerRadius: 14))
        .background { RoundedRectangle(cornerRadius: 14).fill(.background).shadow(color: .black.opacity(0.28), radius: 22, y: 12) }
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(isDark ? .white.opacity(0.16) : .black.opacity(0.12), lineWidth: 0.5).allowsHitTesting(false) }
        .overlay(alignment: .bottomTrailing) { corner }
        .environment(\.colorScheme, isDark ? .dark : .light)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Preview of the Finder window")
        .onChange(of: focus) {                              // a new window selects its first control, but nobody chose it
            if !isSettled { focus = nil }
            isSettled = true
        }
    }

    // MARK: Window

    private var titleBar: some View {
        HStack(spacing: 9) {
            ForEach(WindowButton.all, id: \.top) { $0 }
            if let icon = scene.volumeIcon {
                Image(nsImage: icon).resizable().scaledToFit().frame(width: 16, height: 16).padding(.leading, 4).padding(.trailing, -4)
            } else {
                Image(systemName: "externaldrive.fill").foregroundStyle(.secondary).padding(.leading, 7)
            }
            Text(volumeName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 9)
        .frame(height: WindowLayout.titleBar)
        .background(isDark ? Color(white: 0.118) : .white)
        .accessibilityHidden(true)
    }

    private var volumeName: String { scene.app.map { Project.fill(project.volumeName, name: $0.name, version: $0.version) } ?? "" }

    @ViewBuilder private var background: some View {
        switch project.background {
        case .automatic: Rectangle().fill(isDark ? Color(white: 0.118) : .white)
        case .color(let hex): Rectangle().fill(Color(hex: hex)).overlay { picture }
        case .picture: Rectangle().fill(.white).overlay { picture }
        }
    }

    @ViewBuilder private var picture: some View {
        if let image = scene.background { Image(decorative: image, scale: 2).resizable() }
    }

    private var corner: some View {
        Image(systemName: "arrow.down.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
            .frame(width: 20, height: 20).background(.tint, in: .circle).offset(x: 6, y: 6)
            .contentShape(.circle.inset(by: -6))
            .pointerStyle(.frameResize(position: .bottomTrailing))
            .gesture(DragGesture(coordinateSpace: .global).onChanged { drag in
                if frozen == nil { frozen = project }
                guard var new = frozen else { return }
                // Twice, because the window stays centered and grows on both sides.
                new.resize(width: new.window.width + Int(drag.translation.width * 2 / scale), height: new.window.height + Int(drag.translation.height * 2 / scale))
                project = new
            }.onEnded { _ in frozen = nil; commit() })
            .accessibilityHidden(true)                      // the inspector has fields for the size
    }

    // MARK: Icons

    private func icon(_ icon: Icon) -> some View {
        let size = Double(project.iconSize), text = project.textSize, place = project[icon]
        let width = WindowLayout.nameWidth(iconSize: project.iconSize, textSize: text)
        let isWhite = isDark && project.background == .automatic
        return ZStack(alignment: .topLeading) {
            image(icon)
                .frame(width: size, height: size)
                .contentShape(.rect)
                .overlay { if focus == icon { RoundedRectangle(cornerRadius: 10).strokeBorder(.tint, lineWidth: 2).padding(-6) } }
                .offset(x: Double(place.x) - size / 2, y: Double(place.y) - size / 2)
                .pointerStyle(start == nil ? .grabIdle : .grabActive)
                .gesture(drag(icon))
                .simultaneousGesture(TapGesture().onEnded { isSettled = true; focus = icon; if icon == .app, scene.app == nil { chooseApp() } })
                .focusable(interactions: .edit).focused($focus, equals: icon).focusEffectDisabled()
                .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow], phases: [.down, .repeat]) { press in
                    let step = press.modifiers.contains(.shift) ? 10 : 1
                    switch press.key {
                    case .leftArrow: move(icon, -step, 0)
                    case .rightArrow: move(icon, step, 0)
                    case .upArrow: move(icon, 0, -step)
                    default: move(icon, 0, step)
                    }
                    return .handled
                }
                .accessibilityElement()
                .accessibilityLabel(icon == .app ? Text("App icon") : Text("Applications folder"))
                .accessibilityValue("\(place.x) from the left, \(place.y) from the top")
                .accessibilityAction(named: "Move Left") { move(icon, -10, 0) }
                .accessibilityAction(named: "Move Right") { move(icon, 10, 0) }
                .accessibilityAction(named: "Move Up") { move(icon, 0, -10) }
                .accessibilityAction(named: "Move Down") { move(icon, 0, 10) }
            name(icon)
                .font(.system(size: Double(text)))
                .foregroundStyle(isWhite ? .white : .black.opacity(0.85))
                .multilineTextAlignment(.center).lineLimit(2).truncationMode(.middle)
                .frame(width: width)
                .offset(x: Double(place.x) - width / 2,
                        y: Double(place.y) + WindowLayout.baseline(iconSize: project.iconSize, textSize: text) - NSFont.systemFont(ofSize: Double(text)).ascender)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func image(_ icon: Icon) -> some View {
        if icon == .applications {
            Image(nsImage: PreviewScene.applicationsIcon).resizable()
        } else if let image = scene.icon {
            Image(nsImage: image).resizable()
        } else {
            RoundedRectangle(cornerRadius: Double(project.iconSize) * 0.2)
                .strokeBorder(.black.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [7, 6]))
                .overlay { Image(systemName: "plus").font(.system(size: Double(project.iconSize) * 0.25, weight: .light)).foregroundStyle(.black.opacity(0.45)) }
                .padding(Double(project.iconSize) * 0.09)
        }
    }

    private func name(_ icon: Icon) -> Text {
        icon == .applications ? Text(verbatim: "Applications") : scene.appName.map { Text(verbatim: $0) } ?? Text("Your App")
    }

    private func drag(_ icon: Icon) -> some Gesture {
        DragGesture(minimumDistance: 2).onChanged { drag in
            let from = start ?? project[icon]
            start = from; isSettled = true; focus = icon
            let other = project[icon == .app ? .applications : .app], mirrored = project.window.width - other.x
            var place = Project.Point(x: from.x + Int(drag.translation.width), y: from.y + Int(drag.translation.height))
            // Side by side, and with the same distance to both edges, looks best. ⌘ switches this off.
            let snaps = !NSEvent.modifierFlags.contains(.command)
            guides = (snaps && abs(place.x - mirrored) <= 5, snaps && abs(place.y - other.y) <= 5)
            if guides.x { place.x = mirrored }
            if guides.y { place.y = other.y }
            project[icon] = place
        }.onEnded { _ in start = nil; guides = (false, false); commit() }
    }

    private func move(_ icon: Icon, _ x: Int, _ y: Int) {
        let old = project[icon]
        project[icon] = .init(x: old.x + x, y: old.y + y)
        commit()
    }
}

/// Close, minimize or zoom, drawn like the glass buttons of macOS 27. The real ones would turn gray whenever our window is inactive.
private struct WindowButton: View {
    /// Light windows: a gradient with a dark rim at the sides. Dark windows: one color with a glow below the middle and a bright rim at top and bottom.
    let top, bottom, side: String
    let base, glow, edge: String
    @Environment(\.colorScheme) private var scheme

    static let all = [
        WindowButton(top: "#FF6C62", bottom: "#F88C84", side: "#CC0000", base: "#F85044", glow: "#EE695F", edge: "#FFAAA5"),
        WindowButton(top: "#FFB828", bottom: "#FFD24B", side: "#A51400", base: "#FFB900", glow: "#FFCD32", edge: "#FFF05A"),
        WindowButton(top: "#5CCD28", bottom: "#9BDE7D", side: "#005A00", base: "#00BE00", glow: "#50C341", edge: "#82F578"),
    ]

    var body: some View {
        if scheme == .dark {
            Circle().fill(RadialGradient(colors: [Color(hex: glow), Color(hex: base)], center: UnitPoint(x: 0.5, y: 0.76), startRadius: 1.5, endRadius: 5))
                .overlay { rim([Color(hex: edge), Color(hex: edge).opacity(0.1), Color(hex: edge)]) }
                .frame(width: 14, height: 14)
        } else {
            Circle().fill(LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .top, endPoint: .bottom))
                .overlay { rim([Color(hex: side).opacity(0.15), Color(hex: side), Color(hex: side).opacity(0.15)]) }
                .frame(width: 14, height: 14)
                .shadow(color: Color(hex: top).opacity(0.25), radius: 1.5, y: 1.5)
        }
    }

    private func rim(_ colors: [Color]) -> some View {
        Circle().strokeBorder(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
    }
}

private extension Project {
    subscript(icon: FinderWindow.Icon) -> Point {
        get { icon == .app ? appPosition : applicationsPosition }
        set {
            let inside = Point(x: min(max(newValue.x, 0), window.width), y: min(max(newValue.y, 0), window.height))
            if icon == .app { appPosition = inside } else { applicationsPosition = inside }
        }
    }
}

extension Project {
    /// The icons keep their place in proportion, so the arrangement survives.
    mutating func resize(width: Int, height: Int) {
        let new = Size(width: min(max(width, Project.windowWidths.lowerBound), Project.windowWidths.upperBound),
                       height: min(max(height, Project.windowHeights.lowerBound), Project.windowHeights.upperBound))
        func scale(_ point: Point) -> Point { Point(x: point.x * new.width / window.width, y: point.y * new.height / window.height) }
        (appPosition, applicationsPosition, window) = (scale(appPosition), scale(applicationsPosition), new)
    }
}

extension Color {
    init(hex: String) {
        let rgb = Project.rgb(hex) ?? (1, 1, 1)
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
