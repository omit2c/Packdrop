import Foundation
import PackdropKit

let help = """
Packs a Mac app into a disk image that people open to install it.

  packdrop build <file.packdrop|App.app> [options]   Pack the image and print its path
  packdrop check <file.packdrop|App.app> [options]   Find problems without packing, and print what would happen as JSON
  packdrop preview <file.packdrop|App.app> [picture.png] [options]
                                                     Save the Finder window as a picture without packing, and print its path
  packdrop init <App.app> [file.packdrop] [options]  Write a project file for the app and print its path
  packdrop certificates                              List the certificates that can sign, one per line: SHA-1, tab, name

  --app <path>              Pack this app instead of the one in the project (build, check and preview)
  --output <path>           Write the image here. May contain {name} and {version}
  --overwrite               Replace the image (build), picture (preview) or project file (init) that already exists
  --dark                    Show the window in dark mode (preview)
  --unsigned                Do not sign or notarize, whatever the project says
  --identity <name|SHA-1>   Sign with this certificate
  --notary-profile <name>   Notarize with this keychain profile (notarytool store-credentials)
  --verbose                 Show everything the tools say

Without a project file, the image is not signed and lands next to the app, or in Downloads if the app is installed.
Standard output only gets the result. Progress, warnings and errors go to standard error.
Exit codes: 0 done, 1 failed, 2 wrong arguments, 130 cancelled
"""

func say(_ text: String) { FileHandle.standardError.write(Data((text + "\n").utf8)) }
func wrongArguments(_ text: String) -> Never { say("packdrop: \(text)\nTry “packdrop --help”."); exit(2) }

enum Command: String { case build, check, preview, `init`, certificates }

var arguments = Array(CommandLine.arguments.dropFirst())
if arguments.isEmpty || arguments.contains("--help") || arguments.contains("-h") { print(help); exit(0) }
guard let command = Command(rawValue: arguments.removeFirst()) else { wrongArguments("The commands are build, check, preview, init and certificates.") }

let allowed: Set<String> = switch command {
case .build: ["--app", "--output", "--overwrite", "--unsigned", "--identity", "--notary-profile", "--verbose"]
case .check: ["--app", "--output", "--unsigned", "--identity", "--notary-profile", "--verbose"]
case .preview: ["--app", "--overwrite", "--dark"]
case .`init`: ["--output", "--overwrite", "--identity", "--notary-profile"]
case .certificates: []
}
var files: [String] = [], options: [String: String] = [:], flags = Set<String>()
while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    guard argument.hasPrefix("-") else { files.append(argument); continue }
    guard allowed.contains(argument) else { wrongArguments("“\(command.rawValue)” has no option \(argument).") }
    switch argument {
    case "--overwrite", "--unsigned", "--verbose", "--dark": flags.insert(argument)
    default:
        guard let value = arguments.first, !value.hasPrefix("--") else { wrongArguments("\(argument) needs a value.") }
        options[argument] = arguments.removeFirst()
    }
}
func isApp(_ path: String) -> Bool { URL(filePath: path).pathExtension.lowercased() == "app" }
switch command {
case .build, .check:
    guard !files.isEmpty else { wrongArguments("Which project file or app?") }
    guard files.count == 1 else { wrongArguments("Only one project file or app at a time.") }
case .preview:
    guard !files.isEmpty else { wrongArguments("Which project file or app?") }
    guard files.count <= 2 else { wrongArguments("Only one project file or app and one picture at a time.") }
    if files.count == 2, URL(filePath: files[1]).pathExtension.lowercased() != "png" { wrongArguments("The name of the picture has to end in .png.") }
case .`init`:
    guard let app = files.first else { wrongArguments("Which app?") }
    guard isApp(app) else { wrongArguments("The first argument has to be an app.") }
    guard files.count <= 2 else { wrongArguments("Only one app and one project file at a time.") }
    if files.count == 2, URL(filePath: files[1]).pathExtension.lowercased() != "packdrop" { wrongArguments("The name of the project file has to end in .packdrop.") }
case .certificates:
    guard files.isEmpty else { wrongArguments("“certificates” takes no arguments.") }
}
if let first = files.first, isApp(first), options["--app"] != nil { wrongArguments("--app only goes with a project file.") }
if flags.contains("--unsigned"), options["--identity"] != nil || options["--notary-profile"] != nil { wrongArguments("--unsigned does not go with --identity or --notary-profile.") }

/// Collects the log, to print it after an error.
final class Log: @unchecked Sendable {
    private let lock = NSLock(); private var lines: [String] = []
    func add(_ line: String) { lock.withLock { lines.append(line) } }
    var text: String { lock.withLock { lines.joined(separator: "\n") } }
}

let here = URL(filePath: FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)

/// The project as the file and the options say. Paths on the command line start here, paths in the file start at the file.
func packer(for file: String, options: [String: String], flags: Set<String>) throws -> Packer {
    var project: Project, base = here
    if isApp(file) {
        project = Project()
        try project.takeApp(at: Project.resolve(file, base: here), base: base)
    } else {
        project = try Project(contentsOf: URL(filePath: file))
        base = URL(filePath: file).absoluteURL.deletingLastPathComponent()
    }
    if let app = options["--app"] { project.app = Project.resolve(app, base: here).path }
    if let output = options["--output"] { project.output = Project.resolve(output, base: here).path }
    if let name = options["--identity"] { project.signingIdentity = name }
    if let profile = options["--notary-profile"] { project.notaryProfile = profile }
    if flags.contains("--unsigned") { project.signingIdentity = nil; project.notaryProfile = nil }
    return Packer(project: project, base: base, overwrite: flags.contains("--overwrite"))
}

/// Writes a project file with relative paths, so it can move to another Mac together with the app.
func createProject(for app: String, file: String?, options: [String: String], overwrite: Bool) throws -> URL {
    let app = Project.resolve(app, base: here)
    let file = file.map { Project.resolve($0, base: here) } ?? here.appending(path: app.deletingPathExtension().lastPathComponent + ".packdrop").standardizedFileURL
    let base = file.deletingLastPathComponent()
    var project = Project()
    try project.takeApp(at: app, base: base)
    if let output = options["--output"].map({ Project.resolve($0, base: here) }) {
        // The folder by itself, because macOS writes /tmp and /private/tmp the same way only for what exists.
        project.output = output.lastPathComponent
        project.outputFolder = Project.relative(output.deletingLastPathComponent(), to: base)
    }
    project.signingIdentity = options["--identity"]
    project.notaryProfile = options["--notary-profile"]
    try write(project.json(), to: file, overwrite: overwrite)
    return file
}

func write(_ data: Data, to file: URL, overwrite: Bool) throws {
    do { try data.write(to: file, options: overwrite ? .atomic : .withoutOverwriting) }
    catch CocoaError.fileWriteFileExists { throw PackError.outputExists(file.lastPathComponent) }
    catch { throw PackError.outputNotWritable(file.deletingLastPathComponent().path) }
}

let log = Log(), chosen = flags, values = options, inputs = files
let work = Task {
    let collect: @Sendable (String) -> Void = { line in
        if chosen.contains("--verbose") { say("  " + line.replacingOccurrences(of: "\n", with: "\n  ")) } else { log.add(line) }
    }
    do {
        switch command {
        case .build:
            let packer = try packer(for: inputs[0], options: values, flags: chosen)
            for warning in packer.warnings() { say("Warning: " + warning) }
            let image = try await packer.pack { event in
                switch event {
                case .step(let step): say("• \(step.title)")
                case .log(let line): collect(line)
                }
            }
            print(image.path)
        case .check:
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            print(String(decoding: try encoder.encode(await packer(for: inputs[0], options: values, flags: chosen).check(log: collect)), as: UTF8.self))
        case .preview:
            let packer = try packer(for: inputs[0], options: values, flags: chosen)
            for warning in packer.warnings() { say("Warning: " + warning) }
            // Without a name, in the temporary folder, so nothing is left lying around in the project.
            let file = inputs.dropFirst().first.map { Project.resolve($0, base: here) }
                ?? FileManager.default.temporaryDirectory.appending(path: "Packdrop-preview-\(UUID().uuidString.prefix(8)).png")
            try write(packer.previewPicture(isDark: chosen.contains("--dark")), to: file, overwrite: chosen.contains("--overwrite"))
            print(file.path)
        case .`init`:
            print(try createProject(for: inputs[0], file: inputs.dropFirst().first, options: values, overwrite: chosen.contains("--overwrite")).path)
        case .certificates:
            for identity in try await Identity.all() { print("\(identity.id)\t\(identity.name)") }
        }
        exit(0)
    } catch is CancellationError {
        say("Cancelled."); exit(130)
    } catch {
        if !log.text.isEmpty { say("\n" + log.text + "\n") }
        say("Error: \((error as? LocalizedError)?.errorDescription ?? "\(error)")")
        switch error as? PackError {
        case .outputExists: say("Use --overwrite to replace it.")
        case .identityMissing, .identityAmbiguous: say("“packdrop certificates” lists the certificates. Use the SHA-1 if a name exists twice.")
        default: break
        }
        exit(1)
    }
}

// Ctrl-C and the stop button of a CI job: eject and clean up first.
let signals = [SIGINT, SIGTERM].map { number in
    signal(number, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
    source.setEventHandler { work.cancel() }
    source.resume()
    return source
}
withExtendedLifetime(signals) { dispatchMain() }
