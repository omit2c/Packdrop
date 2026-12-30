import SwiftUI

struct OnboardingTiles: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 12) {
                FeatureTile(.arrange, height: 218)
                FeatureTile(.versions, height: 170)
            }
            VStack(spacing: 12) {
                FeatureTile(.background, height: 148)
                FeatureTile(.signing, height: 108)
                FeatureTile(.scripts, height: 120)
            }
        }
    }
}

private struct FeatureTile: View {
    enum Feature: Int, CaseIterable {
        case arrange, background, versions, signing, scripts

        var title: LocalizedStringKey {
            switch self {
            case .arrange: "Arrange it by hand"
            case .background: "Any background"
            case .versions: "The next version in one click"
            case .signing: "Signed for you"
            case .scripts: "Also for scripts"
            }
        }

        var description: LocalizedStringKey {
            switch self {
            case .arrange: "Drag the app and Applications folder into place in the Finder preview."
            case .background: "Choose a color, a picture, or the Finder default."
            case .versions: "Build a disk image for a new app version with the same project settings."
            case .signing: "Choose a certificate and Packdrop signs the disk image when it builds it."
            case .scripts: "Build a disk image from a saved project in Terminal."
            }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = 0
    @State private var replay = 0
    @State private var typed = 0

    let feature: Feature
    let height: CGFloat

    init(_ feature: Feature, height: CGFloat) {
        self.feature = feature
        self.height = height
    }

    private var step: Int { reduceMotion ? 3 : phase }
    private let accent = OnboardingInk.accent
    private let quiet = OnboardingInk.secondary
    private let panel = Color(red: 8 / 255, green: 26 / 255, blue: 29 / 255)
    private let command = "packdrop build Glider.packdrop"
    private let nextImage = "Glider-1.3.dmg"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            picture
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
            Text(feature.title)
                .font(.system(size: 13, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 13)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height)
        .background(OnboardingInk.surface, in: .rect(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14).strokeBorder(quiet.opacity(0.17))
        }
        .contentShape(.rect(cornerRadius: 14))
        .onHover { hovering in
            if hovering, !reduceMotion { replay += 1 }
        }
        .task(id: reduceMotion ? -1 : replay) { await play() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(feature.title))
        .accessibilityValue(Text(feature.description))
        .accessibilitySortPriority(Double(Feature.allCases.count - feature.rawValue))
    }

    @ViewBuilder private var picture: some View {
        switch feature {
        case .arrange:
            MiniFinder(background: .color, height: 125, iconSize: 41, phase: step)
        case .background:
            MiniFinder(background: step == 0 ? .color : step == 1 ? .picture : .finder,
                       height: 63, iconSize: 26, phase: 3)
        case .versions: versions
        case .signing: signing
        case .scripts: terminal
        }
    }

    private func play() async {
        guard !reduceMotion else { return }
        (phase, typed) = (0, 0)
        do {
            if replay == 0 { try await Task.sleep(for: .milliseconds(150 + feature.rawValue * 120)) }
            for next in 1...3 {
                try Task.checkCancellation()
                withAnimation(.easeOut(duration: 0.28)) { phase = next }
                if feature == .scripts, next == 1 {
                    for count in 1...command.count {
                        try await Task.sleep(for: .milliseconds(29))
                        typed = count
                    }
                } else if next < 3 {
                    try await Task.sleep(for: .milliseconds(next == 1 ? 570 : 470))
                }
            }
        } catch { return }
    }

    private var versions: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "doc.text")
                Text(verbatim: "Glider.packdrop")
                Spacer(minLength: 0)
                Image(systemName: "arrow.clockwise")
                    .foregroundStyle(step == 1 ? accent : quiet)
                    .rotationEffect(.degrees(step > 0 ? 360 : 0))
            }
            .foregroundStyle(quiet)
            .padding(.horizontal, 10)
            .frame(height: 27)
            .background(quiet.opacity(0.07))

            HStack(spacing: 8) {
                Image(systemName: "externaldrive")
                    .font(.system(size: 15))
                    .foregroundStyle(quiet)
                ZStack(alignment: .leading) {
                    Text(verbatim: "Glider-1.2.dmg")
                        .opacity(step < 2 ? 1 : 0)
                        .offset(y: step < 2 ? 0 : -9)
                    Text(verbatim: nextImage)
                        .foregroundStyle(accent)
                        .opacity(step >= 2 ? 1 : 0)
                        .offset(y: step >= 2 ? 0 : 9)
                }
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 35)
            Divider().overlay(quiet.opacity(0.08))
            Label { Text(verbatim: "{name}-{version}.dmg") } icon: {
                Image(systemName: "slider.horizontal.3")
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(quiet)
            .padding(.horizontal, 10)
            .frame(height: 25)
        }
        .font(.system(size: 10, weight: .medium))
        .background(panel, in: .rect(cornerRadius: 8))
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(quiet.opacity(0.18)) }
    }

    private var signing: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "person.text.rectangle")
                    .font(.system(size: 13))
                ZStack(alignment: .leading) {
                    Text("Certificate").opacity(step < 1 ? 1 : 0)
                    Text("Developer ID").opacity(step >= 1 ? 1 : 0)
                }
                .font(.system(size: 11, weight: .medium))
                Spacer(minLength: 0)
                Image(systemName: step >= 1 ? "checkmark" : "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(step == 1 ? accent : quiet)
            .padding(.horizontal, 9)
            .frame(height: 32)
            .background(panel, in: .rect(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6).strokeBorder(
                    step == 1 ? accent.opacity(0.6) : quiet.opacity(0.2)
                )
            }
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 22))
                .foregroundStyle(accent)
                .opacity(step == 3 ? 1 : 0)
                .scaleEffect(step == 3 ? 1 : 0.85)
                .frame(width: 24)
        }
    }

    private var terminal: some View {
        let input = reduceMotion ? command : String(command.prefix(typed))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "terminal")
                Text("Terminal")
                Spacer()
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(quiet)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(quiet.opacity(0.07))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 3) {
                    Text(verbatim: "$").foregroundStyle(quiet)
                        .frame(width: 9, alignment: .leading)
                    Text(verbatim: input)
                        .tracking(-0.15)
                        .foregroundStyle(.white.opacity(0.92))
                    if step < 2 {
                        Rectangle().fill(accent).frame(width: 1, height: 11)
                    }
                }
                HStack(spacing: 3) {
                    Image(systemName: "checkmark").foregroundStyle(accent)
                        .frame(width: 9, alignment: .leading)
                    Text(verbatim: nextImage).foregroundStyle(quiet)
                }
                .opacity(step == 3 ? 1 : 0)
            }
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 7)
        }
        .background(panel, in: .rect(cornerRadius: 8))
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(quiet.opacity(0.18)) }
    }
}

private struct MiniFinder: View {
    enum Background {
        case color, picture, finder
    }

    let background: Background
    let height: CGFloat
    let iconSize: CGFloat
    let phase: Int

    private let finderGray = Color(white: 0.118)

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(verbatim: "Glider").font(.system(size: 10, weight: .semibold))
                HStack(spacing: 4) {
                    Circle().fill(Color(white: 0.53))
                    Circle().fill(Color(white: 0.43))
                    Circle().fill(Color(white: 0.36))
                }
                .frame(width: 25, height: 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 8)
            }
            .frame(height: 21)
            .background(finderGray)
            GeometryReader { area in
                let center = area.size.height * 0.48
                let width = area.size.width
                let guide = phase == 2

                ZStack {
                    Color(red: 227 / 255, green: 238 / 255, blue: 240 / 255)
                    landscape.opacity(background == .picture ? 1 : 0)
                    finderGray.opacity(background == .finder ? 1 : 0)
                    Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
                        .frame(maxHeight: .infinity, alignment: .top)
                    Path { line in
                        line.move(to: CGPoint(x: 12, y: center))
                        line.addLine(to: CGPoint(x: width - 12, y: center))
                    }
                    .stroke(OnboardingInk.accent, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .opacity(guide ? 1 : 0)
                    Image(systemName: "arrow.right")
                        .font(.system(size: iconSize * 0.57, weight: .light))
                        .foregroundStyle(background == .color ? .black.opacity(0.55) : .white.opacity(0.8))
                        .position(x: width * 0.5, y: center)
                        .opacity(phase == 3 ? 1 : 0)
                    item(Text(verbatim: "Glider"), image: appIcon)
                        .position(x: width * (phase == 0 ? 0.24 : 0.28),
                                  y: center + (phase == 0 ? -18 : 0))
                    item(Text(verbatim: "Applications"), image: applicationsIcon)
                        .position(x: width * (phase < 2 ? 0.79 : 0.72),
                                  y: center + (phase < 2 ? 20 : 0))
                }
            }
            .frame(height: height)
        }
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.18)) }
    }

    private func item(_ name: Text, image: some View) -> some View {
        image.frame(width: iconSize, height: iconSize)
            .overlay(alignment: .bottom) {
                name
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(background == .color ? .black.opacity(0.86) : .white)
                    .shadow(color: background == .picture ? .black : .clear, radius: 2, y: 1)
                    .fixedSize()
                    .offset(y: 15)
            }
    }

    private var appIcon: some View {
        RoundedRectangle(cornerRadius: iconSize * 0.24)
            .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.31, blue: 0.37),
                                          Color(red: 0.1, green: 0.13, blue: 0.18)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: iconSize * 0.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.95))
            }
            .overlay { RoundedRectangle(cornerRadius: iconSize * 0.24).strokeBorder(.white.opacity(0.22)) }
            .padding(iconSize * 0.07)
    }

    private var applicationsIcon: some View {
        Image(systemName: "folder.fill")
            .resizable()
            .scaledToFit()
            .foregroundStyle(LinearGradient(
                colors: [Color(red: 0.52, green: 0.74, blue: 0.88), Color(red: 0.25, green: 0.53, blue: 0.73)],
                startPoint: .top, endPoint: .bottom
            ))
            .overlay {
                Path { mark in
                    let size = iconSize * 0.31
                    mark.move(to: CGPoint(x: 0, y: size))
                    mark.addLine(to: CGPoint(x: size * 0.5, y: 0))
                    mark.addLine(to: CGPoint(x: size, y: size))
                    mark.move(to: CGPoint(x: 0, y: size * 0.69))
                    mark.addLine(to: CGPoint(x: size, y: size * 0.69))
                }
                    .stroke(Color(red: 0.12, green: 0.31, blue: 0.49),
                            style: StrokeStyle(lineWidth: iconSize * 0.049, lineCap: .round, lineJoin: .round))
                    .frame(width: iconSize * 0.31, height: iconSize * 0.31)
                    .offset(y: iconSize * 0.055)
            }
            .overlay(alignment: .bottomLeading) {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: iconSize * 0.17, weight: .bold))
                    .foregroundStyle(.black.opacity(0.78))
                    .padding(1.5)
                    .background(.white, in: .rect(cornerRadius: 2))
                    .padding(.bottom, iconSize * 0.12)
            }
            .padding(iconSize * 0.04)
    }

    private var landscape: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.18, green: 0.31, blue: 0.42),
                                  Color(red: 0.58, green: 0.71, blue: 0.73)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)
            ))
            context.fill(Path(ellipseIn: CGRect(x: w * 0.6, y: h * 0.16, width: 13, height: 13)),
                         with: .color(Color(white: 0.87)))
            let ridge = Path { path in
                path.move(to: CGPoint(x: 0, y: h * 0.69))
                path.addLines([
                    CGPoint(x: w * 0.17, y: h * 0.32),
                    CGPoint(x: w * 0.32, y: h * 0.64),
                    CGPoint(x: w * 0.46, y: h * 0.49),
                    CGPoint(x: w * 0.65, y: h * 0.76),
                    CGPoint(x: w * 0.87, y: h * 0.38),
                    CGPoint(x: w, y: h * 0.56),
                    CGPoint(x: w, y: h),
                    CGPoint(x: 0, y: h)
                ])
                path.closeSubpath()
            }
            context.fill(ridge, with: .linearGradient(
                Gradient(colors: [Color(red: 0.26, green: 0.42, blue: 0.45),
                                  Color(red: 0.08, green: 0.19, blue: 0.22)]),
                startPoint: CGPoint(x: 0, y: h * 0.3), endPoint: CGPoint(x: 0, y: h)
            ))
        }
    }
}
