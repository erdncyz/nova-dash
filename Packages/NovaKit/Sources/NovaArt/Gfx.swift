import CoreGraphics
import Foundation

/// Immediate-mode vector canvas. Origin is top-left, y grows downwards, colours are 0xRRGGBB.
public final class Gfx {
    public let c: CGContext
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    init(_ c: CGContext) {
        self.c = c
        c.setLineJoin(.round); c.setLineCap(.round)
    }

    /// Draws into a bitmap of `width` x `height` points at `scale` pixels per point.
    public static func image(_ width: Double, _ height: Double, scale: Double = 1, opaque: Bool = false, _ draw: (Gfx) -> Void) -> CGImage {
        let w = max(1, Int((width * scale).rounded(.up))), h = max(1, Int((height * scale).rounded(.up)))
        let info = opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info.rawValue)!
        c.interpolationQuality = .high
        c.translateBy(x: 0, y: Double(h)); c.scaleBy(x: scale, y: -scale)
        draw(Gfx(c))
        return c.makeImage()!
    }

    public static func color(_ hex: Int, _ a: Double = 1) -> CGColor {
        CGColor(colorSpace: space, components: [Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255, a])!
    }

    // MARK: Style

    func fillStyle(_ hex: Int, _ a: Double = 1) { c.setFillColor(Gfx.color(hex, a)) }
    func lineStyle(_ w: Double, _ hex: Int, _ a: Double = 1) { c.setLineWidth(w); c.setStrokeColor(Gfx.color(hex, a)) }

    // MARK: Fills

    func fillRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { c.fill(CGRect(x: x, y: y, width: w, height: h)) }
    func fillCircle(_ x: Double, _ y: Double, _ r: Double) { fillEllipse(x, y, r * 2, r * 2) }
    func fillEllipse(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { c.fillEllipse(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)) }
    func fillRoundedRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) { c.addPath(rounded(x, y, w, h, r)); c.fillPath() }
    func fillTriangle(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ x3: Double, _ y3: Double) { fillPoly([(x1, y1), (x2, y2), (x3, y3)]) }
    func fillPoly(_ p: [(Double, Double)]) {
        c.beginPath(); c.addLines(between: p.map { CGPoint(x: $0.0, y: $0.1) }); c.closePath(); c.fillPath()
    }

    // MARK: Strokes

    func beginPath() { c.beginPath() }
    func moveTo(_ x: Double, _ y: Double) { c.move(to: CGPoint(x: x, y: y)) }
    func lineTo(_ x: Double, _ y: Double) { c.addLine(to: CGPoint(x: x, y: y)) }
    /// Arc with growing angles (clockwise on screen).
    func arc(_ x: Double, _ y: Double, _ r: Double, _ a0: Double, _ a1: Double) {
        c.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: a0, endAngle: a1, clockwise: false)
    }
    func strokePath() { c.strokePath() }
    func lineBetween(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) { beginPath(); moveTo(x1, y1); lineTo(x2, y2); strokePath() }
    func strokeCircle(_ x: Double, _ y: Double, _ r: Double) { strokeEllipse(x, y, r * 2, r * 2) }
    func strokeEllipse(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { c.strokeEllipse(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)) }
    func strokeRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { c.stroke(CGRect(x: x, y: y, width: w, height: h)) }
    func strokeRoundedRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) { c.addPath(rounded(x, y, w, h, r)); c.strokePath() }

    // MARK: Extras

    private func rounded(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> CGPath {
        let r = max(0, min(r, w / 2, h / 2))
        return CGPath(roundedRect: CGRect(x: x, y: y, width: max(0, w), height: max(0, h)), cornerWidth: r, cornerHeight: r, transform: nil)
    }

    /// Runs `body` in a saved state, optionally moved, rotated and scaled.
    func group(dx: Double = 0, dy: Double = 0, rotate: Double = 0, scale: Double = 1, _ body: () -> Void) {
        c.saveGState()
        c.translateBy(x: dx, y: dy); c.rotate(by: rotate); c.scaleBy(x: scale, y: scale)
        body()
        c.restoreGState()
    }

    /// Draws an image the right way up.
    func draw(_ image: CGImage, _ x: Double, _ y: Double, _ w: Double, _ h: Double) {
        c.saveGState()
        c.translateBy(x: x, y: y + h); c.scaleBy(x: 1, y: -1)
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        c.restoreGState()
    }

    static func gradient(_ stops: [(Double, Int, Double)]) -> CGGradient {
        CGGradient(colorsSpace: space, colors: stops.map { color($0.1, $0.2) } as CFArray, locations: stops.map { CGFloat($0.0) })!
    }
    func linear(_ stops: [(Double, Int, Double)], from a: (Double, Double), to b: (Double, Double)) {
        c.drawLinearGradient(Gfx.gradient(stops), start: CGPoint(x: a.0, y: a.1), end: CGPoint(x: b.0, y: b.1), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    func glow(_ x: Double, _ y: Double, _ r: Double, _ hex: Int, _ a: Double) {
        c.drawRadialGradient(Gfx.gradient([(0, hex, a), (0.5, hex, a * 0.35), (1, hex, 0)]), startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
    }
}

// MARK: Drawing helpers

/// Darkens (f < 1) by scaling, lightens (f > 1) towards white so warm colours keep their hue.
public func shade(_ c: Int, _ f: Double) -> Int {
    if f > 1 { return mix(c, 0xffffff, min(1, (f - 1) * 1.6)) }
    func ch(_ s: Int) -> Int { Int(min(255, max(0, Double(c >> s & 255) * f)).rounded()) << s }
    return ch(16) | ch(8) | ch(0)
}

/// Mixes a colour towards another one.
public func mix(_ a: Int, _ b: Int, _ t: Double) -> Int {
    func ch(_ s: Int) -> Int { Int((Double(a >> s & 255) * (1 - t) + Double(b >> s & 255) * t).rounded()) << s }
    return ch(16) | ch(8) | ch(0)
}

func seq(_ a: Double, _ b: Double) -> StrideTo<Double> { stride(from: a, to: b, by: 1) }
/// Stable pseudo-random value in 0..<1, for scenery.
func rnd(_ i: Double, _ k: Double = 1) -> Double { let s = sin(i * 12.9898 + k * 78.233) * 43758.5453; return s - floor(s) }
func % (a: Double, b: Double) -> Double { fmod(a, b) }

extension Array {
    subscript(_ i: Double) -> Element { self[Int(i)] }
}

func drawStar(_ g: Gfx, _ x: Double, _ y: Double, _ r1: Double, _ r2: Double, _ color: Int, _ alpha: Double = 1) {
    g.fillStyle(color, alpha)
    g.fillPoly((0..<10).map { i in
        let a = -Double.pi / 2 + Double(i) * .pi / 5, r = i % 2 == 0 ? r1 : r2
        return (x + cos(a) * r, y + sin(a) * r)
    })
}
