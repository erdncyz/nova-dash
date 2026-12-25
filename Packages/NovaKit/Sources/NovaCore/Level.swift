import Foundation

public enum Tile: UInt8, Sendable {
    case empty = 0
    case solid = 1
    case lava = 2
    /// Solid, launches racers up (jelly, mushroom, crystal).
    case bounce = 3
    /// Solid, slows running (caramel, sand, mud).
    case slow = 4

    public var isSolid: Bool { self == .solid || self == .bounce || self == .slow }
}

public enum WorldKey: String, Codable, Sendable, CaseIterable {
    case space, station, candy, forest, ice, pyramid, sea, metro, golf, volcano, core
}

/// Rectangle in tile units.
public struct TRect: Sendable, Equatable {
    public var x: Double, y: Double, w: Double, h: Double
    public init(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }
    init(_ x: Int, _ y: Int, _ w: Int, _ h: Int) { self.init(Double(x), Double(y), Double(w), Double(h)) }

    public func contains(px: Double, py: Double) -> Bool {
        let tx = px / TILE, ty = py / TILE
        return tx >= x && tx < x + w && ty >= y && ty < y + h
    }
}

public struct TPoint: Sendable, Equatable {
    public var x: Double, y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// Air current. `fx` pushes sideways, `fy` is a vertical acceleration (negative = up).
public struct Wind: Sendable {
    public var r: TRect, fx: Double, fy: Double
    /// Only active while racing in this direction (0 = always).
    public var phase = 0
}

/// Obstacle that travels back and forth and knocks racers over.
public struct Mover: Sendable {
    public enum Kind: Sendable { case train, ball }
    public struct Frame { public var x, y, w, h, dir: Double }
    public var x0: Double, x1: Double, y: Double, w: Double, h: Double, period: Double, offset: Double, kind: Kind

    public func frame(at time: Double) -> Frame {
        let t = ((time + offset) / period).truncatingRemainder(dividingBy: 1)
        let u = t < 0.5 ? t * 2 : 2 - t * 2
        let x = x0 + (x1 - x0) * (0.5 - 0.5 * cos(u * .pi))
        let s: Double = x1 > x0 ? 1 : x1 < x0 ? -1 : 0
        return Frame(x: x * TILE, y: y * TILE, w: w * TILE, h: h * TILE, dir: t < 0.5 ? s : -s)
    }
}

/// Sets the running direction on entry. `dir` 0 is a chute: straight fall, no running.
public struct TurnZone: Sendable {
    public var r: TRect, dir: Int, air: Bool, phase = 0
}

public struct Checkpoint: Sendable {
    public var r: TRect, spawnX: Double, spawnFeet: Double
    /// Travel direction after crossing (also the respawn direction).
    public var dir: Int
    /// Flip the racer when crossed (start line and far flag).
    public var turn = false
}

public final class Level: @unchecked Sendable {
    public let w: Int, h: Int
    public let grid: [UInt8]
    public var lowG: [TRect] = []
    public var turns: [TurnZone] = []
    public var boosts: [TRect] = []
    public var checkpoints: [Checkpoint] = []
    /// Item box centres, tile coordinates.
    public var items: [TPoint] = []
    /// Racing line, tile coordinates.
    public var path: [TPoint] = []
    public var starts: [(x: Double, feet: Double)] = []
    public var accelMul = 1.0
    public var shafts: [TPoint] = []
    public var water: [TRect] = []
    public var winds: [Wind] = []
    public var movers: [Mover] = []
    public var interior = false
    /// Out-and-back course (as opposed to a closed loop).
    public var course = false
    /// Per column: falling below this row counts as a death.
    public var killRow: [Int] = []

    public init(w: Int, h: Int, grid: [UInt8]) { self.w = w; self.h = h; self.grid = grid }

    @inline(__always)
    public func tile(_ tx: Int, _ ty: Int) -> Tile {
        if ty >= h { return .empty }
        if tx < 0 || ty < 0 || tx >= w { return .solid }
        return Tile(rawValue: grid[ty * w + tx]) ?? .empty
    }

    @inline(__always)
    public func tileAt(px: Double, py: Double) -> Tile { tile(Int(floor(px / TILE)), Int(floor(py / TILE))) }

    public private(set) lazy var racingLine = RacingLine(self)
    /// Checkpoint positions along the racing line.
    public private(set) lazy var checkpointS: [Double] = checkpoints.map {
        racingLine.project($0.spawnX * TILE, ($0.spawnFeet - 1) * TILE)
    }
    /// The same on the real, open line of an out-and-back course.
    private(set) lazy var courseS: [Double] = checkpoints.map {
        racingLine.project($0.spawnX * TILE, ($0.spawnFeet - 1) * TILE, open: true)
    }
}

/// Precomputed racing-line lengths, used to rank racers.
public struct RacingLine: Sendable {
    public struct Segment: Sendable { public var ax, ay, bx, by, len, s0: Double }
    public private(set) var segs: [Segment] = []
    public private(set) var total = 0.0

    init(_ l: Level) {
        let pts = l.path.map { TPoint(x: $0.x * TILE, y: $0.y * TILE) }
        for (i, a) in pts.enumerated() {
            let b = pts[(i + 1) % pts.count]
            let len = hypot(b.x - a.x, b.y - a.y)
            segs.append(Segment(ax: a.x, ay: a.y, bx: b.x, by: b.y, len: len, s0: total))
            total += len
        }
    }

    /// `open` leaves out the segment that joins the end to the start; out-and-back courses have no such stretch.
    public func project(_ x: Double, _ y: Double, open: Bool = false) -> Double {
        var best = Double.infinity, bestS = 0.0
        for g in open ? segs.dropLast() : segs[...] where g.len > 0 {
            let dx = g.bx - g.ax, dy = g.by - g.ay
            let t = max(0, min(1, ((x - g.ax) * dx + (y - g.ay) * dy) / (g.len * g.len)))
            let qx = g.ax + dx * t - x, qy = g.ay + dy * t - y
            let d = qx * qx + qy * qy
            if d < best { best = d; bestS = g.s0 + g.len * t }
        }
        return bestS
    }
}

public struct Theme: Sendable {
    public var skyTop, skyBottom, neb1, neb2, planet, planetShade, ring: Int
    public var tile, tileDeep, tileFace, edge, edgeLight, under, side: Int
    public var hazard, hazardTop, zone: Int
    public var slow = 0xe0952e, bounce = 0x4ef0a0, water = 0x2fa8ff
}

public struct LevelDef: @unchecked Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var planet: String
    public var world: WorldKey
    public var desc: String
    public var laps: Int
    public var level: Level
    public var botSkill: (Double, Double)
    public var botSpeed: (Double, Double)
    public var theme: Theme
}
