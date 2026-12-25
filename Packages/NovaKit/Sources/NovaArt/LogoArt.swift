import CoreGraphics
import Foundation
import NovaCore

/// The Nova Dash wordmark and app icon. Letters are drawn as strokes, no font needed.
public enum LogoArt {
    public static let width = 1060.0, height = 270.0

    private static func p(_ pts: [(Double, Double)]) -> CGPath { let m = CGMutablePath(); m.addLines(between: pts.map { CGPoint(x: $0.0, y: $0.1) }); return m }

    /// Letter shapes in a box 100 tall, with their advance widths.
    private static func glyph(_ ch: Character) -> (CGPath, Double) {
        let m = CGMutablePath()
        switch ch {
        case "N": return (p([(0, 100), (0, 0), (62, 100), (62, 0)]), 62)
        case "V": return (p([(0, 0), (36, 100), (72, 0)]), 72)
        case "A": m.addPath(p([(0, 100), (36, 0), (72, 100)])); m.addPath(p([(16, 68), (56, 68)])); return (m, 72)
        case "H": m.addPath(p([(0, 0), (0, 100)])); m.addPath(p([(60, 0), (60, 100)])); m.addPath(p([(0, 50), (60, 50)])); return (m, 60)
        case "D":
            m.move(to: .zero); m.addLine(to: CGPoint(x: 0, y: 100)); m.addLine(to: CGPoint(x: 22, y: 100))
            m.addCurve(to: CGPoint(x: 22, y: 0), control1: CGPoint(x: 80, y: 100), control2: CGPoint(x: 80, y: 0)); m.closeSubpath()
            return (m, 65)
        case "S":
            m.move(to: CGPoint(x: 58, y: 10))
            m.addCurve(to: CGPoint(x: 30, y: 47), control1: CGPoint(x: 30, y: -12), control2: CGPoint(x: -24, y: 30))
            m.addCurve(to: CGPoint(x: 2, y: 90), control1: CGPoint(x: 92, y: 66), control2: CGPoint(x: 34, y: 114))
            return (m, 58)
        default: m.addEllipse(in: CGRect(x: 0, y: 0, width: 92, height: 100)); return (m, 92)
        }
    }

    public static func wordmark(scale: Double = 2) -> CGImage {
        // slanted baseline, letters laid out left to right
        let k = 1.08, gap = 37.0, weight = 25.0
        let slant = CGAffineTransform(a: k, b: 0, c: -0.2 * k, d: k, tx: 0, ty: 0)
        var letters: [CGPath] = [], x = 0.0, oCentre = CGPoint.zero, dashX = 0.0
        for (i, ch) in "NOVA DASH".enumerated() {
            if ch == " " { x += 52; dashX = x; continue }
            let (g, w) = glyph(ch)
            let t = CGAffineTransform(translationX: x, y: 0).concatenating(slant)
            if i == 1 { oCentre = CGPoint(x: x + 46, y: 50).applying(slant) }
            var tt = t
            letters.append(g.copy(using: &tt)!.copy(strokingWithWidth: weight * k, lineCap: .round, lineJoin: .round, miterLimit: 4))
            x += w + gap
        }
        let total = (x - gap) * k, ox = (width - total) / 2 + 8, oy = 80.0
        let dash = Double(CGPoint(x: dashX, y: 50).applying(slant).x)
        func fillAll(_ g: Gfx, dx: Double = 0, dy: Double = 0) { g.group(dx: ox + dx, dy: oy + dy) { for l in letters { g.c.addPath(l); g.c.fillPath() } } }

        return Gfx.image(width, height, scale: scale) { g in
            // speed lines behind DASH
            for (y, len, col) in [(8.0, 92.0, 0x4ef0ff), (52, 96, 0xff6fd8), (98, 80, 0xffe066)] {
                g.c.saveGState()
                let y0 = oy + y, x1 = ox + dash + 20
                g.c.clip(to: CGRect(x: x1 - len, y: y0 - 4, width: len, height: 9))
                g.linear([(0, col, 0), (1, col, 0.95)], from: (x1 - len, 0), to: (x1, 0)); g.c.restoreGState()
            }
            // glow, deep extrusion, white rim
            g.c.saveGState(); g.c.setShadow(offset: .zero, blur: 30 * scale, color: Gfx.color(0x7a5cff, 0.9)); g.c.beginTransparencyLayer(auxiliaryInfo: nil); g.fillStyle(0x1a1050); fillAll(g); g.c.endTransparencyLayer(); g.c.restoreGState()
            g.fillStyle(0x150c40)
            for a in 0..<20 { let t = Double(a) * .pi / 10; fillAll(g, dx: cos(t) * 8, dy: sin(t) * 8 + 5) }
            g.fillStyle(0x5b2fc4); for d in 1...8 { fillAll(g, dy: Double(d)) }
            // gradient faces
            for (i, l) in letters.enumerated() {
                g.group(dx: ox, dy: oy) {
                    g.c.addPath(l); g.c.clip()
                    let nova = i < 4
                    g.linear(nova ? [(0, 0xffffff, 1), (0.45, 0xaef6ff, 1), (1, 0x2fb8ff, 1)] : [(0, 0xfff6c8, 1), (0.45, 0xffcf4a, 1), (1, 0xff6a3d, 1)], from: (0, -12), to: (0, 130))
                    g.fillStyle(0xffffff, 0.28); g.fillRect(-40, 14, width, 5)
                }
            }
            // the O is a ringed planet with a nova inside
            let cx = ox + oCentre.x, cy = oy + oCentre.y
            g.glow(cx, cy, 46, 0xff6fd8, 0.9)
            drawStar(g, cx, cy, 25, 10, 0xffffff); drawStar(g, cx, cy, 16, 7, 0xffe066)
            g.group(dx: cx, dy: cy, rotate: -0.34) {
                g.c.saveGState(); g.c.scaleBy(x: 1, y: 0.27); g.beginPath(); g.arc(0, 0, 100, -0.42, .pi + 0.42); g.c.restoreGState()
                g.lineStyle(13, 0x150c40); let path = g.c.path!; g.strokePath(); g.c.addPath(path); g.lineStyle(7, 0xff8fe0); g.strokePath()
            }
            drawStar(g, ox + total - 2, oy - 28, 17, 6, 0xffffff); drawStar(g, ox + total + 26, oy + 4, 8, 3, 0x4ef0ff); drawStar(g, ox - 26, oy + 118, 10, 4, 0xff8fe0)
        }
    }

    /// Full-bleed 1024 point app icon.
    /// `cat` is a square studio picture of the hero.
    public static func icon(cat: CGImage, size: Double = 1024) -> CGImage {
        return Gfx.image(1024, 1024, scale: size / 1024, opaque: true) { g in
            g.linear([(0, 0x1b0f5c, 1), (0.5, 0x4a1f9e, 1), (1, 0xd0388f, 1)], from: (120, 0), to: (900, 1024))
            g.glow(760, 250, 520, 0x4ef0ff, 0.5); g.glow(170, 860, 520, 0xffa24a, 0.55)
            for i in seq(0, 46) { g.fillStyle(0xffffff, 0.35 + rnd(i, 2) * 0.6); g.fillCircle(rnd(i, 3) * 1024, rnd(i, 4) * 1024, 2 + rnd(i, 5) * 4) }
            // planet
            let d = Backdrop.discImage(.init(x: 0, y: 0, r: 210, color: 0x56d8ff, glow: 0.2, ring: 0xffe2b8), scale: 2)
            g.draw(d, 740 - 420, 270 - 420, 840, 840)
            // light and shade make it a ball
            g.c.saveGState()
            g.c.addEllipse(in: CGRect(x: 530, y: 60, width: 420, height: 420)); g.c.clip()
            g.glow(660, 160, 260, 0xffffff, 0.55)
            g.linear([(0.45, 0x140a4a, 0), (1, 0x140a4a, 0.75)], from: (600, 90), to: (900, 470))
            g.c.restoreGState()
            // comet trail
            for (w, col, a) in [(330.0, 0xff6fd8, 0.55), (230, 0xffb347, 0.8), (130, 0xfff3b0, 0.95)] {
                g.group(dx: 560, dy: 560, rotate: 2.52) {
                    g.c.beginPath(); g.c.move(to: CGPoint(x: 0, y: -w / 2))
                    g.c.addQuadCurve(to: CGPoint(x: 900, y: 0), control: CGPoint(x: 380, y: -w * 0.42))
                    g.c.addQuadCurve(to: CGPoint(x: 0, y: w / 2), control: CGPoint(x: 380, y: w * 0.42))
                    g.c.addArc(center: .zero, radius: w / 2, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: false)
                    g.c.clip(); g.linear([(0, col, a), (1, col, 0.05)], from: (0, 0), to: (760, 0))
                }
            }
            g.group(dx: 540, dy: 520, rotate: -0.04) {
                let s = 1130.0
                g.c.setShadow(offset: CGSize(width: 0, height: -14), blur: 40, color: Gfx.color(0x140a3a, 0.6))
                g.draw(cat, -s / 2, -s / 2, s, s)
            }
            drawStar(g, 205, 225, 74, 28, 0xffe066); drawStar(g, 330, 110, 28, 11, 0xffffff); drawStar(g, 885, 800, 40, 15, 0xffffff)
        }
    }
}
