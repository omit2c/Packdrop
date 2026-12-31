import Foundation

/// Everything the user decides about an image. This is what a `.packdrop` file holds, as plain JSON.
///
/// Paths are relative to the folder of the project file, so the file works on another Mac.
/// `volumeName` and `output` may contain `{name}` and `{version}`, so the next version needs no edits.
public struct Project: Codable, Equatable, Sendable {
    public struct Point: Codable, Equatable, Sendable {
        public var x: Int, y: Int
        public init(x: Int, y: Int) { self.x = x; self.y = y }
    }
    public struct Size: Codable, Equatable, Sendable {
        public var width: Int, height: Int
        public init(width: Int, height: Int) { self.width = width; self.height = height }
    }
    public enum Background: Equatable, Sendable {
        /// Finder's own background: white, or dark in dark mode.
        case automatic
        /// `#RRGGBB` in sRGB.
        case color(String)
        /// A path to a picture.
        case picture(String)
    }

    public static let currentFormat = 1
    public static let windowWidths = 320...1600, windowHeights = 240...1000
    public static let iconSizes = 32...256, textSizes = 10...16

    public var format = Project.currentFormat
    public var app = ""
    public var volumeName = "{name}"
    /// A picture or `.icns` for the mounted image. `nil`: the app's icon.
    public var volumeIcon: String?
    public var output = "{name}-{version}.dmg"
    /// The visible part of the window, without the title bar.
    public var window = Size(width: 660, height: 400)
    public var iconSize = 128
    public var textSize = 13
    /// Centers of the icons, from the top left.
    public var appPosition = Point(x: 170, y: 176)
    public var applicationsPosition = Point(x: 490, y: 176)
    public var background = Background.color("#E3EEF0")
    /// An arrow from the app to the Applications folder. Not drawn on the automatic background.
    public var arrow = true
    /// Light plates behind the names, for dark pictures.
    public var namePlates = false
    /// Name of a certificate in the keychain, without the team ID. `nil`: not signed.
    public var signingIdentity: String? {
        didSet { signingIdentity = signingIdentity.map(Identity.withoutTeam) }
    }
    /// Name of a profile saved with `notarytool store-credentials`. `nil`: not notarized.
    public var notaryProfile: String?

    public init() {}

    // MARK: File

    public init(json: Data) throws {
        struct Version: Decodable { var format: Int? }
        do {
            let format = try JSONDecoder().decode(Version.self, from: json).format ?? Project.currentFormat
            guard format <= Project.currentFormat else { throw PackError.projectTooNew }
            self = try JSONDecoder().decode(Project.self, from: json)
        } catch let error as PackError {
            throw error
        } catch {
            throw PackError.projectUnreadable(String(describing: error))
        }
        try validate()
    }

    public init(contentsOf file: URL) throws {
        guard let json = try? Data(contentsOf: file) else { throw PackError.projectMissing(file.path) }
        try self.init(json: json)
    }

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self) + Data("\n".utf8)
    }

    /// Finder does strange things with sizes out of range, so they stop here.
    public func validate() throws {
        func check(_ field: String, _ value: Int, _ range: ClosedRange<Int>) throws {
            guard range.contains(value) else { throw PackError.outOfRange(field, value, range.lowerBound, range.upperBound) }
        }
        try check("window.width", window.width, Project.windowWidths)
        try check("window.height", window.height, Project.windowHeights)
        try check("iconSize", iconSize, Project.iconSizes)
        try check("textSize", textSize, Project.textSizes)
        for (field, point) in [("appPosition", appPosition), ("applicationsPosition", applicationsPosition)] {
            try check(field + ".x", point.x, 0...window.width)
            try check(field + ".y", point.y, 0...window.height)
        }
        guard !(app + output + volumeName).contains("\0") else { throw PackError.badName }
        if case .color(let hex) = background, Project.rgb(hex) == nil { throw PackError.badColor(hex) }
    }

    private enum CodingKeys: String, CodingKey {
        case format, app, volumeName, volumeIcon, output, window, iconSize, textSize, appPosition, applicationsPosition
        case background, arrow, namePlates, signingIdentity, notaryProfile
    }

    /// Fields that are missing keep their default, so hand-written files can be short.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ field: inout T) throws { field = try c.decodeIfPresent(T.self, forKey: key) ?? field }
        try read(.format, &format); try read(.app, &app); try read(.volumeName, &volumeName); try read(.output, &output)
        try read(.window, &window); try read(.iconSize, &iconSize); try read(.textSize, &textSize)
        try read(.appPosition, &appPosition); try read(.applicationsPosition, &applicationsPosition)
        try read(.background, &background); try read(.arrow, &arrow); try read(.namePlates, &namePlates)
        volumeIcon = try c.decodeIfPresent(String.self, forKey: .volumeIcon)
        signingIdentity = try c.decodeIfPresent(String.self, forKey: .signingIdentity).map(Identity.withoutTeam)
        notaryProfile = try c.decodeIfPresent(String.self, forKey: .notaryProfile)
    }

    // MARK: Paths

    public static func resolve(_ path: String, base: URL) -> URL {
        URL(filePath: path, relativeTo: path.hasPrefix("/") ? nil : base.absoluteURL).standardizedFileURL
    }

    public static func relative(_ file: URL, to base: URL) -> String {
        let to = file.standardizedFileURL.pathComponents, from = base.standardizedFileURL.pathComponents
        let shared = zip(to, from).prefix { $0 == $1 }.count
        // Nothing in common but "/" (or another disk): a relative path would only be confusing.
        guard shared > 1, !(to[1] == "Volumes" && shared == 2) else { return file.standardizedFileURL.path }
        return (Array(repeating: "..", count: from.count - shared) + to[shared...]).joined(separator: "/")
    }

    /// Rewrites the paths after the project file has moved from one folder to another.
    public mutating func rebase(from old: URL, to new: URL) {
        func move(_ path: String) -> String { path.isEmpty ? path : Project.relative(Project.resolve(path, base: old), to: new) }
        // Without an app there is no folder for the image yet, only the name.
        if !app.isEmpty { app = move(app); output = move(output) }
        if case .picture(let path) = background { background = .picture(move(path)) }
        volumeIcon = volumeIcon.map(move)
    }

    /// Packs this app from now on. The first app also decides where the image goes: next to it.
    public mutating func takeApp(at url: URL, base: URL) throws {
        guard url.pathExtension.lowercased() == "app" else { throw PackError.notAnApp(url.lastPathComponent) }
        let bundle = try AppInfo(url: url)
        // Keep the output folder when replacing an app.
        if app.isEmpty {
            let folder = bundle.url.deletingLastPathComponent()
            let isInstalled = folder.path.hasPrefix("/Applications") || !FileManager.default.isWritableFile(atPath: folder.path)
            outputFolder = Self.relative(isInstalled ? .downloadsDirectory : folder, to: base)
        }
        app = Self.relative(bundle.url, to: base)
    }

    /// The folder part of `output`, with "/" at the end, or nothing for the folder of the project file.
    public var outputFolder: String {
        get { output.lastIndex(of: "/").map { String(output[...$0]) } ?? "" }
        set { output = (newValue.isEmpty || newValue.hasSuffix("/") ? newValue : newValue + "/") + outputName }
    }
    public var outputName: String {
        get { String(output.dropFirst(outputFolder.count)) }
        set { output = outputFolder + newValue }
    }

    public var hasRelativePaths: Bool { !app.isEmpty && !app.hasPrefix("/") }

    // MARK: {name} and {version}

    public static func fill(_ template: String, name: String, version: String) -> String {
        // One pass, so an app that is really called "{version}" stays that way.
        template.split(separator: "{name}", omittingEmptySubsequences: false)
            .map { $0.replacingOccurrences(of: "{version}", with: fileSafe(version)) }
            .joined(separator: fileSafe(name))
    }

    /// The reverse: what someone typed, with the current name and version as placeholders again.
    public static func template(from text: String, name: String, version: String) -> String {
        var result = text
        for (value, placeholder) in [(fileSafe(name), "{name}"), (fileSafe(version), "{version}")] where !value.isEmpty {
            // Only whole words: version "1" is not part of "Tool11".
            let pattern = "(?<![\\p{L}\\p{N}.{])" + NSRegularExpression.escapedPattern(for: value) + "(?![\\p{L}\\p{N}}]|\\.\\p{N})"
            result = result.replacingOccurrences(of: pattern, with: NSRegularExpression.escapedTemplate(for: placeholder), options: .regularExpression)
        }
        return result
    }

    /// "/" separates folders, and Finder shows ":" as "/".
    static func fileSafe(_ text: String) -> String {
        text.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    }

    // MARK: Color

    public static func rgb(_ hex: String) -> (red: Double, green: Double, blue: Double)? {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let n = Int(digits, radix: 16) else { return nil }
        return (Double(n >> 16) / 255, Double(n >> 8 & 255) / 255, Double(n & 255) / 255)
    }
}

extension Project.Background: Codable {
    private enum Keys: String, CodingKey { case color, picture }

    /// `"automatic"`, `{ "color": "#E3EEF0" }` or `{ "picture": "art/background.png" }`
    public init(from decoder: Decoder) throws {
        if let word = try? decoder.singleValueContainer().decode(String.self), word == "automatic" { self = .automatic; return }
        let c = try decoder.container(keyedBy: Keys.self)
        if let path = try c.decodeIfPresent(String.self, forKey: .picture) { self = .picture(path) }
        else { self = .color(try c.decode(String.self, forKey: .color)) }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .automatic: var c = encoder.singleValueContainer(); try c.encode("automatic")
        case .color(let hex): var c = encoder.container(keyedBy: Keys.self); try c.encode(hex, forKey: .color)
        case .picture(let path): var c = encoder.container(keyedBy: Keys.self); try c.encode(path, forKey: .picture)
        }
    }
}
