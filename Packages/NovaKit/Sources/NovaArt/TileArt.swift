import CoreGraphics
import Foundation
import NovaCore

/// Flat overview of a course.
public struct TileArt: @unchecked Sendable {
    let def: LevelDef
    private var L: Level { def.level }
    private var th: Theme { def.theme }

    public init(_ def: LevelDef) { self.def = def }

    private func open(_ x: Int, _ y: Int) -> Bool { L.tile(x, y) == .empty }

    /// Small overview of the course for the level cards.
    public func miniMap(width: Double, height: Double, scale: Double) -> CGImage {
        let sx = width / Double(L.w), sy = height / Double(L.h)
        return Gfx.image(width, height, scale: scale) { g in
            g.c.setShouldAntialias(false)
            for y in 0..<L.h { for x in 0..<L.w {
                let t = L.tile(x, y)
                guard t != .empty else { continue }
                let top = y > 0 && open(x, y - 1)
                g.fillStyle(t == .lava ? th.hazard : t == .bounce ? th.bounce : top ? th.edge : th.tile, top || t == .lava ? 1 : 0.8)
                g.fillRect(Double(x) * sx, Double(y) * sy, sx, sy)
            } }
            g.fillStyle(th.water, 0.6)
            for w in L.water { g.fillRect(w.x * sx, w.y * sy, w.w * sx, w.h * sy) }
        }
    }
}
