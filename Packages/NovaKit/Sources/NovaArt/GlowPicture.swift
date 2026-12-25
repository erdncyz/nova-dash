import CoreGraphics
import Foundation

/// Small pictures used on 3D props.
public enum GlowPicture {
    public static func image(_ color: Int) -> CGImage { Gfx.image(128, 128) { g in g.glow(64, 64, 64, color, 1) } }
    public static func space() -> CGImage {
        Gfx.image(256, 256, opaque: true) { g in
            g.linear([(0, 0x0a0e2a, 1), (1, 0x2a1a5a, 1)], from: (0, 0), to: (256, 256))
            g.glow(70, 80, 110, 0x5a4fe0, 0.5)
            for i in 0..<70 { let k = Double(i); g.fillStyle(0xffffff, 0.4 + 0.6 * rnd(k, 1)); g.fillCircle(rnd(k, 2) * 256, rnd(k, 3) * 256, 0.7 + rnd(k, 4) * 1.4) }
            g.glow(172, 160, 70, 0x9fe8ff, 0.5)
            g.fillStyle(0x58c8f0); g.fillCircle(172, 160, 38); g.fillStyle(0x3a8ad0, 0.7); g.fillEllipse(180, 170, 50, 20); g.fillStyle(0xffffff, 0.35); g.fillEllipse(160, 146, 34, 14)
        }
    }
    public static func poster(_ k: Int) -> CGImage {
        Gfx.image(330, 224, opaque: true) { g in
            let c = [0xff4f6e, 0x18b8d8, 0x7a5cff, 0x34b86a][k]
            g.linear([(0, mix(c, 0xffffff, 0.25), 1), (1, shade(c, 0.6), 1)], from: (0, 0), to: (330, 224))
            g.fillStyle(0xffffff, 0.16); g.fillCircle(270, 40, 90); g.fillCircle(40, 210, 70)
            switch k {
            case 0: g.fillStyle(0xffffff); g.fillCircle(100, 112, 46); g.fillStyle(c); g.fillCircle(100, 112, 24); g.fillStyle(0xffffff); for y in [80.0, 110, 140] { g.fillRoundedRect(180, y, y == 110 ? 80 : 110, 14, 7) }
            case 1: g.fillStyle(0xffe066); g.fillCircle(230, 80, 38); g.fillStyle(0xffffff, 0.95); g.fillTriangle(20, 200, 110, 70, 200, 200); g.fillStyle(0xe8f8ff); g.fillTriangle(130, 200, 210, 110, 300, 200)
            case 2: g.fillStyle(0xffffff); g.fillTriangle(60, 170, 120, 40, 150, 130); g.fillTriangle(120, 190, 190, 60, 140, 60); g.fillStyle(0xffe066); g.fillCircle(250, 112, 34)
            default: g.fillStyle(0xffffff); g.fillRoundedRect(60, 60, 210, 90, 26); g.fillStyle(c); for x in [82.0, 146, 210] { g.fillRoundedRect(x, 78, 44, 32, 8) }; g.fillStyle(0x22304a); g.fillCircle(110, 156, 16); g.fillCircle(220, 156, 16)
            }
        }
    }
    /// Soft white dot, spark and streak for particles.
    public static func dot() -> CGImage { IconArt.dot() }
    public static func soft() -> CGImage { IconArt.soft() }
    public static func spark() -> CGImage { IconArt.spark() }
}
