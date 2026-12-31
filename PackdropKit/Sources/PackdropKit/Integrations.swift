import Foundation

/// Something Packdrop puts into the home folder when asked, and takes away again.
public protocol Integration: Sendable {
    /// Where it is, or would be.
    var place: URL { get }
    var state: IntegrationState { get }
    func install() throws
    func remove() throws
}

/// `outdated`: something else is there, for example what an older version of Packdrop has installed.
public enum IntegrationState: Sendable { case missing, current, outdated }

/// Teaches a coding agent to use the command line tool.
public struct AgentSkill: Integration {
    public enum Agent: CaseIterable, Sendable {
        case claudeCode, codex

        public var name: String { switch self { case .claudeCode: "Claude Code"; case .codex: "Codex" } }
        /// The folder for the skills of one person, from the home folder.
        public var folder: String { switch self { case .claudeCode: ".claude/skills"; case .codex: ".agents/skills" } }
    }

    public let place: URL
    private let text: String
    private let discard: @Sendable (URL) throws -> Void

    /// `template`: the text of `SKILL.md`, with `{tool}` where the path of the command line tool goes.
    public init(agent: Agent, template: String, tool: URL, home: URL = .homeDirectory, discard: @escaping @Sendable (URL) throws -> Void = moveToTrash) {
        place = home.appending(path: agent.folder + "/packdrop")
        text = template.replacingOccurrences(of: "{tool}", with: tool.path)
        self.discard = discard
    }

    private var file: URL { place.appending(path: "SKILL.md") }

    public var state: IntegrationState {
        guard isThere(place) else { return .missing }
        return (try? String(contentsOf: file, encoding: .utf8)) == text ? .current : .outdated
    }

    public func install() throws {
        try remove()
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    public func remove() throws { try clear(place, discard: discard) }
}

/// The command `packdrop` for Terminal. A link into the app, so it is always as new as the app.
public struct CommandLink: Integration {
    public let place: URL
    private let tool: URL
    private let discard: @Sendable (URL) throws -> Void

    public init(tool: URL, home: URL = .homeDirectory, discard: @escaping @Sendable (URL) throws -> Void = moveToTrash) {
        place = home.appending(path: ".local/bin/packdrop")
        self.tool = tool
        self.discard = discard
    }

    public var state: IntegrationState {
        guard isThere(place) else { return .missing }
        return (try? FileManager.default.destinationOfSymbolicLink(atPath: place.path)) == tool.path ? .current : .outdated
    }

    public func install() throws {
        try remove()
        try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: place.path, withDestinationPath: tool.path)
    }

    public func remove() throws { try clear(place, discard: discard) }
}

@Sendable public func moveToTrash(_ file: URL) throws { try FileManager.default.trashItem(at: file, resultingItemURL: nil) }

/// Also true for a link that leads nowhere.
private func isThere(_ file: URL) -> Bool { (try? FileManager.default.attributesOfItem(atPath: file.path)) != nil }

/// Only the link itself goes when it is one. Everything else may have been changed by hand, so it can be brought back.
private func clear(_ file: URL, discard: (URL) throws -> Void) throws {
    guard let type = try? FileManager.default.attributesOfItem(atPath: file.path)[.type] as? FileAttributeType else { return }
    if type == .typeSymbolicLink { try FileManager.default.removeItem(at: file) } else { try discard(file) }
}
