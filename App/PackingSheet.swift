import PackdropKit
import SwiftUI

/// One run of the packer, from Create to the finished image.
@MainActor @Observable final class PackingJob: Identifiable {
    enum State: Equatable { case working, cancelling, cancelled, failed(PackError), done(URL) }

    static private(set) var running: [PackingJob] = []

    let name: String
    let steps: [Packer.Step]
    private(set) var current = Packer.Step.prepare
    private(set) var state = State.working
    private(set) var log = ""
    @ObservationIgnored private var task: Task<Void, Never>?

    init(_ packer: Packer, name: String) {
        self.name = name
        steps = Packer.steps(for: packer.project)
        PackingJob.running.append(self)
        let (events, sink) = AsyncStream<Packer.Event>.makeStream()
        task = Task {
            // Events and result go through one stream, so the log is complete when the result shows.
            async let result: Result<URL, Error> = {
                defer { sink.finish() }
                do { return .success(try await packer.pack { sink.yield($0) }) } catch { return .failure(error) }
            }()
            for await event in events {
                switch event {
                case .step(let step): current = step; log += "\n" + step.title + "\n"
                case .log(let line): log += line + "\n"
                }
            }
            switch await result {
            case .success(let url): state = .done(url)
            case .failure(let error as PackError): state = .failed(error)
            case .failure: state = .cancelled
            }
            PackingJob.running.removeAll { $0 === self }
        }
    }

    func cancel() {
        guard state == .working else { return }
        state = .cancelling
        task?.cancel()
    }

    func cancelAndWait() async { cancel(); await task?.value }
}

struct PackingSheet: View {
    let job: PackingJob
    @Environment(\.dismiss) private var dismiss
    @State private var showsLog = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            VStack(alignment: .leading, spacing: 9) { ForEach(job.steps, id: \.self, content: row) }
            if showsLog { logView }
            HStack {
                Button(showsLog ? "Hide Log" : "Show Log") { showsLog.toggle() }.glass()
                Spacer()
                buttons
            }
        }
        .padding(24)
        .frame(width: showsLog ? 640 : 460)
        .interactiveDismissDisabled(job.state == .working || job.state == .cancelling)
        .onChange(of: job.state) { _, state in
            switch state {
            case .cancelled: dismiss()
            case .done: AccessibilityNotification.Announcement(String(localized: "“\(job.name)” is ready.")).post()
            case .failed(let error): AccessibilityNotification.Announcement(String(localized: error.message)).post()
            default: break
            }
        }
    }

    @ViewBuilder private var header: some View {
        switch job.state {
        case .working: title(Text("Creating “\(job.name)”"))
        case .cancelling, .cancelled: title(Text("Cancelling and cleaning up …"))
        case .done: title(Text("“\(job.name)” is ready."))
        case .failed(let error):
            title(Text("The image was not created."))
            Text(error.message).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }

    private func title(_ text: Text) -> some View { text.font(.headline).accessibilityAddTraits(.isHeader) }

    private func row(_ step: Packer.Step) -> some View {
        let isCurrent = step == job.current, index = job.steps.firstIndex(of: step)!, reached = job.steps.firstIndex(of: job.current)!
        var isDone = index < reached, hasFailed = false
        if case .done = job.state { isDone = true }
        if case .failed = job.state { hasFailed = isCurrent }
        return HStack(spacing: 10) {
            Group {
                if isDone { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                else if hasFailed { Image(systemName: "xmark.octagon.fill").foregroundStyle(.red) }
                else if isCurrent { ProgressView().controlSize(.small) }
                else { Image(systemName: "circle").foregroundStyle(.tertiary) }
            }
            .frame(width: 18, height: 18)
            Text(step.titleResource).foregroundStyle(isDone || isCurrent ? .primary : .secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(step.titleResource))
        .accessibilityValue(isDone ? Text("Done") : hasFailed ? Text("Failed") : isCurrent ? Text("In progress") : Text("Waiting"))
    }

    private var logView: some View {
        ScrollView {
            Text(verbatim: job.log).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(10)
        }
        .defaultScrollAnchor(.bottom)
        .frame(height: 220).background(.quinary, in: .rect(cornerRadius: 10))
        .overlay(alignment: .topTrailing) {
            Button("Copy") {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(job.log, forType: .string)
            }.glass().controlSize(.small).padding(8)
        }
    }

    @ViewBuilder private var buttons: some View {
        switch job.state {
        case .working, .cancelling, .cancelled:
            Button("Cancel", role: .cancel) { job.cancel() }.glass().keyboardShortcut(.cancelAction).disabled(job.state != .working)
        case .failed:
            Button("Close") { dismiss() }.keyboardShortcut(.defaultAction).prominent()
        case .done(let url):
            Button("Close") { dismiss() }.glass().keyboardShortcut(.cancelAction)
            Button("Open") { NSWorkspace.shared.open(url) }.glass()
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }.prominent().keyboardShortcut(.defaultAction)
        }
    }
}
