import Foundation

extension Packer.Step {
    public var title: String { String(localized: titleResource) }
    public var titleResource: LocalizedStringResource {
        switch self {
        case .prepare: "Check settings"
        case .copy: "Copy the app"
        case .layout: "Arrange the window"
        case .compress: "Compress"
        case .sign: "Sign"
        case .notarize: "Notarize (this can take a few minutes)"
        case .check: "Check the finished image"
        }
    }
}

/// Packs an app into a disk image.
public struct Packer: Sendable {
    public enum Step: String, CaseIterable, Sendable { case prepare, copy, layout, compress, sign, notarize, check }
    public enum Event: Sendable { case step(Step), log(String) }

    public var project: Project
    /// The folder that paths in the project start from.
    public var base: URL
    /// Replace an image that is already there. Ask first.
    public var overwrite = false
    /// Picks the certificate directly if its name is not unique.
    public var identity: Identity?
    var temporaryFolder = FileManager.default.temporaryDirectory

    public init(project: Project, base: URL, overwrite: Bool = false, identity: Identity? = nil) {
        self.project = project; self.base = base; self.overwrite = overwrite; self.identity = identity
    }

    /// Steps this project goes through.
    public static func steps(for project: Project) -> [Step] {
        Step.allCases.filter {
            switch $0 {
            case .sign: project.signingIdentity != nil
            case .notarize: project.notaryProfile != nil
            default: true
            }
        }
    }

    public func appInfo() throws -> AppInfo {
        guard !project.app.isEmpty else { throw PackError.noApp }
        return try AppInfo(url: Project.resolve(project.app, base: base))
    }

    public func outputURL(for app: AppInfo) throws -> URL {
        var path = Project.fill(project.output, name: app.name, version: app.version)
        let name = (path as NSString).lastPathComponent
        guard !name.isEmpty, name != ".dmg", !path.hasSuffix("/") else { throw PackError.badName }
        if !name.lowercased().hasSuffix(".dmg") { path += ".dmg" }
        return Project.resolve(path, base: base)
    }

    /// Returns the finished image. The app is never changed, and nothing stays behind after an error or when cancelled.
    public func pack(report: @escaping @Sendable (Event) -> Void) async throws -> URL {
        let runner = ToolRunner { report(.log($0)) }
        // Without symbolic links, because hdiutil prints real paths.
        let work = temporaryFolder.resolvingSymlinksInPath().appending(path: "Packdrop-\(UUID().uuidString)")
        let result: Result<URL, Error>
        do { result = .success(try await pack(in: work, runner: runner, report: report)) }
        catch { result = .failure(error) }
        // A new task, because a cancelled one could not run the tools that clean up.
        let isCancelled = Task.isCancelled
        await Task { await Packer.cleanUp(work, afterCancelling: isCancelled, runner: runner) }.value

        switch result {
        case .success(let image): return image
        case .failure(let error):
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            if let detail = (error as? PackError)?.detail { report(.log(detail)) }
            throw plain(error, report: report)
        }
    }

    /// What `check()` found out.
    public struct Report: Encodable, Sendable {
        public let app: String, name: String, version: String
        /// Where the image will be.
        public let image: String
        public let imageExists: Bool
        public let steps: [String], warnings: [String]
    }

    /// Finds the same problems as `pack` does before it starts, and creates nothing. An image that already exists is no problem here.
    public func check(log: @escaping @Sendable (String) -> Void) async throws -> Report {
        var packer = self
        packer.overwrite = true
        do {
            let ready = try await packer.prepare(runner: ToolRunner(log: log))
            return Report(app: ready.app.url.path, name: ready.app.name, version: ready.app.version, image: ready.output.path,
                          imageExists: FileManager.default.fileExists(atPath: ready.output.path),
                          steps: Packer.steps(for: project).map(\.rawValue), warnings: Packer.warnings(ready.picture))
        } catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            throw plain(error) { if case .log(let line) = $0 { log(line) } }
        }
    }

    /// What is allowed but probably not wanted. Empty if the project has errors, because `pack` reports those.
    public func warnings() -> [String] {
        guard let app = try? appInfo(), let picture = try? BackgroundPicture(project: project, base: base, appFileName: app.fileName) else { return [] }
        return Packer.warnings(picture)
    }

    private static func warnings(_ picture: BackgroundPicture) -> [String] {
        picture.namesAreReadable() ? [] : ["The names below the icons are hard to read on this background. Set \"namePlates\" to true, or use a lighter background."]
    }

    private struct Ready { let app: AppInfo, output: URL, volume: String, picture: BackgroundPicture, icon: Data, certificate: Identity? }

    /// Everything that can be known before the work starts.
    private func prepare(runner: ToolRunner) async throws -> Ready {
        let files = FileManager.default
        try project.validate()
        let app = try appInfo(), output = try outputURL(for: app)
        let volume = Project.fileSafe(Project.fill(project.volumeName, name: app.name, version: app.version)).trimmingCharacters(in: .whitespaces)
        guard !volume.isEmpty, volume.decomposedStringWithCanonicalMapping.utf16.count <= 255 else { throw PackError.badName }
        var isFolder: ObjCBool = false
        if files.fileExists(atPath: output.path, isDirectory: &isFolder) {
            guard !isFolder.boolValue else { throw PackError.outputIsFolder(output.lastPathComponent) }
            guard overwrite else { throw PackError.outputExists(output.lastPathComponent) }
        }
        let folder = output.deletingLastPathComponent().resolvingSymlinksInPath()
        guard !(folder.path + "/").hasPrefix(app.url.resolvingSymlinksInPath().path + "/") else { throw PackError.outputInsideApp }
        guard files.isWritableFile(atPath: folder.path) else { throw PackError.outputNotWritable(folder.path) }
        let picture = try BackgroundPicture(project: project, base: base, appFileName: app.fileName)
        let icon = try VolumeIcon.data(for: project, app: app, base: base)
        // The copy, the draft and the finished image, each as large as the app at worst.
        let needed = app.size() * 3 + 20_000_000
        if let free = Packer.freeSpace(temporaryFolder), free < needed { throw PackError.diskFull(needed: needed) }
        var certificate = identity
        if certificate == nil, let name = project.signingIdentity { certificate = try Identity.find(name, in: try await Identity.all()) }
        if project.signingIdentity == nil { certificate = nil }
        if let profile = project.notaryProfile {
            guard certificate?.isDeveloperID == true else { throw PackError.notaryNeedsSignature }
            try await Notary.checkApp(app.url, runner: runner)
            try await Notary.checkProfile(profile, runner: runner)
        }
        return Ready(app: app, output: output, volume: volume, picture: picture, icon: icon, certificate: certificate)
    }

    private func pack(in work: URL, runner: ToolRunner, report: @escaping @Sendable (Event) -> Void) async throws -> URL {
        let files = FileManager.default

        report(.step(.prepare))
        let ready = try await prepare(runner: runner)
        let app = ready.app, output = ready.output, volume = ready.volume, picture = ready.picture, certificate = ready.certificate
        let folder = output.deletingLastPathComponent().resolvingSymlinksInPath()

        report(.step(.copy))
        let content = work.appending(path: "content"), draft = work.appending(path: "draft.dmg"), disk = work.appending(path: "disk")
        for folder in [content, disk] { try files.createDirectory(at: folder, withIntermediateDirectories: true) }
        try await runner.run("/usr/bin/ditto", [app.url.path, content.appending(path: app.fileName).path])
        try files.createSymbolicLink(atPath: content.appending(path: "Applications").path, withDestinationPath: "/Applications")
        if picture.isNeeded {
            try files.createDirectory(at: content.appending(path: ".background"), withIntermediateDirectories: true)
            try await picture.write(to: content.appending(path: ".background/background.tiff"), workFolder: work, runner: runner)
        }
        try ready.icon.write(to: content.appending(path: VolumeIcon.fileName))
        try Data(count: 8196).write(to: content.appending(path: ".DS_Store"))          // keeps room for the layout
        try await runner.run("/usr/bin/hdiutil", ["create", "-verbose", "-srcfolder", content.path, "-volname", volume, "-fs", "HFS+", "-format", "UDRW", draft.path])
        try files.removeItem(at: content)

        report(.step(.layout))
        try await mount(draft, at: disk, readOnly: false, runner: runner)
        let alias = picture.isNeeded ? try AliasRecord.data(path: ".background/background.tiff", mountPoint: disk, volumeName: volume) : nil
        let layout = DSStore(records: try WindowLayout.records(for: project, appFileName: app.fileName, backgroundAlias: alias))
        try layout.data().write(to: disk.appending(path: ".DS_Store"))
        try VolumeIcon.activate(on: disk)
        try await Packer.unmount(disk, runner: runner)

        report(.step(.compress))
        let image = work.appending(path: "finished.dmg")
        try await runner.run("/usr/bin/hdiutil", ["convert", "-verbose", draft.path, "-format", "ULMO", "-o", image.path])
        try files.removeItem(at: draft)

        if let certificate {
            report(.step(.sign))
            do { try await runner.run("/usr/bin/codesign", ["--sign", certificate.id, "--timestamp", image.path]) }
            catch is ToolRunner.Failure { throw PackError.signingFailed }
        }
        if let profile = project.notaryProfile {
            report(.step(.notarize))
            try await Notary.notarize(image, profile: profile, runner: runner)
        }

        report(.step(.check))
        do { try await runner.run("/usr/bin/hdiutil", ["verify", image.path]) }
        catch is ToolRunner.Failure { throw PackError.imageDamaged }
        if certificate != nil {
            do { try await runner.run("/usr/bin/codesign", ["--verify", "--strict", image.path]) }
            catch is ToolRunner.Failure { throw PackError.signatureBroken }
        }
        try await mount(image, at: disk, readOnly: true, runner: runner)
        guard Packer.isSame(app.url, disk.appending(path: app.fileName)) else { throw PackError.appChanged }
        guard let saved = try? DSStore(data: Data(contentsOf: disk.appending(path: ".DS_Store"))),
              Set(saved.records) == Set(layout.records) else { throw PackError.layoutChanged }
        try await Packer.unmount(disk, runner: runner)

        try Task.checkCancellation()
        // Copied under another name first, so nobody ever sees half an image, and then renamed in one step.
        let part = folder.appending(path: ".\(work.lastPathComponent).dmg")
        defer { try? files.removeItem(at: part) }
        try files.moveItem(at: image, to: part)
        // RENAME_EXCL: fails if a file with this name has appeared while packing. rename() never replaces folders.
        guard renamex_np(part.path, output.path, overwrite ? 0 : UInt32(RENAME_EXCL)) == 0 else {
            throw errno == EEXIST ? PackError.outputExists(output.lastPathComponent) : PackError.outputNotWritable(folder.path)
        }
        return output
    }

    // MARK: Disks

    private func mount(_ image: URL, at folder: URL, readOnly: Bool, runner: ToolRunner) async throws {
        try await runner.run("/usr/bin/hdiutil", ["attach", readOnly ? "-readonly" : "-readwrite", "-nobrowse", "-noautoopen", "-mountpoint", folder.path, image.path], toTheEnd: true)
    }

    private static func unmount(_ folder: URL, runner: ToolRunner) async throws {
        // Spotlight and virus scanners like to look at new disks for a moment.
        for attempt in 1...5 {
            do { try await runner.run("/usr/bin/hdiutil", ["detach", folder.path] + (attempt > 3 ? ["-force"] : []), toTheEnd: true); return }
            catch let failure as ToolRunner.Failure {
                if attempt == 5 { throw failure }
                try await Task.sleep(for: .milliseconds(400 * attempt))
            }
        }
    }

    /// Ejects what was attached from our folder, and only that, then deletes the folder.
    private static func cleanUp(_ work: URL, afterCancelling: Bool, runner: ToolRunner) async {
        guard FileManager.default.fileExists(atPath: work.path) else { return }
        // "hdiutil create" mounts a disk itself. When it is stopped, that can still be on its way.
        if afterCancelling { try? await Task.sleep(for: .seconds(1)) }
        for device in await devices(from: work) {
            // Only until it works: the number of an ejected disk may belong to another one a moment later.
            for _ in 1...3 where await devices(from: work).contains(device) {
                if (try? await runner.run("/usr/bin/hdiutil", ["detach", device, "-force"])) != nil { break }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        guard await devices(from: work).isEmpty else { return runner.log("Could not eject the draft in \(work.path)") }
        do { try FileManager.default.removeItem(at: work) } catch { runner.log("Could not delete \(work.path): \(error.localizedDescription)") }
    }

    private static func devices(from work: URL) async -> [String] {
        await MountedImage.all().filter { $0.file.resolvingSymlinksInPath().path.hasPrefix(work.path + "/") }.map(\.device)
    }

    static func freeSpace(_ folder: URL) -> Int64? {
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        guard let plain = values?.volumeAvailableCapacity else { return nil }
        return max(Int64(plain), values?.volumeAvailableCapacityForImportantUsage ?? 0)   // the second one is 0 on some disks
    }

    // MARK: Checks

    /// Same files, same content, same permissions, same links, same extended attributes.
    static func isSame(_ first: URL, _ second: URL) -> Bool {
        let files = FileManager.default
        guard files.contentsEqual(atPath: first.path, andPath: second.path), let paths = files.enumerator(atPath: first.path) else { return false }
        func mode(_ path: String) -> NSNumber? { (try? files.attributesOfItem(atPath: path))?[.posixPermissions] as? NSNumber }
        func isSame(_ a: String, _ b: String) -> Bool { mode(a) == mode(b) && attributes(a) == attributes(b) }
        return isSame(first.path, second.path) && paths.allSatisfy { path in
            (path as? String).map { isSame(first.path + "/" + $0, second.path + "/" + $0) } ?? false
        }
    }

    /// Without the ones macOS keeps for itself, which differ from copy to copy.
    private static func attributes(_ path: String) -> [String: Data] {
        let own: Set = ["com.apple.provenance", "com.apple.quarantine", "com.apple.macl", "com.apple.lastuseddate#PS"]
        let length = listxattr(path, nil, 0, XATTR_NOFOLLOW)
        guard length > 0 else { return [:] }
        var names = [UInt8](repeating: 0, count: length)
        guard names.withUnsafeMutableBytes({ listxattr(path, $0.baseAddress, length, XATTR_NOFOLLOW) }) == length else { return [:] }
        return names.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }.filter { !own.contains($0) }.reduce(into: [:]) { result, name in
            var value = Data(count: max(0, getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW)))
            value.withUnsafeMutableBytes { _ = getxattr(path, name, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW) }
            result[name] = value
        }
    }

    /// Every error in words for people. What it was exactly is in the log.
    private func plain(_ error: Error, report: (Event) -> Void) -> PackError {
        if let error = error as? PackError { return error }
        if let failure = error as? ToolRunner.Failure { return .tool(failure.tool) }
        let error = error as NSError
        report(.log(ToolRunner.redact(String(describing: error))))
        let codes = [error] + error.underlyingErrors.map { $0 as NSError }
        if codes.contains(where: { $0.domain == NSCocoaErrorDomain && $0.code == NSFileWriteOutOfSpaceError || $0.domain == NSPOSIXErrorDomain && $0.code == Int(ENOSPC) }) {
            return .diskFull(needed: nil)
        }
        if codes.contains(where: { $0.domain == NSCocoaErrorDomain && [NSFileWriteNoPermissionError, NSFileWriteVolumeReadOnlyError].contains($0.code) }) {
            return .outputNotWritable(base.path)
        }
        return .tool("Packdrop")
    }
}
