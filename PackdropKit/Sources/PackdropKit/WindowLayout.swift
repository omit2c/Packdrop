import AppKit

/// Turns a project into the records Finder reads from .DS_Store, and knows how Finder draws them.
/// The numbers were measured on macOS 27.3, see docs/finder.md.
public enum WindowLayout {
    /// Height of the title bar on macOS 27. It is 28 on macOS 15, where 4 more points of the background show.
    public static let titleBar = 32.0
    public static let cornerRadius = 14.0

    /// The background continues below the window, for older title bars and windows that are pulled larger.
    static let bleed = 200

    static func records(for project: Project, appFileName: String, backgroundAlias: Data?) throws -> [DSStore.Record] {
        func plist(_ value: [String: Any]) throws -> DSStore.Value {
            .blob(try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0))
        }
        func place(_ point: Project.Point) -> DSStore.Value {
            var data = Data()
            for n in [UInt32(point.x), UInt32(point.y), 0xFFFF_FFFF, 0xFFFF_0000] { data.append(be: n) }
            return .blob(data)
        }
        let window: [String: Any] = [
            // Finder also saves whether the developer shows the tab bar. Nobody else should get that.
            "ShowTabView": false, "ShowToolbar": false, "ShowStatusBar": false, "ShowPathbar": false,
            "ShowSidebar": false, "ContainerShowSidebar": false,
            "WindowBounds": "{{200, 200}, {\(project.window.width), \(project.window.height + Int(titleBar))}}",   // from the bottom left
        ]
        var icons: [String: Any] = [
            "viewOptionsVersion": 1, "arrangeBy": "none", "gridOffsetX": 0.0, "gridOffsetY": 0.0, "gridSpacing": 100.0,
            "iconSize": Double(project.iconSize), "textSize": Double(project.textSize), "labelOnBottom": true,
            "showIconPreview": true, "showItemInfo": false, "scrollPositionX": 0.0, "scrollPositionY": 0.0,
            "backgroundType": 0, "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
        ]
        if let backgroundAlias {
            icons["backgroundType"] = 2
            icons["backgroundImageAlias"] = backgroundAlias
        } else if case .color(let hex) = project.background, let rgb = Project.rgb(hex),
                  // Finder reads these numbers as Generic RGB, not sRGB.
                  let color = NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1).usingColorSpace(.genericRGB) {
            icons["backgroundType"] = 1
            icons["backgroundColorRed"] = Double(color.redComponent)
            icons["backgroundColorGreen"] = Double(color.greenComponent)
            icons["backgroundColorBlue"] = Double(color.blueComponent)
        }
        // People who show hidden files see these two. They go below the window.
        let below = project.window.height + 300
        return [
            .init(name: ".", code: "vSrn", value: .long(1)),
            .init(name: ".", code: "icvl", value: .type("icnv")),
            .init(name: ".", code: "bwsp", value: try plist(window)),
            .init(name: ".", code: "icvp", value: try plist(icons)),
            // Finder looks names up the way HFS+ stores them: ü as u and ¨.
            .init(name: appFileName.decomposedStringWithCanonicalMapping, code: "Iloc", value: place(project.appPosition)),
            .init(name: "Applications", code: "Iloc", value: place(project.applicationsPosition)),
            .init(name: ".background", code: "Iloc", value: place(.init(x: project.window.width / 4, y: below))),
            .init(name: ".fseventsd", code: "Iloc", value: place(.init(x: project.window.width * 3 / 4, y: below))),
        ]
    }

    // MARK: Names

    /// From the center of an icon down to the baseline of its name.
    public static func baseline(iconSize: Int, textSize: Int) -> Double {
        Double(iconSize) * 9 / 16 + 3.3 + 0.967 * Double(textSize)
    }

    /// Longer names go on a second line, and are shortened in the middle after that.
    public static func nameWidth(iconSize: Int, textSize: Int) -> Double {
        max(Double(iconSize) + 16, 40 + 10.8 * Double(textSize))
    }

    /// The area a name covers, from the top left of the window.
    public static func nameFrame(_ name: String, below center: Project.Point, iconSize: Int, textSize: Int) -> CGRect {
        let font = NSFont.systemFont(ofSize: Double(textSize))
        let full = (name as NSString).size(withAttributes: [.font: font]).width, limit = nameWidth(iconSize: iconSize, textSize: textSize)
        let width = min(full, limit), line = Double(textSize) * 1.2, lines = full > limit ? 2.0 : 1.0
        let top = Double(center.y) + baseline(iconSize: iconSize, textSize: textSize) - Double(textSize) * 0.967
        return CGRect(x: Double(center.x) - width / 2, y: top, width: width, height: line * lines)
    }
}
