import AppKit
import ImageIO

/// The icon of the mounted image in Finder's sidebar and on the desktop.
enum VolumeIcon {
    static let fileName = ".VolumeIcon.icns"

    /// The chosen picture, or else the app's own icon.
    static func data(for project: Project, app: AppInfo, base: URL) throws -> Data {
        if let path = project.volumeIcon {
            let file = Project.resolve(path, base: base)
            guard let data = try? Data(contentsOf: file), let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let type = CGImageSourceGetType(source) as String?,
                  let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 512,
                  ] as CFDictionary),
                  let icon = type == "com.apple.icns" ? data : icns(picture)
            else { throw PackError.iconUnreadable(file.lastPathComponent) }
            return icon
        }
        // Straight from the app, because NSWorkspace gives it in the style (dark, tinted …) this Mac is set to.
        if let file = app.iconFile, let data = try? Data(contentsOf: file) { return data }
        var size = CGRect(x: 0, y: 0, width: 512, height: 512)
        guard let picture = NSWorkspace.shared.icon(forFile: app.url.path).cgImage(forProposedRect: &size, context: nil, hints: nil), let icon = icns(picture)
        else { throw PackError.iconUnreadable(app.fileName) }
        return icon
    }

    /// Tells Finder to look for the file. This is the "has custom icon" bit in the Finder info of the disk's top folder.
    static func activate(on disk: URL) throws {
        var info = [UInt8](repeating: 0, count: 32)
        info[8] = 0x04
        guard setxattr(disk.path, "com.apple.FinderInfo", info, info.count, 0, 0) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
    }

    /// All sizes the picture is large enough for, up to 512, where ImageIO stops. Pictures that are not square get see-through edges.
    private static func icns(_ picture: CGImage) -> Data? {
        let longest = max(picture.width, picture.height), sizes = [16, 32, 128, 256, 512].filter { $0 <= max(longest, 128) }
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, "com.apple.icns" as CFString, sizes.count, nil) else { return nil }
        for size in sizes {
            guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.interpolationQuality = .high
            let scale = Double(size) / Double(longest), width = Double(picture.width) * scale, height = Double(picture.height) * scale
            context.draw(picture, in: CGRect(x: (Double(size) - width) / 2, y: (Double(size) - height) / 2, width: width, height: height))
            guard let image = context.makeImage() else { return nil }
            CGImageDestinationAddImage(file, image, nil)
        }
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }
}
