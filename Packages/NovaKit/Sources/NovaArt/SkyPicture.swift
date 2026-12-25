import CoreGraphics
import Foundation

/// Equirectangular surroundings used for reflections and ambient light.
public enum SkyPicture {
    public static func panorama(sky: Int, horizon: Int, ground: Int) -> CGImage {
        Gfx.image(512, 256, opaque: true) { g in
            g.linear([(0, mix(sky, 0xffffff, 0.35), 1), (0.32, sky, 1), (0.5, horizon, 1), (0.56, mix(horizon, ground, 0.6), 1), (1, ground, 1)], from: (0, 0), to: (0, 256))
            // soft boxes give eyes and metal something to reflect
            for (x, y, w, h, a) in [(330.0, 50.0, 90.0, 40.0, 0.95), (420, 74, 40, 50, 0.6), (90, 60, 60, 30, 0.5)] {
                g.glow(x + w / 2, y + h / 2, w * 0.9, 0xffffff, a * 0.6)
                g.fillStyle(0xffffff, a); g.fillRoundedRect(x, y, w, h, 14)
            }
        }
    }
}

extension SkyPicture {
    /// Sky behind an outdoor course.
    public static func backdrop(top: Int, bottom: Int, haze: Int, disc: Int, glow: Int, stars: Bool) -> CGImage {
        Gfx.image(1280, 600, opaque: true) { g in
            g.linear([(0, top, 1), (0.55, bottom, 1), (0.78, haze, 1), (1, haze, 1)], from: (0, 0), to: (0, 600))
            g.glow(980, 150, 420, glow, 0.35); g.glow(260, 260, 380, glow, 0.18)
            if stars { for i in 0..<150 { let k = Double(i), y = rnd(k, 2) * 380; g.fillStyle(0xffffff, (0.25 + 0.75 * rnd(k, 4)) * (1 - y / 400)); g.fillCircle(rnd(k, 1) * 1280, y, 0.6 + rnd(k, 3) * 1.3) } }
            g.glow(1000, 150, 170, disc, 0.6)
            g.fillStyle(mix(disc, 0xffffff, 0.35)); g.fillCircle(1000, 150, 52)
        }
    }
}
