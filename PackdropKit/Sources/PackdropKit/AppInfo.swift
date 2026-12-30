import Foundation

/// What Packdrop reads from the app. It never writes to it.
public struct AppInfo: Equatable, Sendable {
    public let url: URL
    public let name: String
    public let version: String

    public var fileName: String { url.lastPathComponent }

    public init(url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { throw PackError.appMissing(url.path) }
        let plist = url.appending(path: "Contents/Info.plist")
        guard url.pathExtension.lowercased() == "app", let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { throw PackError.notAnApp(url.lastPathComponent) }
        guard !url.lastPathComponent.hasPrefix(".") else { throw PackError.appHidden(url.lastPathComponent) }
        func text(_ keys: String...) -> String? {
            keys.lazy.compactMap { info[$0] as? String }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
        }
        self.url = url.standardizedFileURL
        name = text("CFBundleDisplayName", "CFBundleName") ?? url.deletingPathExtension().lastPathComponent
        version = text("CFBundleShortVersionString", "CFBundleVersion") ?? "1.0"
    }

    /// Bytes of all files, to know whether the disk has room.
    func size() -> Int64 {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .isRegularFileKey]
        guard let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys)) else { return 0 }
        return files.reduce(0) { sum, file in
            let values = try? (file as? URL)?.resourceValues(forKeys: keys)
            return sum + Int64(values?.fileSize ?? 0)
        }
    }
}
