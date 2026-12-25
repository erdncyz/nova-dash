import CoreGraphics
import Foundation
import NovaCore

/// Small shared pictures: power-up icons, item box, particles.
public enum IconArt {
    public static func color(_ k: ItemKind) -> Int {
        switch k { case .comet: 0x4ef0ff; case .bomb: 0xc58bff; case .timefreeze: 0x9fe8ff; case .ice: 0x5ef7ff; case .shield: 0xffe066 }
    }

    public static func item(_ k: ItemKind, scale: Double = 4) -> CGImage {
        Gfx.image(80, 80, scale: scale) { g in
            g.glow(40, 40, 40, color(k), 0.7)
            switch k {
            case .comet:
                g.c.saveGState()
                g.beginPath(); g.moveTo(6, 72); g.lineTo(38, 24); g.lineTo(58, 44); g.c.closePath(); g.c.clip()
                g.linear([(0, 0xff6fd8, 0), (0.5, 0x4ef0ff, 0.8), (1, 0xffffff, 1)], from: (8, 70), to: (48, 34))
                g.c.restoreGState()
                g.fillStyle(0xffffff); g.fillCircle(49, 32, 15); g.fillStyle(0x9ff8ff); g.fillCircle(45, 36, 8)
                drawStar(g, 53, 28, 7, 3, 0x4ef0ff)
            case .bomb:
                g.lineStyle(3, 0xc58bff, 0.6); g.strokeCircle(40, 40, 31)
                g.lineStyle(3, 0xc58bff, 0.95); g.strokeCircle(40, 40, 22)
                g.fillStyle(0x7d4dff); g.fillCircle(40, 40, 15); g.fillStyle(0xffffff, 0.85); g.fillCircle(35, 35, 4.5)
            case .ice: flake(g, 40, 40, 28, 0xf2feff, 5.5)
            case .timefreeze:
                g.fillStyle(0x12305a, 0.7); g.fillCircle(40, 40, 27)
                g.lineStyle(5, 0xffffff); g.strokeCircle(40, 40, 27)
                g.lineStyle(5, 0x9fe8ff); g.lineBetween(40, 40, 40, 22); g.lineBetween(40, 40, 52, 46)
                g.fillStyle(0xffffff); g.fillCircle(40, 40, 4); flake(g, 63, 17, 11, 0xe8fdff, 3.5)
            case .shield:
                let p = [(40.0, 11.0), (64, 20), (62, 45), (40, 69), (18, 45), (16, 20)]
                g.fillStyle(0xd99a1a); g.fillPoly(p.map { ($0.0, $0.1 + 3) }); g.fillStyle(0xffe066); g.fillPoly(p)
                g.fillStyle(0xffffff, 0.55); g.fillPoly([(40, 17), (58, 24), (56, 43), (40, 61)])
            }
        }
    }

    static func flake(_ g: Gfx, _ cx: Double, _ cy: Double, _ r: Double, _ col: Int, _ w: Double) {
        g.lineStyle(w, col)
        for i in seq(0, 6) {
            let a = i * Double.pi / 3, bx = cx + cos(a) * r * 0.6, by = cy + sin(a) * r * 0.6
            g.lineBetween(cx, cy, cx + cos(a) * r, cy + sin(a) * r)
            for s in [-0.7, 0.7] { g.lineBetween(bx, by, bx + cos(a + s) * r * 0.32, by + sin(a + s) * r * 0.32) }
        }
    }

    public static func box(scale: Double = 3) -> CGImage {
        Gfx.image(72, 72, scale: scale) { g in
            g.glow(36, 36, 36, 0xffe066, 0.75)
            g.c.saveGState()
            g.c.addPath(CGPath(roundedRect: CGRect(x: 13, y: 13, width: 46, height: 46), cornerWidth: 12, cornerHeight: 12, transform: nil)); g.c.clip()
            g.linear([(0, 0x5a3fd0, 1), (1, 0x24185a, 1)], from: (13, 13), to: (59, 59))
            g.fillStyle(0xffffff, 0.18); g.fillEllipse(30, 16, 50, 18)
            g.c.restoreGState()
            g.lineStyle(3.5, 0xffe066); g.strokeRoundedRect(13, 13, 46, 46, 12)
            g.lineStyle(5.5, 0xffe066); g.beginPath(); g.arc(36, 30, 7, .pi, .pi * 2.35); g.lineTo(36, 39); g.strokePath()
            g.fillStyle(0xffe066); g.fillCircle(36, 48.5, 3.4)
        }
    }

    public static func dot() -> CGImage { Gfx.image(16, 16, scale: 2) { $0.fillStyle(0xffffff); $0.fillCircle(8, 8, 8) } }
    public static func soft() -> CGImage { Gfx.image(64, 64, scale: 2) { $0.glow(32, 32, 32, 0xffffff, 1) } }
    public static func spark() -> CGImage { Gfx.image(24, 24, scale: 3) { drawStar($0, 12, 12, 12, 4.4, 0xffffff) } }
    public static func arrow() -> CGImage {
        Gfx.image(40, 40, scale: 3) { g in g.lineStyle(7, 0xffffff); g.beginPath(); g.moveTo(12, 7); g.lineTo(27, 20); g.lineTo(12, 33); g.strokePath() }
    }
    public static func ring() -> CGImage { Gfx.image(256, 256, scale: 2) { $0.lineStyle(9, 0xffffff); $0.strokeCircle(128, 128, 122); $0.lineStyle(22, 0xffffff, 0.18); $0.strokeCircle(128, 128, 114) } }
    public static func bubble() -> CGImage {
        Gfx.image(96, 96, scale: 3) { g in
            g.fillStyle(0xffe066, 0.13); g.fillCircle(48, 48, 42); g.lineStyle(4, 0xffe066, 0.9); g.strokeCircle(48, 48, 42)
            g.lineStyle(4, 0xffffff, 0.8); g.beginPath(); g.arc(48, 48, 34, 3.5, 4.4); g.strokePath()
        }
    }
    public static func iceBlock() -> CGImage {
        Gfx.image(68, 80, scale: 3) { g in
            g.fillStyle(0xbff6ff, 0.42); g.fillRoundedRect(4, 4, 60, 72, 12); g.lineStyle(3, 0xffffff, 0.95); g.strokeRoundedRect(4, 4, 60, 72, 12)
            g.lineStyle(5, 0xffffff, 0.75); g.lineBetween(14, 16, 14, 40); g.lineBetween(23, 14, 23, 24)
        }
    }
    public static func flag() -> CGImage {
        Gfx.image(110, 200, scale: 2) { g in
            g.fillStyle(0xdfe6f5); g.fillRoundedRect(94, 4, 7, 196, 3); g.fillStyle(0xffe066); g.fillCircle(97.5, 7, 7)
            for r in 0..<4 { for c in 0..<6 { g.fillStyle((r + c) % 2 == 0 ? 0xffffff : 0xff4f6e); g.fillRect(4 + Double(c) * 15, 16 + Double(r) * 14, 15.3, 14.3) } }
        }
    }
}
