import SwiftUI

/// Placeholder. The animation of the first page. Calls `landed` once, when the icon is there or the animation is skipped.
struct WelcomeSky: View {
    let isSkipped: Bool
    let landed: () -> Void
    var body: some View { Color.clear.onAppear(perform: landed) }
}

/// Placeholder. The ground of all pages.
struct NightSky: View {
    let showsHorizon: Bool
    var body: some View { Color(red: 4 / 255, green: 18 / 255, blue: 20 / 255) }
}

/// Placeholder. A dotted picture with sharp dots, `cell` points each.
struct StillDots: View {
    let image: CGImage
    let cell: CGFloat
    var body: some View { Color.clear.frame(width: CGFloat(image.width) * cell, height: CGFloat(image.height) * cell) }
}
