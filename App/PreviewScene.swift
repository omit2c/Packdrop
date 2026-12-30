import PackdropKit
import SwiftUI

/// What the preview needs from the disk: the app, its icon and the background.
@MainActor @Observable final class PreviewScene {
    struct Input: Equatable { let project: Project, base: URL, isActive: Bool }

    private(set) var app: AppInfo?
    private(set) var icon: NSImage?
    /// The chosen one, or else the app's.
    private(set) var volumeIcon: NSImage?
    private(set) var background: CGImage?
    private(set) var namesAreReadable = true
    private(set) var problem: LocalizedStringResource?
    @ObservationIgnored private var built: Date?
    @ObservationIgnored private var picture: BackgroundPicture?

    /// The name as this Mac's Finder shows it, with or without ".app".
    var appName: String? { app.map { FileManager.default.displayName(atPath: $0.url.path) } }

    func update(_ project: Project, base: URL) async {
        problem = nil
        do {
            let current = try Packer(project: project, base: base).appInfo()
            // A new build can have the same version and another icon. Signing it touches this file.
            let signature = current.url.appending(path: "Contents/_CodeSignature/CodeResources")
            let stamp = (try? FileManager.default.attributesOfItem(atPath: signature.path))?[.modificationDate] as? Date
            if current != app || icon == nil || stamp != built { icon = NSWorkspace.shared.icon(forFile: current.url.path) }
            built = stamp
            app = current
        } catch {
            (app, icon) = (nil, nil)
            if error as? PackError != .noApp { problem = (error as? PackError)?.message }
        }
        volumeIcon = icon
        if let path = project.volumeIcon {
            let file = Project.resolve(path, base: base)
            volumeIcon = NSImage(contentsOf: file)
            if volumeIcon == nil { problem = problem ?? PackError.iconUnreadable(file.lastPathComponent).message }
        }
        let name = app?.fileName ?? "App.app", old = picture
        let result = await Task.detached(priority: .userInitiated) {
            Result {
                let picture = try BackgroundPicture(project: project, base: base, appFileName: name, reusing: old)
                return (picture, picture.isNeeded ? picture.draw(scale: 2) : nil, picture.namesAreReadable())
            }
        }.value
        guard !Task.isCancelled else { return }
        switch result {
        case .success(let (picture, image, readable)): (self.picture, background, namesAreReadable) = (picture, image, readable)
        case .failure(let error): (picture, background, namesAreReadable) = (nil, nil, true); problem = problem ?? (error as? PackError)?.message
        }
    }

    /// Finder shows links with a small arrow. NSWorkspace does too, if there is a link.
    static let applicationsIcon: NSImage = {
        let link = FileManager.default.temporaryDirectory.appending(path: "Applications-\(UUID().uuidString)")
        try? FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "/Applications")
        defer { try? FileManager.default.removeItem(at: link) }
        return NSWorkspace.shared.icon(forFile: FileManager.default.fileExists(atPath: link.path) ? link.path : "/Applications")
    }()
}
