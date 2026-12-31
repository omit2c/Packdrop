import AppKit
import PackdropKit

/// Asks once after installing whether the disk image Packdrop came from can go.
@MainActor enum InstallerQuestion {
    private static let key = "InstallerQuestionBuild"

    /// Only the first start of each installed version looks for the image.
    static func askOnFirstLaunch() {
        let app = Bundle.main.bundleURL.resolvingSymlinksInPath()
        guard let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              UserDefaults.standard.string(forKey: key) != build,
              // Not when started from the image itself.
              FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
                  .contains(where: { app.path.hasPrefix($0.resolvingSymlinksInPath().path + "/") }) else { return }
        UserDefaults.standard.set(build, forKey: key)
        Task {
            guard let image = await InstallerImage.find(for: app) else { return }
            await ask(about: image)
        }
    }

    private static func ask(about image: InstallerImage) async {
        let name = image.file.lastPathComponent
        let answer = await show(
            String(localized: "Packdrop is installed"),
            String(localized: "Do you want to eject the disk image and move “\(name)” to the Trash?"),
            buttons: [String(localized: "Move to Trash"), String(localized: "Keep")]
        )
        guard answer == .alertFirstButtonReturn else { return }
        do { try await image.eject() } catch {
            await show(String(localized: "The disk image could not be ejected"),
                       String(localized: "It is still in use, so “\(name)” was not moved to the Trash."))
            return
        }
        do { try FileManager.default.trashItem(at: image.file, resultingItemURL: nil) } catch {
            await show(String(localized: "“\(name)” could not be moved to the Trash"),
                       String(localized: "The disk image was ejected. You can delete the file in Finder."))
        }
    }

    @discardableResult
    private static func show(_ title: String, _ text: String, buttons: [String] = []) async -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        for button in buttons { alert.addButton(withTitle: button) }
        if buttons.count > 1 { alert.buttons.last?.keyEquivalent = "\u{1b}" }
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else { return alert.runModal() }
        return await alert.beginSheetModal(for: window)
    }
}
