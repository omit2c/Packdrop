import PackdropKit
import SwiftUI

/// What the preview needs from the disk: the app, its icon and the background.
@MainActor @Observable final class PreviewScene {
    struct Input: Equatable { let project: Project, base: URL, isActive: Bool }

    private(set) var content = WindowContent()
    private(set) var namesAreReadable = true
    private(set) var problem: LocalizedStringResource?
    @ObservationIgnored private var built: Date?
    @ObservationIgnored private var picture: BackgroundPicture?

    var app: AppInfo? { content.app }
    var volumeIcon: NSImage? { content.volumeIcon }

    func update(_ project: Project, base: URL) async {
        problem = nil
        do {
            let current = try Packer(project: project, base: base).appInfo()
            // A new build can have the same version and another icon. Signing it touches this file.
            let signature = current.url.appending(path: "Contents/_CodeSignature/CodeResources")
            let stamp = (try? FileManager.default.attributesOfItem(atPath: signature.path))?[.modificationDate] as? Date
            if current != app || content.icon == nil || stamp != built { content.icon = NSWorkspace.shared.icon(forFile: current.url.path) }
            built = stamp
            content.app = current
        } catch {
            (content.app, content.icon) = (nil, nil)
            if error as? PackError != .noApp { problem = (error as? PackError)?.message }
        }
        var volumeIcon = content.icon
        if let path = project.volumeIcon {
            let file = Project.resolve(path, base: base)
            volumeIcon = NSImage(contentsOf: file)
            if volumeIcon == nil { problem = problem ?? PackError.iconUnreadable(file.lastPathComponent).message }
        }
        content.volumeIcon = volumeIcon
        let name = app?.fileName ?? "App.app", old = picture
        let result = await Task.detached(priority: .userInitiated) {
            Result {
                let picture = try BackgroundPicture(project: project, base: base, appFileName: name, reusing: old)
                return (picture, picture.isNeeded ? picture.draw(scale: 2) : nil, picture.namesAreReadable())
            }
        }.value
        guard !Task.isCancelled else { return }
        switch result {
        case .success(let (picture, image, readable)): (self.picture, content.background, namesAreReadable) = (picture, image, readable)
        case .failure(let error): (picture, content.background, namesAreReadable) = (nil, nil, true); problem = problem ?? (error as? PackError)?.message
        }
    }
}
