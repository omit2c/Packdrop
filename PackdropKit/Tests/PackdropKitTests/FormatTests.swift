import AppKit
import Testing
@testable import PackdropKit

@Suite struct Layouts {
    @Test func writesAndReadsBack() throws {
        var project = Project()
        project.window = .init(width: 700, height: 420); project.iconSize = 96; project.appPosition = .init(x: 111, y: 222)
        let records = try WindowLayout.records(for: project, appFileName: "Grüne Äpfel.app", backgroundAlias: nil)
        let store = try DSStore(data: DSStore(records: records).data())
        #expect(Set(store.records) == Set(records))
        guard case .blob(let place)? = store["Grüne Äpfel.app", "Iloc"] else { Issue.record("no position"); return }
        #expect(Array(place.prefix(8)) == [0, 0, 0, 111, 0, 0, 0, 222])
        #expect(store.records.contains { Array($0.name.unicodeScalars) == Array("Grüne Äpfel.app".decomposedStringWithCanonicalMapping.unicodeScalars) })
        guard case .blob(let window)? = store[".", "bwsp"] else { Issue.record("no window"); return }
        let settings = try #require(try PropertyListSerialization.propertyList(from: window, format: nil) as? [String: Any])
        #expect(settings["WindowBounds"] as? String == "{{200, 200}, {700, 452}}")
        #expect(settings["ShowTabView"] as? Bool == false)
    }

    @Test func rejectsDamagedFiles() throws {
        let good = try DSStore(records: [.init(name: ".", code: "vSrn", value: .long(1))]).data()
        #expect(throws: (any Error).self) { try DSStore(data: Data()) }
        #expect(throws: (any Error).self) { try DSStore(data: good.prefix(3000)) }
        #expect(throws: (any Error).self) { try DSStore(data: Data(repeating: 0xFF, count: 9000)) }
    }

    /// The name positions measured in Finder: icon size, text size, baseline below the icon center.
    @Test(arguments: [(48, 12, 42.0), (64, 10, 50), (64, 16, 54), (128, 11, 86), (128, 13, 88), (128, 16, 90.5), (192, 13, 124), (256, 14, 161)])
    func namesSitWhereFinderDrawsThem(icon: Int, text: Int, measured: Double) {
        #expect(abs(WindowLayout.baseline(iconSize: icon, textSize: text) - measured) <= 1.1)
    }

    @Test func warnsAboutDarkBackgrounds() throws {
        func readable(_ background: Project.Background, plates: Bool = false) throws -> Bool {
            var project = Project(); project.background = background; project.namePlates = plates
            return try BackgroundPicture(project: project, base: URL(filePath: "/"), appFileName: "A.app").namesAreReadable()
        }
        #expect(try readable(.automatic))
        #expect(try readable(.color("#FFFFFF")))
        #expect(try readable(Project().background))
        #expect(try !readable(.color("#102040")))
        #expect(try readable(.color("#102040"), plates: true))
        #expect(throws: PackError.pictureUnreadable("no.png")) { try readable(.picture("no.png")) }
    }
}

@Suite struct ProjectFiles {
    @Test func survivesSaving() throws {
        var project = Project()
        project.app = "../build/My App.app"; project.background = .picture("art/bild.png"); project.volumeIcon = "art/disk.icns"; project.signingIdentity = "Developer ID Application: Jane Doe"
        #expect(try Project(json: project.json()) == project)
        project.background = .automatic
        #expect(try Project(json: project.json()) == project)
        #expect(String(decoding: try project.json(), as: UTF8.self).contains(#""background" : "automatic""#))
    }

    @Test func fillsMissingFields() throws {
        let project = try Project(json: Data(##"{ "app": "A.app", "background": { "color": "#112233" } }"##.utf8))
        #expect(project.iconSize == 128 && project.background == .color("#112233"))
    }

    @Test func explainsBadFiles() {
        #expect(throws: PackError.projectTooNew) { try Project(json: Data(#"{ "format": 99, "app": 5 }"#.utf8)) }
        #expect(throws: PackError.outOfRange("iconSize", 9000, 32, 256)) { try Project(json: Data(#"{ "iconSize": 9000 }"#.utf8)) }
        #expect(throws: PackError.badColor("red")) { try Project(json: Data(#"{ "background": { "color": "red" } }"#.utf8)) }
        #expect { try Project(json: Data("nonsense".utf8)) } throws: { if case PackError.projectUnreadable = $0 { true } else { false } }
    }

    @Test func keepsNameAndVersionFlexible() {
        let template = Project.template(from: "Glider-1.2.dmg", name: "Glider", version: "1.2")
        #expect(template == "{name}-{version}.dmg")
        #expect(Project.fill(template, name: "Glider", version: "1.3") == "Glider-1.3.dmg")
        #expect(Project.template(from: "Tool11 1.dmg", name: "X", version: "1") == "Tool11 {version}.dmg")
        #expect(Project.template(from: "App 1.2.1.dmg", name: "X", version: "1.2") == "App 1.2.1.dmg")
        #expect(Project.fill("{name}", name: "AC/DC: Live", version: "1") == "AC-DC- Live")
        #expect(Project.template(from: "{name}-{version}", name: "name", version: "2") == "{name}-{version}")
    }

    @Test func pathsFollowTheFile() {
        var project = Project(); project.app = "/Users/a/build/A.app"; project.output = "/Users/a/dist/{name}.dmg"
        project.rebase(from: URL(filePath: "/"), to: URL(filePath: "/Users/a/repo/"))
        #expect(project.app == "../build/A.app" && project.output == "../dist/{name}.dmg")
        #expect(Project.resolve(project.app, base: URL(filePath: "/Users/a/repo/")).path == "/Users/a/build/A.app")
        project.outputFolder = ""
        #expect(project.output == "{name}.dmg")
        project.outputFolder = "../x"; project.outputName = "b.dmg"
        #expect(project.output == "../x/b.dmg")
        var empty = Project(); empty.rebase(from: URL(filePath: "/"), to: URL(filePath: "/Users/a/repo/"))
        #expect(empty == Project())
        #expect(Project.relative(URL(filePath: "/Volumes/X/A.app"), to: URL(filePath: "/Volumes/Y/")) == "/Volumes/X/A.app")
    }
}

@Suite struct Tools {
    @Test func hidesTeamIDs() throws {
        #expect(ToolRunner.redact("Developer ID Application: Jane (AB12CD34EF)") == "Developer ID Application: Jane (team ID)")
        #expect(ToolRunner.redact("TeamIdentifier=AB12CD34EF") == "TeamIdentifier=(team ID)")
        #expect(ToolRunner.redact(#""teamId": "AB12CD34EF""#) == #""teamId": "(team ID)""#)
        #expect(ToolRunner.redact("teamID: AB12CD34EF") == "teamID: (team ID)")
        var project = Project(); project.signingIdentity = "Developer ID Application: Jane (AB12CD34EF)"
        #expect(project.signingIdentity == "Developer ID Application: Jane")
        #expect(try Project(json: Data(#"{ "signingIdentity": "Jane (AB12CD34EF)" }"#.utf8)).signingIdentity == "Jane")
    }

    @Test func readsCertificates() throws {
        let a = String(repeating: "A", count: 40), b = String(repeating: "B", count: 40), c = String(repeating: "C", count: 40)
        let all = Identity.parse("  1) \(a) \"Developer ID Application: Jane (Work) Doe (AB12CD34EF)\"\n  2) \(b) \"Apple Development: Jane (AB12CD34EF)\"\n  3) \(c) \"Apple Development: Jane (XX12CD34EF)\"\n     3 valid identities found")
        #expect(all.map(\.name) == ["Developer ID Application: Jane (Work) Doe", "Apple Development: Jane", "Apple Development: Jane"])
        #expect(try Identity.find(all[0].name, in: all).id == a)
        #expect(throws: PackError.identityAmbiguous("Apple Development: Jane")) { try Identity.find("Apple Development: Jane", in: all) }
        #expect(throws: PackError.identityMissing("Nobody")) { try Identity.find("Nobody", in: all) }
    }

    @Test func explainsRejections() {
        let log = #"log: { "status": "Invalid", "issues": [ { "message": "Not signed." }, { "message": "Not signed." }, { "message": "No hardened runtime." } ] }"#
        #expect(Notary.reasons(log) == "Not signed. No hardened runtime.")
    }
}
