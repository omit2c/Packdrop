import AppKit
import Testing
@testable import PackdropKit

/// These run the real tools and need no certificate.
@Suite(.timeLimit(.minutes(2))) struct Packing {
    let folder: URL, temporary: URL
    private let quiet = ToolRunner(log: { _ in })

    init() throws {
        folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: "PackdropTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        temporary = folder.appending(path: "temporary", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
    }

    private func makeApp(_ name: String = "Grüne Äpfel & Co", megabytes: Int = 1) throws -> URL {
        let app = folder.appending(path: "\(name).app"), files = FileManager.default
        try files.createDirectory(at: app.appending(path: "Contents/MacOS"), withIntermediateDirectories: true)
        let info = ["CFBundleName": name, "CFBundleShortVersionString": "1.2", "CFBundleExecutable": "tool", "CFBundleIdentifier": "test.packdrop"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appending(path: "Contents/Info.plist"))
        try Data("#!/bin/sh\n".utf8).write(to: app.appending(path: "Contents/MacOS/tool"))
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: app.appending(path: "Contents/MacOS/tool").path)
        var noise = Data(count: megabytes << 20)                                   // cannot be compressed
        noise.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, $0.count) }
        try noise.write(to: app.appending(path: "Contents/noise"))
        try files.createSymbolicLink(atPath: app.appending(path: "Contents/link").path, withDestinationPath: "noise")
        return app
    }

    private func packer(_ app: URL, change: (inout Project) -> Void = { _ in }) -> Packer {
        var project = Project(); project.app = app.lastPathComponent; change(&project)
        var packer = Packer(project: project, base: folder); packer.temporaryFolder = temporary
        return packer
    }

    private func nothingIsLeft() async throws -> Bool {
        let info = try await quiet.run("/usr/bin/hdiutil", ["info"])
        return try FileManager.default.contentsOfDirectory(atPath: temporary.path).isEmpty && !info.contains(temporary.path)
    }

    @Test func packsAnUnsignedAppWithSpacesAndUmlauts() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try makeApp(), before = folder.appending(path: "before.app")
        try FileManager.default.copyItem(at: app, to: before)
        let image = try await packer(app).pack { _ in }
        #expect(image.lastPathComponent == "Grüne Äpfel & Co-1.2.dmg")
        #expect(Packer.isSame(app, before))
        #expect(try await nothingIsLeft())

        let disk = folder.appending(path: "disk")
        try await quiet.run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-mountpoint", disk.path, image.path])
        let content = Set(try FileManager.default.contentsOfDirectory(atPath: disk.path).map(\.precomposedStringWithCanonicalMapping))
        #expect(content.isSuperset(of: ["Grüne Äpfel & Co.app", "Applications", ".background", ".DS_Store"]))
        let store = try Data(contentsOf: disk.appending(path: ".DS_Store"))
        #expect(!store.contains(Data(NSUserName().utf8)) && !store.contains(Data("draft.dmg".utf8)))    // nothing about this Mac
        try await quiet.run("/usr/bin/hdiutil", ["detach", disk.path])
    }

    @Test func checkingCreatesNothing() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try makeApp("Tool"), image = folder.appending(path: "Tool-1.2.dmg")
        let report = try await packer(app).check { _ in }
        #expect(report.name == "Tool" && report.version == "1.2" && report.image == image.path && !report.imageExists)
        #expect(report.steps == ["prepare", "copy", "layout", "compress", "check"] && report.warnings.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: image.path))

        try Data().write(to: image)
        #expect(try await packer(app).check { _ in }.imageExists)
        await #expect(throws: PackError.pictureUnreadable("missing.png")) {
            try await packer(app) { $0.background = .picture("missing.png") }.check { _ in }
        }
        #expect(try await packer(app) { $0.background = .color("#101010") }.check { _ in }.warnings.count == 1)
    }

    @Test @MainActor func drawsTheWindowAsAPicture() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try makeApp("Tool")
        func picture(isDark: Bool = false, _ change: (inout Project) -> Void) throws -> NSBitmapImageRep {
            try #require(NSBitmapImageRep(data: try packer(app, change: change).previewPicture(isDark: isDark)))
        }
        func color(_ picture: NSBitmapImageRep, _ x: Int, _ y: Int) -> [Int] {
            var pixel = [Int](repeating: 0, count: 4)
            picture.getPixel(&pixel, atX: x, y: y)
            return Array(pixel.prefix(3))
        }
        let light = try picture { $0.window = .init(width: 500, height: 300); $0.background = .color("#3366CC") }
        #expect(light.pixelsWide == 1000 && light.pixelsHigh == 2 * (300 + 32))
        #expect(color(light, 500, 32) == [255, 255, 255])                          // title bar
        #expect(light.colorSpace.localizedName == NSColorSpace.sRGB.localizedName && color(light, 20, 600) == [0x33, 0x66, 0xCC])
        #expect(color(try picture(isDark: true) { $0.background = .automatic }, 20, 400) == [30, 30, 30])
        #expect(throws: PackError.pictureUnreadable("missing.png")) { try picture { $0.background = .picture("missing.png") } }
        #expect(throws: PackError.iconUnreadable("missing.icns")) { try picture { $0.volumeIcon = "missing.icns" } }
    }

    @Test func findsAndEjectsOnlyTheImageAnAppCameFrom() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = FileManager.default, app = folder.appending(path: "source/Tool.app"), other = folder.appending(path: "other/Tool.app")
        for copy in [app, other] {
            try files.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.moveItem(at: try makeApp("Tool"), to: copy)               // the noise makes them two builds
        }
        #expect(await InstallerImage.find(for: app) == nil)                      // not signed
        for copy in [app, other] {
            try files.removeItem(at: copy.appending(path: "Contents/link"))
            try files.createDirectory(at: copy.appending(path: "Contents/Resources"), withIntermediateDirectories: true)
            try files.moveItem(at: copy.appending(path: "Contents/noise"), to: copy.appending(path: "Contents/Resources/noise"))
            try await quiet.run("/usr/bin/codesign", ["--sign", "-", copy.path])
        }
        let image = folder.appending(path: "Tool.dmg"), disk = folder.appending(path: "disk"), installed = folder.appending(path: "Tool.app")
        try await quiet.run("/usr/bin/hdiutil", ["create", "-srcfolder", app.path, "-fs", "HFS+", image.path])
        try files.copyItem(at: app, to: installed)
        #expect(await InstallerImage.find(for: installed) == nil)                // not mounted

        try await quiet.run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-mountpoint", disk.path, image.path])
        #expect(await InstallerImage.find(for: other) == nil)
        let found = await InstallerImage.find(for: installed)
        #expect(found?.file.resolvingSymlinksInPath() == image.resolvingSymlinksInPath())
        if let found { try await found.eject() } else { try await quiet.run("/usr/bin/hdiutil", ["detach", disk.path]) }
        #expect(await InstallerImage.find(for: installed) == nil)
        #expect(files.fileExists(atPath: image.path))
        try await found?.eject()                                                 // already gone, nothing happens
    }

    @Test func givesTheVolumeAnIcon() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try makeApp("Tool"), disk = folder.appending(path: "disk")
        func icon(_ path: String?) throws -> Data {
            var project = Project(); project.volumeIcon = path
            return try VolumeIcon.data(for: project, app: AppInfo(url: app), base: folder)
        }
        func sizes(_ icon: Data) throws -> [Int] {
            let source = try #require(CGImageSourceCreateWithData(icon as CFData, nil))
            return (0..<CGImageSourceGetCount(source)).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil)?.width }.sorted()
        }
        #expect(try sizes(icon(nil)) == [16, 32, 128, 256, 512])                               // no icon of its own: the one macOS shows
        let context = try #require(CGContext(data: nil, width: 300, height: 150, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.fill(CGRect(x: 0, y: 0, width: 300, height: 150))
        let png = NSBitmapImageRep(cgImage: try #require(context.makeImage())).representation(using: .png, properties: [:])
        try #require(png).write(to: folder.appending(path: "wide.png"))
        let drawn = try icon("wide.png")
        #expect(try sizes(drawn) == [16, 32, 128, 256])
        try drawn.write(to: folder.appending(path: "own.icns"))
        #expect(try icon("own.icns") == drawn)                                                 // taken as it is
        try Data("no picture".utf8).write(to: folder.appending(path: "bad.png"))
        #expect(throws: PackError.iconUnreadable("bad.png")) { try icon("bad.png") }

        let image = try await packer(app) { $0.volumeIcon = "wide.png" }.pack { _ in }
        try await quiet.run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-mountpoint", disk.path, image.path])
        var info = [UInt8](repeating: 0, count: 32)
        #expect(getxattr(disk.path, "com.apple.FinderInfo", &info, 32, 0, 0) == 32 && info[8] & 0x04 != 0)
        #expect(try Data(contentsOf: disk.appending(path: ".VolumeIcon.icns")) == drawn)
        try await quiet.run("/usr/bin/hdiutil", ["detach", disk.path])
    }

    @Test func neverReplacesUnasked() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try makeApp("Tool"), image = folder.appending(path: "Tool-1.2.dmg")
        try Data("old".utf8).write(to: image)
        await #expect(throws: PackError.outputExists("Tool-1.2.dmg")) { try await packer(app).pack { _ in } }
        #expect(try Data(contentsOf: image) == Data("old".utf8))
        var second = packer(app); second.overwrite = true
        _ = try await second.pack { _ in }
        #expect(try Data(contentsOf: image).count > 1 << 20)
    }

    @Test func noticesAFullDisk() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let small = folder.appending(path: "small.dmg"), disk = folder.appending(path: "small")
        try await quiet.run("/usr/bin/hdiutil", ["create", "-size", "6m", "-fs", "HFS+", "-volname", "Small", small.path])
        try await quiet.run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-mountpoint", disk.path, small.path])
        let app = try makeApp("Tool", megabytes: 9)
        // Known before the work starts …
        var first = packer(app); first.temporaryFolder = disk
        await #expect { try await first.pack { _ in } } throws: { if case PackError.diskFull(_?) = $0 { true } else { false } }
        // … and only at the end, when the image does not fit.
        let second = packer(app) { $0.output = "small/{name}.dmg" }
        await #expect(throws: PackError.diskFull(needed: nil)) { try await second.pack { _ in } }
        #expect(!FileManager.default.fileExists(atPath: disk.appending(path: "Tool.dmg").path))
        #expect(try await nothingIsLeft())
        // A tool that runs out of space itself.
        await #expect(throws: PackError.diskFull(needed: nil)) { try await quiet.run("/usr/bin/ditto", [app.path, disk.appending(path: "Tool.app").path]) }
        try FileManager.default.removeItem(at: disk.appending(path: "Tool.app"))
        await #expect(throws: PackError.diskFull(needed: nil)) {                    // answers in the language of the Mac
            try await quiet.run("/usr/bin/hdiutil", ["create", "-verbose", "-srcfolder", app.path, "-fs", "HFS+", "-format", "UDRW", disk.appending(path: "x.dmg").path])
        }
        let draft = folder.appending(path: "draft.dmg")
        try await quiet.run("/usr/bin/hdiutil", ["create", "-srcfolder", app.path, "-fs", "HFS+", "-format", "UDRW", draft.path])
        await #expect(throws: PackError.diskFull(needed: nil)) {
            try await quiet.run("/usr/bin/hdiutil", ["convert", "-verbose", draft.path, "-format", "ULMO", "-o", disk.appending(path: "y.dmg").path])
        }
        try await quiet.run("/usr/bin/hdiutil", ["detach", "-force", disk.path])
    }

    @Test(arguments: [Packer.Step.copy, .layout, .compress, .check], [20, 250, 700])
    func cleansUpWhenCancelled(at step: Packer.Step, after delay: Int) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let packer = packer(try makeApp("Tool", megabytes: 12))
        let (steps, reached) = AsyncStream<Void>.makeStream()
        let task = Task { try await packer.pack { if case .step(step) = $0 { reached.yield() } } }
        for await _ in steps { break }
        try await Task.sleep(for: .milliseconds(delay))                              // in the middle of a tool
        task.cancel()
        // On a fast Mac it may be done before.
        guard case .failure(let error) = await task.result else { return }
        #expect(error is CancellationError)
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "Tool-1.2.dmg").path))
        #expect(try await nothingIsLeft())
    }

    @Test func explainsWhatIsMissing() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try makeApp("Tool")
        await #expect(throws: PackError.noApp) { try await packer(app) { $0.app = "" }.pack { _ in } }
        await #expect(throws: PackError.appMissing(folder.appending(path: "Gone.app").path)) { try await packer(app) { $0.app = "Gone.app" }.pack { _ in } }
        await #expect(throws: PackError.appHidden(".Tool.app")) { try await packer(try makeApp(".Tool")) .pack { _ in } }
        await #expect(throws: PackError.badName) { try await packer(app) { $0.volumeName = String(repeating: "é", count: 180) }.pack { _ in } }
        await #expect(throws: PackError.identityMissing("Nobody")) { try await packer(app) { $0.signingIdentity = "Nobody" }.pack { _ in } }
        await #expect(throws: PackError.notaryNeedsSignature) { try await packer(app) { $0.notaryProfile = "x" }.pack { _ in } }
        await #expect(throws: PackError.outputNotWritable(folder.appending(path: "none").path)) { try await packer(app) { $0.output = "none/a.dmg" }.pack { _ in } }
    }

    @Test func noticesChangedApps() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try makeApp("Tool"), copy = folder.appending(path: "copy.app"), files = FileManager.default
        try files.copyItem(at: app, to: copy)
        #expect(Packer.isSame(app, copy))
        try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: copy.appending(path: "Contents/MacOS/tool").path)
        #expect(!Packer.isSame(app, copy))
        try files.removeItem(at: copy); try files.copyItem(at: app, to: copy)
        #expect(setxattr(copy.appending(path: "Contents/noise").path, "com.apple.cs.CodeSignature", "x", 1, 0, 0) == 0)
        #expect(!Packer.isSame(app, copy))
    }

    @Test func protectsWhatIsAlreadyThere() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try makeApp("Tool"), files = FileManager.default
        try files.createDirectory(at: folder.appending(path: "folder.dmg/precious"), withIntermediateDirectories: true)
        var onFolder = packer(app) { $0.output = "folder.dmg" }; onFolder.overwrite = true
        await #expect(throws: PackError.outputIsFolder("folder.dmg")) { try await onFolder.pack { _ in } }
        #expect(files.fileExists(atPath: folder.appending(path: "folder.dmg/precious").path))

        try files.createSymbolicLink(at: folder.appending(path: "way in"), withDestinationURL: app.appending(path: "Contents"))
        for output in ["Tool.app/Contents/x.dmg", "way in/x.dmg"] {
            await #expect(throws: PackError.outputInsideApp) { try await packer(app) { $0.output = output }.pack { _ in } }
        }
        // Somebody else saves a file with this name during the last step.
        let late = folder.appending(path: "Tool-1.2.dmg")
        await #expect(throws: PackError.outputExists("Tool-1.2.dmg")) {
            try await packer(app).pack { if case .step(.check) = $0 { try? Data("mine".utf8).write(to: late) } }
        }
        #expect(try Data(contentsOf: late) == Data("mine".utf8))
        #expect(try files.contentsOfDirectory(atPath: folder.path).allSatisfy { !$0.hasPrefix(".Packdrop") })
        #expect(try await nothingIsLeft())
    }
}
