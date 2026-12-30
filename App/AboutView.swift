import SwiftUI

struct AboutView: View {
    static let window = "about"
    @State private var showsAcknowledgements = false

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 128, height: 128).accessibilityHidden(true)
            Text(verbatim: "Packdrop").font(.title.bold()).accessibilityAddTraits(.isHeader).padding(.top, 8)
            // Can be selected, because a report of a problem needs it.
            Text("Version \(info("CFBundleShortVersionString")) (\(info("CFBundleVersion")))")
                .foregroundStyle(.secondary).monospacedDigit().textSelection(.enabled).padding(.top, 2)
            Text("Turns a finished Mac app into a good‑looking disk image.")
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            Button("Acknowledgements") { showsAcknowledgements = true }.glass().padding(.top, 22)
        }
        .padding(.horizontal, 36).padding(.bottom, 28)
        .frame(width: 320)
        .containerBackground(.windowBackground, for: .window)
        .windowMinimizeBehavior(.disabled)
        .sheet(isPresented: $showsAcknowledgements) { Acknowledgements() }
    }

    private func info(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }
}

/// The same notices as in THIRD-PARTY.md.
private struct Acknowledgements: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Acknowledgements").font(.headline).accessibilityAddTraits(.isHeader).padding([.horizontal, .top], 20)
            Text("Packdrop follows the Finder file formats that these projects worked out.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 20).padding(.top, 4)
            Form {
                project("ds_store", "Copyright (c) 2014 Alastair Houghton")
                project("mac_alias", "Copyright (c) 2014 Alastair Houghton\nCopyright (c) 2022 Russell Keith-Magee")
                Section("License of both projects") {
                    Text(verbatim: Self.license).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Done") { dismiss() }.prominent().keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 20).padding(.top, 8)
        }
        .frame(width: 460, height: 480)
        .onExitCommand { dismiss() }
    }

    private func project(_ name: String, _ copyright: String) -> some View {
        LabeledContent {
            Link("GitHub", destination: URL(string: "https://github.com/dmgbuild/\(name)")!)
        } label: {
            Text(verbatim: name)
            Text(verbatim: copyright)
        }
    }

    private static let license = """
        Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
        """
}
