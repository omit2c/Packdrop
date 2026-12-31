import SwiftUI

/// The page in the settings that says what Packdrop is, which version this is and where it comes from.
struct AboutPage: View {
    /// What the search finds on this page.
    static var names: [String] {
        [String(localized: "About"), String(localized: "Source Code"), String(localized: "Report a Problem"), String(localized: "License"), String(localized: "Acknowledgements")]
    }

    private static let repository = URL(string: "https://github.com/omit2c/Packdrop")!
    @State private var showsAcknowledgements = false

    var body: some View {
        Form {
            Section { header }
            Section("Open Source") {
                LinkRow(title: "Source Code", symbol: "chevron.left.forwardslash.chevron.right", detail: "github.com/omit2c/Packdrop", url: Self.repository)
                LinkRow(title: "Report a Problem", symbol: "ladybug", detail: "GitHub Issues", url: Self.repository.appending(path: "issues"))
                LinkRow(title: "License", symbol: "doc.text", detail: "MIT", url: Self.repository.appending(path: "blob/main/LICENSE"))
                LabeledContent {
                    Button("Show…") { showsAcknowledgements = true }.glass().accessibilityLabel("Acknowledgements")
                } label: { RowLabel(title: "Acknowledgements", symbol: "heart") }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $showsAcknowledgements) { Acknowledgements() }
    }

    private var header: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 112, height: 112).accessibilityHidden(true)
            Text(verbatim: "Packdrop").font(.title.bold()).accessibilityAddTraits(.isHeader).padding(.top, 6)
            // Can be selected, because a report of a problem needs it.
            Text("Version \(info("CFBundleShortVersionString")) (\(info("CFBundleVersion")))")
                .foregroundStyle(.secondary).monospacedDigit().textSelection(.enabled).padding(.top, 2)
            Text("Turns a finished Mac app into a good‑looking disk image.")
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }
        .frame(maxWidth: .infinity).padding(.top, 10).padding(.bottom, 14)
    }

    private func info(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }
}

/// Symbols differ in width. This keeps the names next to them in one line.
private struct RowLabel: View {
    let title: LocalizedStringKey, symbol: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
            Text(title)
        }
    }
}

/// A row that opens a web page. All of it can be clicked.
private struct LinkRow: View {
    let title: LocalizedStringKey, symbol: String, detail: String, url: URL
    @State private var isHovered = false

    var body: some View {
        Button { NSWorkspace.shared.open(url) } label: {
            HStack(spacing: 4) {
                RowLabel(title: title, symbol: symbol)
                Spacer()
                Group {
                    Text(verbatim: detail)
                    Image(systemName: "arrow.up.forward").imageScale(.small).accessibilityHidden(true)
                }
                .foregroundStyle(isHovered ? .primary : .secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).pointerStyle(.link).onHover { isHovered = $0 }
        .accessibilityAddTraits(.isLink).accessibilityRemoveTraits(.isButton)
    }
}

/// The same notices as in THIRD-PARTY.md.
private struct Acknowledgements: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Acknowledgements").font(.headline).accessibilityAddTraits(.isHeader).padding([.horizontal, .top], 20)
            Text("Packdrop follows the Finder file formats that two projects worked out, and updates itself with Sparkle.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 20).padding(.top, 4)
            Form {
                project("dmgbuild/ds_store", "Copyright (c) 2014 Alastair Houghton")
                project("dmgbuild/mac_alias", "Copyright (c) 2014 Alastair Houghton\nCopyright (c) 2022 Russell Keith-Magee")
                project("sparkle-project/Sparkle", "Copyright (c) 2006-2013 Andy Matuschak and others")
                Section("License of ds_store and mac_alias") { license(Self.license) }
                Section("License of Sparkle") { license(Self.sparkleLicense) }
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

    private func license(_ text: String) -> some View {
        Text(verbatim: text).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
    }

    private func project(_ path: String, _ copyright: String) -> some View {
        LabeledContent {
            Link("GitHub", destination: URL(string: "https://github.com/\(path)")!)
        } label: {
            Text(verbatim: (path as NSString).lastPathComponent)
            Text(verbatim: copyright)
        }
    }

    private static let sparkleLicense = Bundle.main.url(forResource: "Sparkle", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    private static let license = """
        Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
        """
}
