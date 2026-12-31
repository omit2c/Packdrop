import SwiftUI

/// The Finder window as other people will see it. The app puts its handles on top, and `packdrop preview` saves it as a picture.
public struct WindowPreview<Guides: View>: View {
    private let project: Project
    private let content: WindowContent
    private let guides: Guides
    @Environment(\.colorScheme) private var scheme

    /// `guides` are drawn above the background and below the icons.
    public init(project: Project, content: WindowContent, @ViewBuilder guides: () -> Guides = { EmptyView() }) {
        self.project = project; self.content = content; self.guides = guides()
    }

    private var isDark: Bool { scheme == .dark }

    public var body: some View {
        VStack(spacing: 0) {
            titleBar
            ZStack(alignment: .topLeading) {
                background
                guides
                icon(appIcon, name: content.appName.map { Text(verbatim: $0) } ?? Text("Your App"), at: project.appPosition)
                icon(Image(nsImage: content.applicationsIcon).resizable(), name: Text(verbatim: "Applications"), at: project.applicationsPosition)
            }
            .frame(width: Double(project.window.width), height: Double(project.window.height), alignment: .topLeading)
            .clipped()
        }
        .frame(width: Double(project.window.width))
    }

    private var titleBar: some View {
        HStack(spacing: 9) {
            ForEach(WindowButton.all, id: \.top) { $0 }
            if let icon = content.volumeIcon {
                Image(nsImage: icon).resizable().scaledToFit().frame(width: 16, height: 16).padding(.leading, 4).padding(.trailing, -4)
            } else {
                Image(systemName: "externaldrive.fill").foregroundStyle(.secondary).padding(.leading, 7)
            }
            Text(verbatim: content.app.map { Project.fill(project.volumeName, name: $0.name, version: $0.version) } ?? "")
                .font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 9)
        .frame(height: WindowLayout.titleBar)
        .background(isDark ? Color(white: 0.118) : .white)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var background: some View {
        switch project.background {
        case .automatic: Rectangle().fill(isDark ? Color(white: 0.118) : .white)
        case .color(let hex): Rectangle().fill(Color(hex: hex)).overlay { picture }
        case .picture: Rectangle().fill(.white).overlay { picture }
        }
    }

    @ViewBuilder private var picture: some View {
        if let image = content.background { Image(decorative: image, scale: 2).resizable() }
    }

    private func icon(_ image: some View, name: Text, at place: Project.Point) -> some View {
        let size = Double(project.iconSize), text = project.textSize
        let width = WindowLayout.nameWidth(iconSize: project.iconSize, textSize: text)
        return ZStack(alignment: .topLeading) {
            image
                .frame(width: size, height: size)
                .offset(x: Double(place.x) - size / 2, y: Double(place.y) - size / 2)
            name
                .font(.system(size: Double(text)))
                .foregroundStyle(isDark && project.background == .automatic ? .white : .black.opacity(0.85))
                .multilineTextAlignment(.center).lineLimit(2).truncationMode(.middle)
                .frame(width: width)
                .offset(x: Double(place.x) - width / 2,
                        y: Double(place.y) + WindowLayout.baseline(iconSize: project.iconSize, textSize: text) - NSFont.systemFont(ofSize: Double(text)).ascender)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var appIcon: some View {
        if let image = content.icon {
            Image(nsImage: image).resizable()
        } else {
            RoundedRectangle(cornerRadius: Double(project.iconSize) * 0.2)
                .strokeBorder(.black.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [7, 6]))
                .overlay { Image(systemName: "plus").font(.system(size: Double(project.iconSize) * 0.25, weight: .light)).foregroundStyle(.black.opacity(0.45)) }
                .padding(Double(project.iconSize) * 0.09)
        }
    }
}

/// What the window shows from the disk.
@MainActor public struct WindowContent {
    public var app: AppInfo?
    public var icon: NSImage?
    /// The chosen one, or else the app's.
    public var volumeIcon: NSImage?
    public var applicationsIcon = Self.applicationsIcon
    /// From `BackgroundPicture`, if the project needs one.
    public var background: CGImage?

    public init() {}

    /// The name as this Mac's Finder shows it, with or without ".app".
    public var appName: String? { app.map { FileManager.default.displayName(atPath: $0.url.path) } }

    /// Finder shows links with a small arrow. NSWorkspace does too, if there is a link.
    public static let applicationsIcon: NSImage = {
        let link = FileManager.default.temporaryDirectory.appending(path: "Applications-\(UUID().uuidString)")
        try? FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "/Applications")
        defer { try? FileManager.default.removeItem(at: link) }
        return NSWorkspace.shared.icon(forFile: FileManager.default.fileExists(atPath: link.path) ? link.path : "/Applications")
    }()
}

extension Packer {
    /// The window as a PNG, two pixels per point. It starts at the top left of the title bar, without a shadow.
    @MainActor public func previewPicture(isDark: Bool) throws -> Data {
        let scale = 2
        try project.validate()
        let app = try appInfo(), picture = try BackgroundPicture(project: project, base: base, appFileName: app.fileName)
        var content = WindowContent()
        content.app = app
        content.icon = NSWorkspace.shared.icon(forFile: app.url.path)
        content.volumeIcon = content.icon
        if let path = project.volumeIcon {
            let file = Project.resolve(path, base: base)
            guard let icon = NSImage(contentsOf: file) else { throw PackError.iconUnreadable(file.lastPathComponent) }
            content.volumeIcon = icon
        }
        content.background = picture.isNeeded ? picture.draw(scale: scale) : nil
        // Otherwise SwiftUI takes the smallest version of an icon and enlarges it.
        func sharp(_ icon: NSImage, _ size: Int) -> NSImage {
            var pixels = CGRect(x: 0, y: 0, width: size * scale, height: size * scale)
            return icon.cgImage(forProposedRect: &pixels, context: nil, hints: nil).map { NSImage(cgImage: $0, size: icon.size) } ?? icon
        }
        content.icon = content.icon.map { sharp($0, project.iconSize) }
        content.volumeIcon = content.volumeIcon.map { sharp($0, 16) }
        content.applicationsIcon = sharp(content.applicationsIcon, project.iconSize)

        // Gray behind the round corners, because see-through ones look black in some viewers.
        let renderer = ImageRenderer(content: WindowPreview(project: project, content: content)
            .clipShape(.rect(cornerRadius: WindowLayout.cornerRadius))
            .background(Color(white: isDark ? 0.3 : 0.75))
            .environment(\.colorScheme, isDark ? .dark : .light))
        // Into a bitmap of our own, because `renderer.cgImage` is an HDR picture that many programs show too dark.
        var bitmap: CGContext?
        renderer.render(rasterizationScale: Double(scale)) { size, draw in
            bitmap = CGContext(data: nil, width: Int(size.width) * scale, height: Int(size.height) * scale, bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            bitmap?.interpolationQuality = .high
            bitmap?.scaleBy(x: Double(scale), y: Double(scale))
            if let bitmap { draw(bitmap) }
        }
        guard let image = bitmap?.makeImage(), let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw PackError.tool("Packdrop") }
        return png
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

extension Color {
    public init(hex: String) {
        let rgb = Project.rgb(hex) ?? (1, 1, 1)
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
