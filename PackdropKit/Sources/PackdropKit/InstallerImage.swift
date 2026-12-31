import Foundation
import Security

/// The mounted disk image an installed app was copied from.
public struct InstallerImage: Equatable, Sendable {
    public let file: URL
    let device: String

    /// Only an image with exactly the same build of the app counts, so other versions and other people's images never do.
    public static func find(for app: URL) async -> InstallerImage? {
        guard let hash = codeHash(of: app) else { return nil }
        return await MountedImage.all().first { image in
            image.folders.contains { codeHash(of: $0.appending(path: app.lastPathComponent)) == hash }
        }.map { InstallerImage(file: $0.file, device: $0.device) }
    }

    /// Never by force: when the disk is in use, it stays.
    public func eject() async throws {
        let runner = ToolRunner(log: { _ in })
        // Spotlight and virus scanners like to look at new disks for a moment.
        for attempt in 1...4 {
            // The number of an ejected disk may belong to another one a moment later.
            guard await MountedImage.all().contains(where: { $0.file == file && $0.device == device }) else { return }
            do { try await runner.run("/usr/bin/hdiutil", ["detach", device], toTheEnd: true); return }
            catch let failure as ToolRunner.Failure {
                if attempt == 4 { throw failure }
                try await Task.sleep(for: .milliseconds(400 * attempt))
            }
        }
    }

    /// The same for every copy of a build, and different for every other build. `nil` without a signature.
    private static func codeHash(of app: URL) -> Data? {
        var code: SecStaticCode?, info: CFDictionary?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, [], &info) == errSecSuccess else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoUnique as String] as? Data
    }
}

/// A disk image that is open on this Mac, as hdiutil lists it.
struct MountedImage {
    let file: URL
    /// The whole disk, not one of its partitions.
    let device: String
    /// Where its volumes are.
    let folders: [URL]

    static func all() async -> [MountedImage] {
        guard let output = try? await ToolRunner(log: { _ in }).run("/usr/bin/hdiutil", ["info", "-plist"]),
              let start = output.range(of: "<?xml"),
              let info = try? PropertyListSerialization.propertyList(from: Data(output[start.lowerBound...].utf8), format: nil) as? [String: Any]
        else { return [] }
        return (info["images"] as? [[String: Any]] ?? []).compactMap { image in
            let parts = image["system-entities"] as? [[String: Any]] ?? []
            guard let path = image["image-path"] as? String,
                  let device = parts.compactMap({ $0["dev-entry"] as? String }).min(by: { $0.count < $1.count }) else { return nil }
            return MountedImage(file: URL(filePath: path), device: device, folders: parts.compactMap { $0["mount-point"] as? String }.map { URL(filePath: $0) })
        }
    }
}
