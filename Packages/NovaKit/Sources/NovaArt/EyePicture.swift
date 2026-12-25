import CoreGraphics
import Foundation

/// Pictures wrapped around the 3D eyeballs.
public enum EyePicture {
    public static func open(iris: Int, slit: Bool) -> CGImage {
        Gfx.image(256, 256, scale: 1.5, opaque: true) { g in
            g.fillStyle(0xf7f8fc); g.fillRect(0, 0, 256, 256)
            // the middle of the picture is the middle of the eye
            let c = 128.0, R = 68.0
            g.fillStyle(shade(iris, 0.28)); g.fillCircle(c, c, R + 5)
            g.c.saveGState()
            g.c.addEllipse(in: CGRect(x: c - R, y: c - R, width: R * 2, height: R * 2)); g.c.clip()
            g.linear([(0, shade(iris, 0.42), 1), (0.45, iris, 1), (1, mix(iris, 0xffffff, 0.45), 1)], from: (c, c - R), to: (c, c + R))
            for i in 0..<56 {
                let a = Double(i) / 56 * 2 * .pi, d = 0.55 + 0.4 * rnd(Double(i), 3)
                g.lineStyle(1.6, i % 2 == 0 ? mix(iris, 0xffffff, 0.5) : shade(iris, 0.5), 0.35)
                g.lineBetween(c + cos(a) * R * 0.45, c + sin(a) * R * 0.45, c + cos(a) * R * d, c + sin(a) * R * d)
            }
            g.c.restoreGState()
            g.fillStyle(0x0b0a14)
            if slit { g.fillEllipse(c, c, R * 0.98, R * 1.42) } else { g.fillCircle(c, c, R * 0.6) }
            g.fillStyle(0xffffff, 0.98); g.fillEllipse(c + 25, c - 29, 40, 44)
            g.fillStyle(0xffffff, 0.8); g.fillCircle(c - 24, c + 27, 9)
        }
    }
    public static func spiral() -> CGImage {
        Gfx.image(256, 256, scale: 1, opaque: true) { g in
            g.fillStyle(0xf7f8fc); g.fillRect(0, 0, 256, 256)
            g.lineStyle(12, 0x1b1d33); g.beginPath(); g.moveTo(128, 128)
            for i in 1...90 { let a = Double(i) * 0.19, r = Double(i) * 0.95; g.lineTo(128 + cos(a) * r, 128 + sin(a) * r) }
            g.strokePath()
        }
    }
}

extension EyePicture {
    /// Black and white race pattern.
    public static func checker(_ a: Int, _ b: Int) -> CGImage {
        Gfx.image(Double(a * 16), Double(b * 16), scale: 1, opaque: true) { g in
            for y in 0..<b { for x in 0..<a { g.fillStyle((x + y) % 2 == 0 ? 0xffffff : 0x1c1b2e); g.fillRect(Double(x * 16), Double(y * 16), 16, 16) } }
        }
    }
}
