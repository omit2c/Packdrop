import Foundation

/// A certificate in the keychain that can sign.
public struct Identity: Identifiable, Hashable, Sendable {
    /// SHA-1 of the certificate. Unlike the name, it is unique.
    public let id: String
    /// Without the team ID: "Developer ID Application: Jane Doe". This is what goes into project files.
    public let name: String

    public var isDeveloperID: Bool { name.hasPrefix("Developer ID Application") }

    public static func all() async throws -> [Identity] {
        parse(try await ToolRunner(log: { _ in }).run("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"]))
    }

    static func withoutTeam(_ name: String) -> String { name.replacing(/\s+\([A-Z0-9]{10}\)$/, with: "") }

    static func parse(_ output: String) -> [Identity] {
        output.matches(of: /\d+\)\s+([0-9A-F]{40})\s+"(.+?)(?:\s+\([A-Z0-9]{10}\))?"/)
            .map { Identity(id: String($0.output.1), name: String($0.output.2)) }
    }

    public static func find(_ name: String, in identities: [Identity]) throws -> Identity {
        let matches = identities.filter { $0.name == name || $0.id == name }
        guard let match = matches.first else { throw PackError.identityMissing(name) }
        guard matches.count == 1 else { throw PackError.identityAmbiguous(name) }
        return match
    }
}

/// Apple's notary service. The password stays in the keychain profile; Packdrop only knows its name.
enum Notary {
    static func checkProfile(_ profile: String, runner: ToolRunner) async throws {
        do { try await runner.run("/usr/bin/xcrun", ["notarytool", "history", "--keychain-profile", profile, "--output-format", "json"]) }
        catch is ToolRunner.Failure { throw PackError.notaryProfileMissing(profile) }
    }

    static func checkApp(_ app: URL, runner: ToolRunner) async throws {
        let output = try? await runner.run("/usr/bin/codesign", ["-dvv", app.path])
        try Task.checkCancellation()
        guard output?.contains("Authority=Developer ID Application") == true else { throw PackError.notaryAppNotSigned }
    }

    static func notarize(_ image: URL, profile: String, runner: ToolRunner) async throws {
        struct Answer: Decodable { let id: String?, status: String? }
        let output: String
        do {
            output = try await runner.run("/usr/bin/xcrun", ["notarytool", "submit", image.path, "--keychain-profile", profile, "--wait", "--output-format", "json"])
        } catch let failure as ToolRunner.Failure { output = failure.output }
        let answer = json(output).flatMap { try? JSONDecoder().decode(Answer.self, from: $0) }
        guard answer?.status == "Accepted" else {
            guard let id = answer?.id, answer?.status == "Invalid" || answer?.status == "Rejected" else { throw PackError.notaryFailed }
            let log = (try? await runner.run("/usr/bin/xcrun", ["notarytool", "log", id, "--keychain-profile", profile])) ?? ""
            throw PackError.notaryRejected(reasons(log))
        }
        do { try await runner.run("/usr/bin/xcrun", ["stapler", "staple", image.path]) }
        catch is ToolRunner.Failure { throw PackError.notaryFailed }
    }

    /// The first few problems from Apple's log, each one once.
    static func reasons(_ log: String) -> String {
        struct Log: Decodable { struct Issue: Decodable { let message: String? }; let issues: [Issue]? }
        let issues = json(log).flatMap { try? JSONDecoder().decode(Log.self, from: $0) }?.issues ?? []
        var seen = Set<String>()
        return issues.compactMap(\.message).filter { seen.insert($0).inserted }.prefix(3).joined(separator: " ")
    }

    private static func json(_ text: String) -> Data? {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end else { return nil }
        return Data(text[start...end].utf8)
    }
}
