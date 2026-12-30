import CoreGraphics
import Foundation

struct DitheredSky {
    static let cell: CGFloat = 2
    static let iconSize: CGFloat = 176
    static let iconHeight: CGFloat = 0.38
    static let landing: Double = 4.2
    static let settled: Double = 4.4

    static func sharpness(at time: Double) -> Double { ease(4.01, settled, time) }

    private static let mint = 0xC9F2EC
    private static let teal = 0x2CC4C6
    private static let night = 0x041214
    private static let width = 1000.0, height = 620.0
    private static let impact = 3.47
    // Icon Composer fits the layer canvas inside the system icon's 100-pixel inset.
    private static let finalSpan = iconSize * 824 / 1024

    static let stillHorizon: CGImage? = {
        let w = 500, h = 74
        let storage = Storage()
        guard let ctx = storage.surface(w, h) else { return nil }
        ctx.drawLinearGradient(gradient([(teal, 0), (teal, 0.035), (teal, 0.29)], at: [0, 0.52, 1]),
                               start: .zero, end: CGPoint(x: 0, y: Double(h) * cell), options: [])
        storage.quantize(w, h, ink: 62)
        return storage.image(w, h)
    }()

    static let tray: CGImage? = {
        let w = 150, h = 130
        let storage = Storage()
        guard let ctx = storage.surface(w, h) else { return nil }
        let box = CGRect(x: -33, y: -52, width: 366, height: 366)
        for layer in emblem { ctx.image(layer, in: box) }
        storage.quantize(w, h)
        return storage.image(w, h)
    }()

    private let storage = Storage()
    private let horizon = gradient([(teal, 0.32), (teal, 0.15), (teal, 0)], at: [0, 0.45, 1])
    private let ring = gradient([(mint, 0), (mint, 0.62), (teal, 0.32), (teal, 0)], at: [0, 0.42, 0.65, 1])
    private let reveal = gradient([(0xFFFFFF, 1), (0xFFFFFF, 0)])
    private static let sprites = [mint, teal].map { ink in Shape.allCases.map { sprite($0, ink: ink) } }

    func frame(at time: Double, size: CGSize, icon: CGImage) -> CGImage? {
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { return nil }
        let w = Int(ceil(size.width / Self.cell)), h = Int(ceil(size.height / Self.cell))
        guard let ctx = storage.surface(w, h) else { return nil }
        let t = time.isFinite ? max(0, time) : 0
        let canvas = CGRect(x: 0, y: 0, width: Double(w) * Self.cell, height: Double(h) * Self.cell)
        let iconCenter = CGPoint(x: size.width / 2, y: size.height * Self.iconHeight)
        let drifting = t > 3.85

        ctx.clear(canvas)
        if drifting {
            ctx.saved {
                ctx.scaleBy(x: size.width / Self.width, y: size.height / Self.height)
                Self.drawDrift(ctx, t)
            }
            storage.quantize(w, h, ink: Int(102 * ease(3.85, Self.settled, t)))
            if t < Self.settled { ctx.clear(canvas) }
        }
        if t < Self.settled {
            ctx.saved {
                ctx.scaleBy(x: size.width / Self.width, y: size.height / Self.height)
                drawHorizon(ctx, t)
                let iconCanvas = CGSize(width: Self.finalSpan * Self.width / size.width,
                                          height: Self.finalSpan * Self.height / size.height)
                drawDrop(ctx, t, iconCanvas: iconCanvas)
            }
            if t > 3.94 { drawIcon(ctx, t, iconCenter, icon: storage.smallIcon(icon)) }
            storage.quantize(w, h, over: drifting)
        }
        return storage.image(w, h)
    }

    private func drawHorizon(_ ctx: CGContext, _ t: Double) {
        let opacity = ease(0.06, 0.72, t) * (1 - ease(1.47, 2.9, t))
        guard opacity > 0 else { return }
        ctx.saved {
            ctx.translateBy(x: 475, y: Self.height + 91 - 76 * ease(0.06, 1.15, t))
            ctx.scaleBy(x: 1, y: 0.30)
            ctx.setAlpha(opacity)
            ctx.drawRadialGradient(horizon, startCenter: .zero, startRadius: 0,
                                   endCenter: .zero, endRadius: 685, options: [])
        }
    }

    private func drawDrop(_ ctx: CGContext, _ t: Double, iconCanvas: CGSize) {
        let shrink = ease(3.55, 4.01, t)
        let width = 476 + (iconCanvas.width - 476) * shrink
        let height = 476 + (iconCanvas.height - 476) * shrink
        let rise = ease(1.3, 2.12, t)
        let recoil = 17 * Self.response(t - Self.impact, decay: 11, frequency: 25)
        let dip = Self.catches.reduce(0.0) {
            $0 + 1.9 * Self.response(t - $1.end + 0.085, decay: 16, frequency: 31)
        }
        let trayY = 758 + (326 - 758) * rise
        let iconY = Self.height * Self.iconHeight
        let center = CGPoint(x: Self.width / 2, y: trayY + (iconY - trayY) * shrink + (dip + recoil) * (1 - shrink))
        let squash = recoil * (1 - shrink) / 107
        let boxWidth = width * (1 + squash * 0.43), boxHeight = height * (1 - squash)
        let box = CGRect(x: center.x - boxWidth / 2, y: center.y - boxHeight / 2, width: boxWidth, height: boxHeight)

        if t >= Self.impact && t < 4.13 {
            let age = t - Self.impact
            let radius = 80 + 429 * (1 - pow(max(0, 1 - age / 0.66), 1.55))
            ctx.saved {
                ctx.translateBy(x: center.x, y: 442)
                ctx.scaleBy(x: 1, y: 0.26)
                ctx.setAlpha(ease(0, 0.07, age) * (1 - ease(0.12, 0.66, age)))
                ctx.drawRadialGradient(ring, startCenter: .zero, startRadius: radius - 17,
                                       endCenter: .zero, endRadius: radius + 17, options: [])
            }
        }

        for flight in Self.rain where flight.depth < 2 { Self.drawRain(ctx, flight, t) }
        if t > 1.3 && t < 4.16 {
            ctx.saved {
                ctx.setAlpha(1 - ease(4.01, 4.16, t))
                ctx.image(Self.emblem[0], in: box)
                for flight in Self.catches { Self.drawCatch(ctx, flight, t, box) }
                if t >= 3.09 { Self.drawLastTile(ctx, t, box) }
                ctx.image(Self.emblem[2], in: box)
            }
        }
        for flight in Self.rain where flight.depth == 2 { Self.drawRain(ctx, flight, t) }
    }

    private static func response(_ age: Double, decay: Double, frequency: Double) -> Double {
        guard age > 0, age < 0.55 else { return 0 }
        return exp(-decay * age) * sin(age * frequency) * (1 - ease(0.43, 0.55, age))
    }

    private static func drawRain(_ ctx: CGContext, _ flight: Flight, _ t: Double) {
        guard t >= flight.start, t < flight.end else { return }
        let u = (t - flight.start) / (flight.end - flight.start)
        let x = flight.x + flight.slant * u
        let entry = 0.57 * flight.span
        let y = -entry + (height + 2 * entry) * u * (0.49 + 0.51 * u)
        drawSprite(ctx, flight, x: x, y: y, u: u, span: flight.span)
    }

    private static func drawCatch(_ ctx: CGContext, _ flight: Flight, _ t: Double, _ tray: CGRect) {
        guard t >= flight.start, t < flight.end else { return }
        let u = (t - flight.start) / (flight.end - flight.start)
        let reach = ease(0.13, 0.95, u)
        let pocket = tray.midX + flight.slant
        let x = flight.x + (pocket - flight.x) * reach
        let y = -flight.span + (tray.minY + tray.height * 0.713 + flight.span) * u * (0.30 + 0.70 * u)
        // The narrow end of each path is under the opaque part of the lip.
        let span = flight.span + (min(43, flight.span) - flight.span) * ease(0.40, 0.94, u)
        drawSprite(ctx, flight, x: x, y: y, u: u, span: span)
    }

    private static func drawLastTile(_ ctx: CGContext, _ t: Double, _ tray: CGRect) {
        let u = min(1, (t - 3.09) / (impact - 3.09))
        let travel = (u * (0.24 + 0.76 * u) - 1) * 465
        ctx.saved {
            let pivot = CGPoint(x: tray.midX, y: tray.minY + tray.height * 420 / 1024)
            ctx.translateBy(x: pivot.x + 82 * (1 - u), y: pivot.y + travel)
            ctx.rotate(by: -0.31 * (1 - u) + 0.10 * sin(.pi * u))
            ctx.translateBy(x: -pivot.x, y: -pivot.y)
            ctx.image(emblem[1], in: tray)
        }
    }

    private func drawIcon(_ ctx: CGContext, _ t: Double, _ center: CGPoint, icon: CGImage) {
        let box = CGRect(x: center.x - Self.iconSize / 2, y: center.y - Self.iconSize / 2, width: Self.iconSize, height: Self.iconSize)
        let radius = 20 + 114 * ease(3.94, 4.23, t)
        ctx.saved {
            ctx.clip(to: box)
            ctx.setAlpha(ease(3.94, 4.12, t) * (1 - ease(4.15, Self.settled, t)))
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            ctx.image(icon, in: box)
            ctx.setBlendMode(.destinationIn)
            ctx.drawRadialGradient(reveal, startCenter: center, startRadius: max(0, radius - 42),
                                   endCenter: center, endRadius: radius, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            ctx.endTransparencyLayer()
        }
    }

    private static func drawDrift(_ ctx: CGContext, _ t: Double) {
        for i in 0..<8 {
            let speed = Double(8 + i % 4 * 3)
            let lane = [46.0, 92, 138, 180, 820, 862, 908, 954][i]      // beside the text
            let x = lane + 9 * sin(t * 0.25 + Double(i))
            let y = (Double((i * 193) % 576) + (t - 3.85) * speed + 70).truncatingRemainder(dividingBy: height + 90) - 45
            let flight = rain[i]
            // Gone before the buttons.
            drawSprite(ctx, flight, x: x, y: y, u: t * 0.09, span: (27 + Double(i % 3) * 7) * (1 - ease(430, 530, y)))
        }
    }

    private enum Shape: Int, CaseIterable {
        case arrow, star, circle, bolt, folder, finder
    }

    private struct Flight {
        let depth: Int
        let shape: Shape
        let accent: Bool
        let start, end, x, slant, span, phase: Double

        init(_ i: Int, depth: Int, start: Double, end: Double, x: Double, slant: Double, span: Double, seed: inout Seed) {
            self.depth = depth
            shape = Shape.allCases[(i * 5 + i / 4) % Shape.allCases.count]
            accent = i % 8 == 3
            self.start = start
            self.end = end
            self.x = x
            self.slant = slant
            self.span = span
            phase = seed.next() * 2 * .pi
        }
    }

    private static let rain: [Flight] = {
        var seed = Seed()
        return (0..<3).flatMap { depth in
            let lanes = [11, 8, 5][depth]
            return (0..<(lanes * 2)).map { i in
                let lane = (i * [7, 5, 3][depth] + i / lanes) % lanes
                let row = i / lanes
                let jitter = (seed.next() - 0.5) * (depth == 2 ? 0.24 : 0.60)
                let x = (Double(lane) + 0.5 + jitter) * width / Double(lanes)
                let offset = Double(i % lanes) / Double(lanes)
                let start = 0.17 + offset * 0.63 + Double(row) * 0.46
                let span = [34, 67, 149][depth] + seed.next() * [25, 48, 115][depth]
                let duration = [1.43, 1.19, 0.89][depth] + seed.next() * 0.25
                return Flight(i + depth * 97, depth: depth, start: start, end: start + duration,
                              x: x, slant: (seed.next() - 0.5) * [55, 113, 92][depth], span: span, seed: &seed)
            }
        }
    }()

    private static let catches: [Flight] = {
        var seed = Seed()
        return (0..<34).map { i in
            let depth = i % 3 == 0 ? 0 : 1
            let end = 1.98 + Double(i) * 0.036
            let lane = (i * 13) % 34
            let opening = 1060 - Double(i) * 23
            let x = width / 2 + (Double(lane) / 33 - 0.5) * opening
            return Flight(i + 27, depth: depth, start: end - (1.02 - 0.15 * seed.next()), end: end,
                          x: x, slant: Double((i * 5) % 9 - 4) * 17, span: 57 + 43 * seed.next(), seed: &seed)
        }
    }()

    private static func drawSprite(_ ctx: CGContext, _ flight: Flight, x: Double, y: Double, u: Double, span: Double) {
        guard x > -span, x < width + span, y > -span, y < height + span else { return }
        let angle = flight.phase + u * (2.5 + Double(flight.depth))
        let w = span * (0.87 + 0.13 * cos(angle))
        ctx.saved {
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: (0.22 + 0.055 * Double(flight.depth)) * sin(angle))
            ctx.setAlpha([0.38, 0.82, 0.96][flight.depth])
            ctx.interpolationQuality = .none
            ctx.image(sprites[flight.accent ? 1 : 0][flight.shape.rawValue],
                      in: CGRect(x: -w / 2, y: -span / 2, width: w, height: span))
        }
    }

    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let rgba = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    private static let thresholds: [UInt8] = [
         0, 48, 12, 60,  3, 51, 15, 63,
        32, 16, 44, 28, 35, 19, 47, 31,
         8, 56,  4, 52, 11, 59,  7, 55,
        40, 24, 36, 20, 43, 27, 39, 23,
         2, 50, 14, 62,  1, 49, 13, 61,
        34, 18, 46, 30, 33, 17, 45, 29,
        10, 58,  6, 54,  9, 57,  5, 53,
        42, 26, 38, 22, 41, 25, 37, 21
    ].map { $0 * 4 + 2 }


    // These are the paths from AppIcon.icon, in its 1024-point coordinate space.
    private static let emblem: [CGImage] = {
        let back = rounded(216, 420, 592, 374, 72)
        let tile = rounded(344, 172, 336, 496, 88)
        let front = CGMutablePath()
        front.move(to: CGPoint(x: 176, y: 584))
        front.addArc(tangent1End: CGPoint(x: 176, y: 528), tangent2End: CGPoint(x: 232, y: 528), radius: 56)
        front.addLine(to: CGPoint(x: 350, y: 528))
        front.addCurve(to: CGPoint(x: 462, y: 604), control1: CGPoint(x: 400, y: 528), control2: CGPoint(x: 404, y: 604))
        front.addLine(to: CGPoint(x: 562, y: 604))
        front.addCurve(to: CGPoint(x: 674, y: 528), control1: CGPoint(x: 620, y: 604), control2: CGPoint(x: 624, y: 528))
        front.addLine(to: CGPoint(x: 792, y: 528))
        front.addArc(tangent1End: CGPoint(x: 848, y: 528), tangent2End: CGPoint(x: 848, y: 584), radius: 56)
        front.addLine(to: CGPoint(x: 848, y: 734))
        front.addArc(tangent1End: CGPoint(x: 848, y: 846), tangent2End: CGPoint(x: 736, y: 846), radius: 112)
        front.addLine(to: CGPoint(x: 288, y: 846))
        front.addArc(tangent1End: CGPoint(x: 176, y: 846), tangent2End: CGPoint(x: 176, y: 734), radius: 112)
        front.closeSubpath()

        return [back, tile, front].enumerated().map { index, path in
            let ctx = context(384, 384)!
            ctx.scaleBy(x: 0.375, y: 0.375)
            let bounds = path.boundingBoxOfPath
            let inks = [[0x438F91, 0x125B64, 0x06434B],
                        [0xFAFFFE, 0xEBFCF9, 0x80C3BF],
                        [0x5FBCBA, 0x208F97, 0x0C6572]][index]
            shade(ctx, path, inks, from: CGPoint(x: bounds.minX, y: bounds.minY),
                  to: CGPoint(x: bounds.minX + bounds.width * 0.35, y: bounds.maxY),
                  rim: 0, highlight: index == 1 ? 0xFFFFFF : 0x91E6DD, bevel: 8)
            if index == 1 {
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                ctx.setLineWidth(44)
                ctx.setStrokeColor(color(0x0C747E))
                ctx.addLines(between: [CGPoint(x: 512, y: 262), CGPoint(x: 512, y: 458)])
                ctx.strokePath()
                ctx.addLines(between: [CGPoint(x: 424, y: 374), CGPoint(x: 512, y: 462), CGPoint(x: 600, y: 374)])
                ctx.strokePath()
            }
            return ctx.makeImage()!
        }
    }()

    private static func sprite(_ kind: Shape, ink: Int) -> CGImage {
        let ctx = context(108, 108)!
        ctx.scaleBy(x: 2, y: 2)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        let dark = color(0x08262A)
        let accent = color(ink)

        func face(_ path: CGPath, _ light: Double, _ middle: Double, _ shadow: Double) {
            func tint(_ shade: Double) -> Int {
                let r = Int(Double(ink >> 16 & 255) * shade)
                let g = Int(Double(ink >> 8 & 255) * shade)
                let b = Int(Double(ink & 255) * shade)
                return r << 16 | g << 8 | b
            }
            shade(ctx, path, [light, middle, shadow].map(tint), from: CGPoint(x: 10, y: 7),
                  to: CGPoint(x: 40, y: 47), rim: 2.4, highlight: ink, bevel: 1.65)
        }

        func fill(_ shape: CGPath, _ ink: CGColor) {
            ctx.addPath(shape)
            ctx.setFillColor(ink)
            ctx.fillPath()
        }

        func line(_ points: CGPoint..., width: Double) {
            ctx.addLines(between: points)
            ctx.setStrokeColor(dark)
            ctx.setLineWidth(width)
            ctx.strokePath()
        }

        switch kind {
        case .folder:
            let back = CGMutablePath()
            back.move(to: CGPoint(x: 5, y: 36))
            back.addLine(to: CGPoint(x: 5, y: 14))
            back.addQuadCurve(to: CGPoint(x: 9, y: 10), control: CGPoint(x: 5, y: 10))
            back.addLine(to: CGPoint(x: 21, y: 10))
            back.addLine(to: CGPoint(x: 27, y: 15))
            back.addLine(to: CGPoint(x: 44, y: 15))
            back.addQuadCurve(to: CGPoint(x: 48, y: 19), control: CGPoint(x: 48, y: 15))
            back.addLine(to: CGPoint(x: 48, y: 36))
            back.closeSubpath()
            face(back, 0.82, 0.57, 0.32)

            let front = CGMutablePath()
            front.move(to: CGPoint(x: 5, y: 24))
            front.addQuadCurve(to: CGPoint(x: 10, y: 20), control: CGPoint(x: 5, y: 20))
            front.addLine(to: CGPoint(x: 46, y: 20))
            front.addQuadCurve(to: CGPoint(x: 50, y: 25), control: CGPoint(x: 51, y: 20))
            front.addLine(to: CGPoint(x: 46, y: 40))
            front.addQuadCurve(to: CGPoint(x: 40, y: 45), control: CGPoint(x: 45, y: 45))
            front.addLine(to: CGPoint(x: 13, y: 45))
            front.addQuadCurve(to: CGPoint(x: 8, y: 40), control: CGPoint(x: 9, y: 45))
            front.closeSubpath()
            face(front, 1, 0.89, 0.54)
            fill(rounded(22, 26, 13, 13, 3), dark)
            fill(rounded(26, 30, 5, 5, 1), accent)

        case .finder:
            face(rounded(3, 10, 48, 34, 4), 1, 0.83, 0.53)
            fill(rounded(6, 20, 42, 21, 1.5), dark)
            for x in [8, 13, 18] {
                fill(rounded(Double(x), 14, 2.7, 2.7, 1.35), dark)
            }
            fill(rounded(9, 23, 8, 15, 1), color(ink, shade: 0.38))
            for x in [22, 35] {
                fill(rounded(Double(x), 25, 8, 7, 1.5), accent)
                fill(rounded(Double(x), 35, 8, 1.8, 0.9), color(ink, shade: 0.71))
            }

        default:
            face(rounded(5, 5, 44, 44, 10), 1, 0.91, 0.51)
            switch kind {
            case .arrow:
                line(CGPoint(x: 27, y: 16), CGPoint(x: 27, y: 36), width: 4.5)
                line(CGPoint(x: 18, y: 28), CGPoint(x: 27, y: 37), CGPoint(x: 36, y: 28), width: 4.5)
            case .star:
                let star = CGMutablePath()
                for i in 0..<10 {
                    let radius = i.isMultiple(of: 2) ? 13.0 : 6.1
                    let a = Double(i) * .pi / 5 - .pi / 2
                    let p = CGPoint(x: 27 + radius * cos(a), y: 27 + radius * sin(a))
                    if i == 0 { star.move(to: p) } else { star.addLine(to: p) }
                }
                star.closeSubpath()
                fill(star, dark)
            case .circle:
                ctx.setLineWidth(4.5)
                ctx.setStrokeColor(dark)
                ctx.strokeEllipse(in: CGRect(x: 17, y: 17, width: 20, height: 20))
            case .bolt:
                let bolt = CGMutablePath()
                bolt.addLines(between: [CGPoint(x: 29, y: 13), CGPoint(x: 17, y: 29), CGPoint(x: 26, y: 29),
                                        CGPoint(x: 23, y: 41), CGPoint(x: 38, y: 23), CGPoint(x: 28, y: 23)])
                bolt.closeSubpath()
                fill(bolt, dark)
            case .folder, .finder:
                break
            }
        }
        return ctx.makeImage()!
    }

    private static func rounded(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
    }

    private static func shade(_ ctx: CGContext, _ path: CGPath, _ inks: [Int], from: CGPoint, to: CGPoint,
                              rim: Double, highlight: Int, bevel: Double) {
        if rim > 0 {
            ctx.addPath(path)
            ctx.setStrokeColor(color(night))
            ctx.setLineWidth(rim)
            ctx.strokePath()
        }
        ctx.saved {
            ctx.addPath(path)
            ctx.clip()
            ctx.drawLinearGradient(gradient(inks.map { ($0, 1) }, at: [0, 0.44, 1]),
                                   start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            ctx.addPath(path)
            ctx.setStrokeColor(color(highlight, 0.88))
            ctx.setLineWidth(2 * bevel)
            ctx.strokePath()
            ctx.setBlendMode(.destinationIn)
            ctx.drawLinearGradient(gradient([(0xFFFFFF, 1), (0xFFFFFF, 0.25), (0xFFFFFF, 0)]),
                                   start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            ctx.endTransparencyLayer()
        }
    }

    private struct Seed {
        private var value: UInt64 = 0x7DF2_81AB_C53E_903D

        mutating func next() -> Double {
            value ^= value >> 12
            value ^= value << 25
            value ^= value >> 27
            return Double((value &* 0x2545_F491_4F6C_DD1D) >> 11) / 9_007_199_254_740_992
        }
    }

    private final class Storage {
        private var context: CGContext?
        private var output: [UInt32] = []
        private var icon: CGImage?
        private var iconTile: CGImage?

        func surface(_ width: Int, _ height: Int) -> CGContext? {
            if let context, context.width == width && context.height == height { return context }
            context = DitheredSky.context(width, height)
            context?.scaleBy(x: 1 / cell, y: 1 / cell)
            output = context == nil ? [] : Array(repeating: 0, count: width * height)
            return context
        }

        func smallIcon(_ image: CGImage) -> CGImage {
            if icon === image, let iconTile { return iconTile }
            let side = Int(ceil(iconSize / cell))
            guard let ctx = DitheredSky.context(side, side) else { return image }
            ctx.interpolationQuality = .high
            ctx.image(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            icon = image
            iconTile = ctx.makeImage()
            return iconTile ?? image
        }

        func quantize(_ width: Int, _ height: Int, ink: Int = 255, over: Bool = false) {
            guard let context, let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return }
            let stride = context.bytesPerRow
            output.withUnsafeMutableBufferPointer { output in
                thresholds.withUnsafeBufferPointer { thresholds in
                    for y in 0..<height {
                        let input = pixels + y * stride
                        let row = output.baseAddress! + y * width
                        let bayer = thresholds.baseAddress! + (y & 7) * 8
                        for x in 0..<width {
                            let p = x * 4
                            let r = input[p], g = input[p + 1], b = input[p + 2]
                            let level = max(r, g, b)
                            if level > bayer[x & 7] {
                                let red = UInt32(Int(r) * ink / Int(level))
                                let green = UInt32(Int(g) * ink / Int(level))
                                let blue = UInt32(Int(b) * ink / Int(level))
                                row[x] = (red | green << 8 | blue << 16 | UInt32(ink) << 24).littleEndian
                            } else if !over {
                                row[x] = 0
                            }
                        }
                    }
                }
            }
        }

        func image(_ width: Int, _ height: Int) -> CGImage? {
            // A frame must own its pixels after the next tick reuses the buffer.
            let data = output.withUnsafeBytes { bytes in
                CFDataCreate(nil, bytes.baseAddress?.assumingMemoryBound(to: UInt8.self), bytes.count)
            }
            guard let data, let provider = CGDataProvider(data: data) else { return nil }
            return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                           space: space, bitmapInfo: CGBitmapInfo(rawValue: rgba), provider: provider,
                           decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        }
    }

    private static func context(_ width: Int, _ height: Int) -> CGContext? {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: 0, space: space, bitmapInfo: rgba)
        ctx?.translateBy(x: 0, y: CGFloat(height))
        ctx?.scaleBy(x: 1, y: -1)
        ctx?.interpolationQuality = .low
        return ctx
    }

    private static func color(_ rgb: Int, _ alpha: Double = 1, shade: Double = 1) -> CGColor {
        CGColor(srgbRed: Double(rgb >> 16 & 255) / 255 * shade, green: Double(rgb >> 8 & 255) / 255 * shade,
                blue: Double(rgb & 255) / 255 * shade, alpha: alpha)
    }

    private static func gradient(_ stops: [(Int, Double)], at locations: [CGFloat]? = nil) -> CGGradient {
        CGGradient(colorsSpace: space, colors: stops.map { color($0.0, $0.1) } as CFArray, locations: locations)!
    }

}

private func ease(_ low: Double, _ high: Double, _ value: Double) -> Double {
    let u = min(1, max(0, (value - low) / (high - low)))
    return u * u * (3 - 2 * u)
}

private extension CGContext {
    func saved(_ draw: () -> Void) {
        saveGState()
        draw()
        restoreGState()
    }

    func image(_ image: CGImage, in rect: CGRect) {
        saved {
            translateBy(x: rect.minX, y: rect.maxY)
            scaleBy(x: 1, y: -1)
            draw(image, in: CGRect(origin: .zero, size: rect.size))
        }
    }
}
