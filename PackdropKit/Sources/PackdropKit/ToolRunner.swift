import Foundation

/// Runs Apple's command line tools, never through a shell. Everything they say goes into the log.
struct ToolRunner: Sendable {
    let log: @Sendable (String) -> Void

    struct Failure: Error { let tool: String, status: Int32, output: String }

    /// Stops the tool when the task is cancelled. `toTheEnd` is for tools that leave a mess when stopped halfway:
    /// then the cancelling takes effect after them.
    @discardableResult
    func run(_ tool: String, _ arguments: [String], toTheEnd: Bool = false) async throws -> String {
        try Task.checkCancellation()
        let name = URL(filePath: tool).lastPathComponent
        log("$ " + ToolRunner.redact(([name] + arguments).joined(separator: " ")))
        let job = Job(tool, arguments)
        let (status, output) = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async { continuation.resume(with: Result { try job.run() }) }
            }
        } onCancel: {
            if !toTheEnd { job.stop() }
        }
        let text = ToolRunner.redact(output.trimmingCharacters(in: .whitespacesAndNewlines))
        if !text.isEmpty { log(text) }
        try Task.checkCancellation()
        // ditto says so, but ends with status 0. hdiutil says it in the language of the Mac, but -verbose adds
        // the number of the error, and 28 is ENOSPC.
        if output.localizedCaseInsensitiveContains("no space left on device") || output.contains(/hdiutil: \w+: returning 28\b/) { throw PackError.diskFull(needed: nil) }
        guard status == 0 else {
            log("\(name) ended with status \(status)")
            throw Failure(tool: name, status: status, output: text)
        }
        return output
    }

    /// Team IDs are ten capital letters and digits. codesign and notarytool print them in these places.
    static func redact(_ text: String) -> String {
        text.replacing(/\(([A-Z0-9]{10})\)/, with: "(team ID)")
            .replacing(/((?i:team[ _]?id(?:entifier)?)"?\s*[:=]?\s*"?)[A-Z0-9]{10}\b/) { $0.output.1 + "(team ID)" }
    }

    /// A process that can be stopped from another thread, also before it has started.
    private final class Job: @unchecked Sendable {
        private let lock = NSLock(), process = Process(), pipe = Pipe()
        private var stopped = false

        init(_ tool: String, _ arguments: [String]) {
            process.executableURL = URL(filePath: tool)
            process.arguments = arguments
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = pipe; process.standardError = pipe
        }

        func run() throws -> (Int32, String) {
            try lock.withLock {
                guard !stopped else { throw CancellationError() }
                try process.run()
            }
            // Not until the end of the pipe: hdiutil starts a helper that keeps it open as long as the disk is there.
            var output = Data(), buffer = [UInt8](repeating: 0, count: 65536)
            var wait = pollfd(fd: pipe.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
            while true {
                let hasEnded = !process.isRunning
                if poll(&wait, 1, hasEnded ? 0 : 100) > 0 {
                    let count = read(wait.fd, &buffer, buffer.count)
                    if count > 0 { output.append(contentsOf: buffer[..<count]) } else if count == 0 { break }
                } else if hasEnded { break }
            }
            process.waitUntilExit()
            return (process.terminationStatus, String(decoding: output, as: UTF8.self))
        }

        func stop() {
            lock.withLock {
                stopped = true
                if process.isRunning { process.terminate() }
            }
        }
    }
}
