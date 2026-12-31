import Foundation
import Testing
@testable import PackdropKit

/// In a folder of their own, never in the real home folder or the real Trash.
@Suite struct Integrations {
    let home: URL, tool = URL(filePath: "/Applications/Some App.app/Contents/Helpers/packdrop")
    private let files = FileManager.default

    init() throws {
        home = FileManager.default.temporaryDirectory.appending(path: "PackdropHome-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: home, withIntermediateDirectories: true)
    }

    private var trash: URL { home.appending(path: "trash") }
    private var discard: @Sendable (URL) throws -> Void {
        { [trash] file in
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: file, to: trash.appending(path: UUID().uuidString))
        }
    }
    private func skill(_ agent: AgentSkill.Agent, _ text: String = "Run {tool}") -> AgentSkill {
        AgentSkill(agent: agent, template: text, tool: tool, home: home, discard: discard)
    }
    private func discarded() -> Int { (try? files.contentsOfDirectory(atPath: trash.path).count) ?? 0 }

    @Test(arguments: [(AgentSkill.Agent.claudeCode, ".claude/skills/packdrop/SKILL.md"), (.codex, ".agents/skills/packdrop/SKILL.md")])
    func installsAndRemovesTheSkill(agent: AgentSkill.Agent, path: String) throws {
        defer { try? files.removeItem(at: home) }
        let skill = skill(agent), file = home.appending(path: path)
        #expect(skill.state == .missing)
        try skill.install()
        #expect(skill.state == .current)
        #expect(try String(contentsOf: file, encoding: .utf8) == "Run \(tool.path)")
        try skill.remove()
        #expect(skill.state == .missing)
        #expect(files.fileExists(atPath: file.deletingLastPathComponent().deletingLastPathComponent().path))    // other skills stay
    }

    @Test func anotherSkillIsOutdatedAndGoesToTheTrash() throws {
        defer { try? files.removeItem(at: home) }
        try skill(.codex, "Old").install()
        #expect(skill(.codex).state == .outdated)
        try skill(.codex).install()
        #expect(skill(.codex).state == .current && discarded() == 1)
    }

    @Test func aLinkedSkillLosesOnlyItsLink() throws {
        defer { try? files.removeItem(at: home) }
        let shared = home.appending(path: "shared"), place = skill(.claudeCode).place
        try files.createDirectory(at: shared, withIntermediateDirectories: true)
        try Data("Mine".utf8).write(to: shared.appending(path: "SKILL.md"))
        try files.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.createSymbolicLink(at: place, withDestinationURL: shared)
        try skill(.claudeCode).install()
        #expect(skill(.claudeCode).state == .current)
        #expect(try String(contentsOf: shared.appending(path: "SKILL.md"), encoding: .utf8) == "Mine")
    }

    @Test func linksTheCommandToTheApp() throws {
        defer { try? files.removeItem(at: home) }
        let link = CommandLink(tool: tool, home: home, discard: discard)
        #expect(link.state == .missing)
        try link.install()
        // The app is not there, so this link leads nowhere, but it is the right one.
        #expect(link.state == .current)
        let other = CommandLink(tool: URL(filePath: "/elsewhere/packdrop"), home: home, discard: discard)
        #expect(other.state == .outdated)
        try other.install()
        #expect(other.state == .current && discarded() == 0)
        try other.remove()
        #expect(other.state == .missing)
    }

    @Test func aProgramWithTheSameNameGoesToTheTrash() throws {
        defer { try? files.removeItem(at: home) }
        let link = CommandLink(tool: tool, home: home, discard: discard)
        try files.createDirectory(at: link.place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: link.place)
        #expect(link.state == .outdated)
        try link.install()
        #expect(link.state == .current && discarded() == 1)
    }
}
