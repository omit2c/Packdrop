import AppKit
import ImageIO

/// Draws the background. The preview shows the same picture that goes into the image.
public struct BackgroundPicture: Sendable {
    private let project: Project
    private let picture: CGImage?
    private let appFileName: String
    /// Which file `picture` came from, and in which state.
    private let source: Source?
    private struct Source: Equatable { let file: URL, date: Date? }

    /// Whether the image needs a picture. A plain color or no background is a setting of the window instead.
    public var isNeeded: Bool {
        switch project.background {
        case .automatic: false
        case .color: project.arrow || project.namePlates
        case .picture: true
        }
    }

    /// `reusing`: does not read the picture again if it is still the same.
    public init(project: Project, base: URL, appFileName: String, reusing old: BackgroundPicture? = nil) throws {
        self.project = project
        self.appFileName = appFileName
        if case .picture(let path) = project.background {
            let file = Project.resolve(path, base: base)
            source = Source(file: file, date: (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date)
            if let old, old.source == source { picture = old.picture; return }
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,          // turned the way the camera noted
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceThumbnailMaxPixelSize: 6400,
                  ] as CFDictionary)
            else { throw PackError.pictureUnreadable(file.lastPathComponent) }
            picture = image
        } else {
            picture = nil; source = nil
        }
    }

    /// The visible part has the size of the window. Below it, the picture's last row or the color goes on.
    public func draw(scale: Int, bleed: Bool = false) -> CGImage? {
        let width = project.window.width, height = project.window.height, total = height + (bleed ? WindowLayout.bleed : 0)
        guard let context = CGContext(data: nil, width: width * scale, height: total * scale, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        // Points from the top left, as Finder counts.
        context.scaleBy(x: Double(scale), y: Double(scale))
        context.translateBy(x: 0, y: Double(total)); context.scaleBy(x: 1, y: -1)
        let window = CGRect(x: 0, y: 0, width: width, height: height), canvas = CGRect(x: 0, y: 0, width: width, height: total)

        if case .color(let hex) = project.background, let rgb = Project.rgb(hex) {
            context.setFillColor(CGColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)); context.fill(canvas)
        }
        if let picture {
            context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)); context.fill(canvas)   // see-through pictures
            let size = CGSize(width: picture.width, height: picture.height)
            let fill = max(window.width / size.width, window.height / size.height)
            let drawn = CGSize(width: size.width * fill, height: size.height * fill)
            func paint(_ target: CGRect) {
                context.saveGState()
                context.translateBy(x: 0, y: target.minY + target.maxY); context.scaleBy(x: 1, y: -1)
                context.draw(picture, in: target)
                context.restoreGState()
            }
            let target = CGRect(x: (window.width - drawn.width) / 2, y: (window.height - drawn.height) / 2, width: drawn.width, height: drawn.height)
            if bleed {                                                             // mirrored, so no edge shows
                context.saveGState()
                context.clip(to: CGRect(x: 0, y: window.maxY, width: window.width, height: canvas.height - window.height))
                context.translateBy(x: 0, y: 2 * window.maxY); context.scaleBy(x: 1, y: -1)
                paint(target)
                context.restoreGState()
            }
            context.saveGState(); context.clip(to: window); paint(target); context.restoreGState()
        }
        if project.namePlates {
            context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.82))
            for frame in nameFrames {
                let plate = frame.insetBy(dx: -8, dy: -3)
                context.addPath(CGPath(roundedRect: plate, cornerWidth: min(9, plate.height / 2), cornerHeight: min(9, plate.height / 2), transform: nil))
            }
            context.fillPath()
        }
        if project.arrow, project.background != .automatic { drawArrow(in: context) }
        return context.makeImage()
    }

    /// With ".app", because that is the widest name anybody sees.
    private var nameFrames: [CGRect] {
        [(appFileName, project.appPosition), ("Applications", project.applicationsPosition)].map {
            WindowLayout.nameFrame($0, below: $1, iconSize: project.iconSize, textSize: project.textSize)
        }
    }

    private func drawArrow(in context: CGContext) {
        let from = CGPoint(x: project.appPosition.x, y: project.appPosition.y), to = CGPoint(x: project.applicationsPosition.x, y: project.applicationsPosition.y)
        let distance = hypot(to.x - from.x, to.y - from.y), gap = Double(project.iconSize) * 0.5 + 24
        let room = distance - 2 * gap
        guard room > 24 else { return }                                            // the icons are too close
        let length = min(room, 96), head = min(length * 0.36, 22), middle = CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2)
        let dark = isDark(around: middle)
        context.saveGState()
        context.translateBy(x: middle.x, y: middle.y); context.rotate(by: atan2(to.y - from.y, to.x - from.x))
        context.setStrokeColor(dark ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.7) : CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.32))
        context.setLineWidth(5); context.setLineCap(.round); context.setLineJoin(.round)
        context.move(to: CGPoint(x: -length / 2, y: 0)); context.addLine(to: CGPoint(x: length / 2, y: 0))
        context.move(to: CGPoint(x: length / 2 - head, y: -head)); context.addLine(to: CGPoint(x: length / 2, y: 0)); context.addLine(to: CGPoint(x: length / 2 - head, y: head))
        context.strokePath()
        context.restoreGState()
    }

    private func isDark(around point: CGPoint) -> Bool {
        var plain = self.project; plain.arrow = false
        guard let image = BackgroundPicture(plain, like: self).draw(scale: 1) else { return false }
        let levels = luminance(of: image, in: CGRect(x: point.x - 48, y: point.y - 20, width: 96, height: 40))
        return levels.isEmpty ? false : levels.reduce(0, +) / Double(levels.count) < 0.18
    }

    private init(_ project: Project, like other: BackgroundPicture) {
        self.project = project; picture = other.picture; appFileName = other.appFileName; source = other.source
    }

    // MARK: Readable names

    /// Finder draws names in black on every color and picture, also in dark mode. Only on its own background
    /// does it switch to white. So a name is hard to read when much of what lies behind it is dark.
    public func namesAreReadable() -> Bool {
        guard project.background != .automatic, let image = draw(scale: 1) else { return true }
        return nameFrames.allSatisfy { frame in
            let levels = luminance(of: image, in: frame)
            // Contrast to black is (L + 0.05) / 0.05, and 4.5 is the usual minimum for text.
            return levels.filter { ($0 + 0.05) / 0.05 < 4.5 }.count * 10 <= levels.count
        }
    }

    private func luminance(of image: CGImage, in area: CGRect) -> [Double] {
        let area = area.integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard !area.isEmpty, let data = image.dataProvider?.data as Data? else { return [] }
        func linear(_ byte: UInt8) -> Double { let c = Double(byte) / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        var levels: [Double] = []
        for y in Int(area.minY)..<Int(area.maxY) {
            for x in Int(area.minX)..<Int(area.maxX) {
                let i = y * image.bytesPerRow + x * 4
                levels.append(0.2126 * linear(data[i]) + 0.7152 * linear(data[i + 1]) + 0.0722 * linear(data[i + 2]))
            }
        }
        return levels
    }

    // MARK: File

    /// 1x and 2x in one TIFF, so Finder is sharp on every screen.
    func write(to file: URL, workFolder: URL, runner: ToolRunner) async throws {
        var parts: [String] = []
        for scale in [1, 2] {
            let part = workFolder.appending(path: "background-\(scale).tiff")
            guard let image = draw(scale: scale, bleed: true),
                  let destination = CGImageDestinationCreateWithURL(part as CFURL, "public.tiff" as CFString, 1, nil) else { throw PackError.diskFull(needed: nil) }
            CGImageDestinationAddImage(destination, image, [
                kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale,
                kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFCompression: 5],
            ] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { throw PackError.diskFull(needed: nil) }
            parts.append(part.path)
        }
        try await runner.run("/usr/bin/tiffutil", ["-cathidpicheck"] + parts + ["-out", file.path])
    }
}
