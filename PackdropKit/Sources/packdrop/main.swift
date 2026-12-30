import Foundation
import PackdropKit

let help = """
Packs a Mac app into a disk image, as described in a Packdrop project file.

  packdrop build <file.packdrop> [options]

  --app <path>              Pack this app instead of the one in the project
  --output <path>           Write the image here. May contain {name} and {version}
  --overwrite               Replace an image that already exists
  --unsigned                Do not sign or notarize, whatever the project says
  --identity <name|SHA-1>   Sign with this certificate
  --notary-profile <name>   Notarize with this keychain profile (notarytool store-credentials)
  --verbose                 Show everything the tools say

The path of the finished image is the only thing written to standard output.
Exit codes: 0 done, 1 failed, 2 wrong arguments, 130 cancelled
"""

func say(_ text: String) { FileHandle.standardError.write(Data((text + "\n").utf8)) }
func wrongArguments(_ text: String) -> Never { say("packdrop: \(text)\nTry “packdrop --help”."); exit(2) }

var arguments = Array(CommandLine.arguments.dropFirst())
if arguments.isEmpty || arguments.contains("--help") || arguments.contains("-h") { print(help); exit(0) }
guard arguments.removeFirst() == "build" else { wrongArguments("The only command is “build”.") }

var file: String?, options: [String: String] = [:], flags = Set<String>()
while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    switch argument {
    case "--overwrite", "--unsigned", "--verbose": flags.insert(argument)
    case "--app", "--output", "--identity", "--notary-profile":
        guard let value = arguments.first, !value.hasPrefix("--") else { wrongArguments("\(argument) needs a value.") }
        options[argument] = arguments.removeFirst()
    case _ where argument.hasPrefix("-"): wrongArguments("Unknown option \(argument)")
    default:
        guard file == nil else { wrongArguments("Only one project file at a time.") }
        file = argument
    }
}
guard let file else { wrongArguments("Which project file?") }
if flags.contains("--unsigned"), options["--identity"] != nil || options["--notary-profile"] != nil { wrongArguments("--unsigned does not go with --identity or --notary-profile.") }

/// Collects the log, to print it after an error.
final class Log: @unchecked Sendable {
    private let lock = NSLock(); private var lines: [String] = []
    func add(_ line: String) { lock.withLock { lines.append(line) } }
    var text: String { lock.withLock { lines.joined(separator: "\n") } }
}

let log = Log(), verbose = flags.contains("--verbose"), chosen = flags, values = options
let work = Task {
    do {
        let projectFile = URL(filePath: file), here = URL(filePath: FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)
        var project = try Project(contentsOf: projectFile)
        // Paths on the command line start here, paths in the file start at the file.
        if let app = values["--app"] { project.app = Project.resolve(app, base: here).path }
        if let output = values["--output"] { project.output = Project.resolve(output, base: here).path }
        if let name = values["--identity"] { project.signingIdentity = name }
        if let profile = values["--notary-profile"] { project.notaryProfile = profile }
        if chosen.contains("--unsigned") { project.signingIdentity = nil; project.notaryProfile = nil }

        let packer = Packer(project: project, base: projectFile.absoluteURL.deletingLastPathComponent(), overwrite: chosen.contains("--overwrite"))
        if let app = try? packer.appInfo(), let picture = try? BackgroundPicture(project: project, base: packer.base, appFileName: app.fileName), !picture.namesAreReadable() {
            say("Warning: The names below the icons are hard to read on this background. Set \"namePlates\" to true, or use a lighter background.")
        }
        let image = try await packer.pack { event in
            switch event {
            case .step(let step): say("• \(step.title)")
            case .log(let line): if verbose { say("  " + line.replacingOccurrences(of: "\n", with: "\n  ")) } else { log.add(line) }
            }
        }
        print(image.path)
        exit(0)
    } catch is CancellationError {
        say("Cancelled."); exit(130)
    } catch {
        if !log.text.isEmpty { say("\n" + log.text + "\n") }
        say("Error: \((error as? LocalizedError)?.errorDescription ?? "\(error)")")
        if case .outputExists? = error as? PackError { say("Use --overwrite to replace it.") }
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
