import CoreGraphics
import Foundation
import NovaCore

/// Stars and planets behind the menus and on the icon.
public enum Backdrop {
    public struct Disc { var x: Double, y: Double, r: Double, color: Int, glow: Double, ring: Int? = nil }

    /// Star field, 1540 x 720 points, that repeats horizontally. `k` 0 is far away, 1 closer.
    public static func stars(_ k: Int) -> CGImage {
        let size = k == 0 ? 1.1 : 1.7
        return Gfx.image(1540, 720, scale: 1) { g in
            for i in seq(0, 110) { for w in [-1540.0, 0, 1540] {
                g.fillStyle(0xffffff, 0.3 + rnd(i, 5) * 0.6); g.fillCircle(i * 14 + w + rnd(i, 7) * 14, rnd(i, 3 + size) * 720, size * (0.5 + rnd(i, 9) * 0.7))
            } }
        }
    }

    public static func discImage(_ d: Disc, scale: Double) -> CGImage {
        let R = d.r * 2
        return Gfx.image(R * 2, R * 2, scale: scale) { g in
            g.glow(R, R, R, d.color, min(1, d.glow * 3.5))
            g.c.saveGState()
            g.c.addEllipse(in: CGRect(x: R - d.r, y: R - d.r, width: d.r * 2, height: d.r * 2)); g.c.clip()
            g.fillStyle(d.color); g.fillRect(0, 0, R * 2, R * 2)
            g.fillStyle(shade(d.color, 0.86)); g.fillEllipse(R - d.r * 0.2, R + d.r * 0.3, d.r * 1.5, d.r * 0.34); g.fillEllipse(R + d.r * 0.5, R - d.r * 0.35, d.r * 0.7, d.r * 0.2)
            g.linear([(0, 0xffffff, 0.3), (0.5, 0xffffff, 0), (1, 0x0a0626, 0.4)], from: (R - d.r, R - d.r), to: (R + d.r, R + d.r))
            g.c.restoreGState()
            if let ring = d.ring {
                g.group(dx: R, dy: R, rotate: -0.25) { g.lineStyle(d.r * 0.09, ring, 0.7); g.beginPath()
                    g.c.saveGState(); g.c.scaleBy(x: 1, y: 0.24); g.arc(0, 0, d.r * 1.55, -0.62, .pi + 0.62); g.c.restoreGState(); g.strokePath() }
            }
        }
    }
}
