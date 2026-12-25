import Foundation

/// Building blocks of an out-and-back course.
public enum Piece: Sendable {
    case flat, stairsUp, stairsDown, climb, drop, liftUp, liftDown
    case gap, islands, bounceGap, geyserGap, pool, lowgRoom, windRun, moverRun
    case spikeRun, pyramid, trench
}

enum FlatFeature: Sendable { case pit, block, slow, boost, bounce }

struct CourseOptions {
    var interior: Bool
    var pieces: [Piece]
    /// Difficulty, 0...1.
    var d: Double
    var startRow: Int?
    var flatMix: [(FlatFeature, Double)]
    var mover: Mover.Kind
    /// Narrower gaps on ice.
    var slippery: Bool
}

/// Lays pieces out left to right. The order of random draws defines the course,
/// so reordering any `rng` call here changes every level in the game.
struct CourseBuilder {
    private static let H = 36
    private static let maxW = 700
    private static let clear = 7

    private let o: CourseOptions
    private var rng: RNG
    private var grid = [UInt8](repeating: 0, count: maxW * H)
    private var surf = [Int](repeating: -1, count: maxW)
    private var safe = [Bool](repeating: false, count: maxW)
    private var turns: [TurnZone] = [], winds: [Wind] = [], water: [TRect] = [], lowG: [TRect] = []
    private var boosts: [TRect] = [], movers: [Mover] = [], shafts: [TPoint] = [], path: [TPoint] = []
    private var x = 0
    private var f: Int

    private var H: Int { Self.H }
    private var maxW: Int { Self.maxW }
    private var clear: Int { Self.clear }
    private var minF: Int { o.interior ? clear + 2 : 9 }
    private var maxF: Int { H - 5 }

    static func build(_ o: CourseOptions, rng: RNG) -> Level {
        var b = CourseBuilder(o, rng)
        return b.run()
    }

    private init(_ o: CourseOptions, _ rng: RNG) { self.o = o; self.rng = rng; f = o.startRow ?? 22 }

    // MARK: Grid helpers

    private mutating func set(_ x: Int, _ y: Int, _ v: Tile) {
        if x >= 0, x < maxW, y >= 0, y < H { grid[y * maxW + x] = v.rawValue }
    }
    private mutating func fill(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ v: Tile) {
        guard y0 <= y1, x0 <= x1 else { return }
        for y in y0...y1 { for x in x0...x1 { set(x, y, v) } }
    }
    private mutating func ceiling(_ x: Int, _ row: Int) { if o.interior { fill(x, 0, x, max(0, row), .solid) } }
    private mutating func ground(_ x: Int, _ f: Int, _ isSafe: Bool = true) {
        fill(x, f, x, H - 1, .solid); ceiling(x, f - clear)
        surf[x] = f; safe[x] = isSafe
    }
    /// Bottomless outdoors, a hazard pit indoors (or when asked).
    private mutating func hole(_ x: Int, _ f: Int, hazard: Bool? = nil) {
        if hazard ?? o.interior { set(x, f + 1, .lava); fill(x, f + 2, x, H - 1, .solid) }
        ceiling(x, f - clear)
        surf[x] = -1
    }
    private mutating func pt(_ x: Double, _ y: Int) { path.append(TPoint(x: x, y: Double(y))) }
    private func canUp(_ h: Int) -> Bool { f - h >= minF }
    private func canDown(_ h: Int) -> Bool { f + h <= maxF }

    // MARK: Pieces

    private mutating func flatFeatures(_ x0: Int, _ len: Int) {
        let mix = o.flatMix.filter { $0.1 > 0 }
        guard !mix.isEmpty else { return }
        var c = x0 + 3, lastEnd = x0 - 20
        while c < x0 + len - 4 {
            let sum = mix.reduce(0) { $0 + $1.1 }
            var r = rng.next() * sum, kind = mix[0].0
            for (k, w) in mix { r -= w; if r <= 0 { kind = k; break } }
            var w = 1
            // a bounce needs clear landing both ways
            if kind == .bounce, c - lastEnd < 9 || c + 10 > x0 + len { kind = .block }
            switch kind {
            case .pit:
                w = min(o.slippery ? 2 : 3, 1 + Int(floor(rng.next() * (1.5 + 2 * o.d))))
                if c + w > x0 + len - 4 { return }
                for i in 0..<w { fill(c + i, 0, c + i, H - 1, .empty); hole(c + i, f, hazard: true) }
            case .block:
                w = rng.int(1, 2)
                let h = rng.next() < 0.25 + 0.4 * o.d ? 2 : 1
                fill(c, f - h, c + w - 1, f - 1, .solid)
                for i in 0..<w { surf[c + i] = f - h; safe[c + i] = false }
            case .slow:
                w = rng.int(3, 5)
                if c + w > x0 + len - 3 { return }
                fill(c, f, c + w - 1, f, .slow)
            case .boost:
                w = 3; boosts.append(TRect(c, f - 1, w, 1))
            case .bounce:
                w = 2; fill(c, f, c + 1, f, .bounce)
            }
            for i in -1...w { safe[c + i] = false }
            lastEnd = c + w
            c += w + rng.int(4, 7) - Int((2 * o.d + 0.5).rounded(.down)) + (kind == .bounce ? 6 : 0)
        }
    }

    private mutating func flat(_ len: Int, features: Bool = true) {
        let x0 = x
        for i in 0..<len { ground(x + i, f) }
        if features, len >= 9 { flatFeatures(x0, len) }
        x += len
        pt(Double(x) - 0.5, f - 1)
    }

    private mutating func stairs(_ n: Int, up: Bool) {
        guard n > 0 else { return }
        for _ in 0..<n {
            if up ? !canUp(1) : !canDown(1) { break }
            let sw = rng.int(2, 3)
            f += up ? -1 : 1
            for i in 0..<sw { ground(x + i, f, false) }
            pt(Double(x) + 0.5, f - 1)
            x += sw
            pt(Double(x) - 0.5, f - 1)
        }
    }

    /// Wall-jump chimney outbound, straight fall coming back. `lift` swaps the climb for a beam.
    private mutating func climb(_ h: Int, lift: Bool) {
        ground(x, f, false)
        if o.interior { fill(x, 0, x, f - 4, .solid) } else { fill(x, f - h - 1, x, f - 4, .solid) }
        for i in 1...2 {
            ground(x + i, f, false); fill(x + i, 0, x + i, H, .empty)
            fill(x + i, f, x + i, H - 1, .solid); ceiling(x + i, f - h - clear)
        }
        pt(Double(x + 2), f - 1)
        turns.append(TurnZone(r: TRect(x + 1, f - h - 3, 2, 3), dir: 1, air: true, phase: 1))
        // the chute starts at the pillar top, so a high jump can clear the pillar
        turns.append(TurnZone(r: o.interior ? TRect(x + 1, f - h - 7, 2, h + 7) : TRect(x + 1, f - h - 1, 2, h + 1), dir: 0, air: true, phase: -1))
        if lift { winds.append(Wind(r: TRect(x + 1, f - h - 2, 2, h + 2), fx: 0, fy: -3600, phase: 1)) }
        shafts.append(TPoint(x: Double(x + 2), y: Double(f - 2)))
        shafts.append(TPoint(x: Double(x + 2), y: Double(f - (h + 1) / 2 - 1)))
        f -= h
        pt(Double(x + 2), f - 1)
        x += 3
        pt(Double(x) + 0.5, f - 1)
    }

    /// Straight fall outbound, chimney (or beam lift) coming back.
    private mutating func drop(_ h: Int, lift: Bool) {
        let top = f
        for i in 0..<2 {
            fill(x + i, 0, x + i, H - 1, .empty); fill(x + i, top + h, x + i, H - 1, .solid)
            ceiling(x + i, top - clear); surf[x + i] = top + h
        }
        fill(x + 2, top + h, x + 2, H - 1, .solid)
        if o.interior { fill(x + 2, 0, x + 2, top + h - 4, .solid) } else { fill(x + 2, top - 1, x + 2, top + h - 4, .solid) }
        surf[x + 2] = top + h
        pt(Double(x + 1), top - 1)
        turns.append(TurnZone(r: o.interior ? TRect(x, top - 7, 2, h + 7) : TRect(x, top - 1, 2, h + 1), dir: 0, air: true, phase: 1))
        turns.append(TurnZone(r: TRect(x, top - 3, 2, 3), dir: -1, air: true, phase: -1))
        if lift { winds.append(Wind(r: TRect(x, top - 2, 2, h + 2), fx: 0, fy: -3600, phase: -1)) }
        f = top + h
        pt(Double(x + 1), f - 1)
        x += 3
        pt(Double(x) + 0.5, f - 1)
    }

    private mutating func gap(_ w: Int) {
        flat(3, features: false)
        for i in 0..<w { hole(x + i, f) }
        x += w
        flat(3, features: false)
    }

    private mutating func islands(_ n: Int) {
        flat(3, features: false)
        for _ in 0..<n {
            let g = rng.int(2, o.slippery ? 2 : 3)
            for i in 0..<g { hole(x + i, f) }
            x += g
            let dy = rng.int(-1, 1)
            if dy < 0, canUp(1) { f -= 1 } else if dy > 0, canDown(1) { f += 1 }
            let w = rng.int(3, 6)
            for i in 0..<w {
                if o.interior { ground(x + i, f, false) } else { fill(x + i, f, x + i, f + 1, .solid); surf[x + i] = f }
            }
            pt(Double(x) + 0.5, f - 1); x += w; pt(Double(x) - 0.5, f - 1)
        }
        flat(4, features: false)
    }

    private mutating func bounceGap() {
        flat(12, features: false)
        let gw = o.interior ? 3 : 5
        fill(x - 2, f, x - 1, f, .bounce); safe[x - 2] = false; safe[x - 1] = false
        for i in 0..<gw { hole(x + i, f) }
        x += gw
        for i in 0..<2 { ground(x + i, f, false); set(x + i, f, .bounce) }
        x += 2
        flat(12, features: false)
    }

    /// Hazard pool cut into the floor, `w` columns wide.
    private mutating func hazardFloor(_ w: Int) {
        for i in 0..<w { ground(x + i, f, false); set(x + i, f, .empty); set(x + i, f + 1, .lava); surf[x + i] = -1 }
    }

    private mutating func geyserGap() {
        flat(3, features: false)
        let w = rng.int(5, 7)
        hazardFloor(w)
        winds.append(Wind(r: TRect(x, f - 6, w, 7), fx: 0, fy: -3300))
        x += w
        flat(4, features: false)
    }

    private mutating func pool() {
        flat(3, features: false)
        let w = rng.int(9, 12), depth = 4
        for i in 0..<w { ground(x + i, f + depth, false); ceiling(x + i, f - clear) }
        water.append(TRect(x - 1, f - 1, w + 2, depth + 1))
        pt(Double(x) + 0.5, f + depth - 1); x += w; pt(Double(x) - 0.5, f + depth - 1)
        flat(4, features: false)
    }

    private mutating func lowgRoom() {
        flat(3, features: false)
        let w = rng.int(6, 8), hh = o.interior ? clear - 1 : 10
        lowG.append(TRect(x - 3, f - hh, w + 6, hh))
        hazardFloor(w)
        x += w
        flat(4, features: false)
    }

    private mutating func windRun() {
        let len = rng.int(13, 17), x0 = x
        flat(len, features: false)
        let sign: Double = rng.next() < 0.5 ? -1 : 1
        winds.append(Wind(r: TRect(x0 + 1, f - 7, len - 2, 7), fx: sign * (90 + 40 * o.d), fy: 0))
        set(x0 + (len >> 1), f - 1, .solid)
    }

    private mutating func moverRun() {
        let len = rng.int(16, 22), x0 = x
        flat(len, features: false)
        let train = o.mover == .train
        let w = train ? 4 : 1.3, hh = train ? 1.4 : 1.3
        let period = (train ? 5.5 : 4) - 1.2 * o.d + rng.next()
        let offset = rng.next() * 6
        movers.append(Mover(x0: Double(x0 + 1), x1: Double(x0 + len - 1) - w, y: Double(f) - hh, w: w, h: hh, period: period, offset: offset, kind: o.mover))
        for i in 0..<len { safe[x0 + i] = false }
    }

    private mutating func spikeRun() {
        let len = rng.int(14, 18), x0 = x
        flat(len, features: false)
        var c = x0 + 3
        while c < x0 + len - 3 {
            set(c, f, .empty); set(c, f + 1, .lava); surf[c] = -1
            safe[c - 1] = false; safe[c] = false; safe[c + 1] = false
            c += rng.int(4, 6)
        }
    }

    private mutating func pyramid() {
        let n = min(rng.int(3, 5), f - minF)
        stairs(n, up: true); flat(rng.int(4, 6), features: false); stairs(n, up: false)
    }

    private mutating func trench() {
        let n = min(rng.int(2, 3), maxF - f)
        stairs(n, up: false); flat(rng.int(10, 14)); stairs(n, up: true)
    }

    // MARK: Assembly

    private mutating func run() -> Level {
        fill(0, 0, 0, H - 1, .solid)
        for c in 1..<18 { ground(c, f) }
        x = 18
        pt(1.5, f - 1)

        for p in o.pieces {
            if x > maxW - 60 { break }
            let h = rng.int(5, 7), lh = rng.int(8, 10)
            switch p {
            case .flat: flat(rng.int(9, 13))
            case .stairsUp: let up = canUp(2); stairs(rng.int(3, 5), up: up); flat(4, features: false)
            case .stairsDown: let down = canDown(2); stairs(rng.int(3, 5), up: !down); flat(4, features: false)
            case .climb:
                flat(5, features: false)
                if canUp(h) { climb(h, lift: false) } else { drop(h, lift: false) }
                flat(6, features: false)
            case .drop:
                flat(5, features: false)
                if canDown(h) { drop(h, lift: false) } else { climb(h, lift: false) }
                flat(6, features: false)
            case .liftUp:
                flat(5, features: false)
                if canUp(lh) { climb(lh, lift: true) } else if canDown(lh) { drop(lh, lift: true) } else { climb(h, lift: true) }
                flat(6, features: false)
            case .liftDown:
                flat(5, features: false)
                if canDown(lh) { drop(lh, lift: true) } else if canUp(lh) { climb(lh, lift: true) } else { drop(h, lift: true) }
                flat(6, features: false)
            case .gap: gap(min(o.slippery ? 2 : 4, 2 + Int(floor(rng.next() * (1 + 2 * o.d)))))
            case .islands: islands(rng.int(2, 4))
            case .bounceGap: bounceGap()
            case .geyserGap: geyserGap()
            case .pool: pool()
            case .lowgRoom: lowgRoom()
            case .windRun: windRun()
            case .moverRun: moverRun()
            case .spikeRun: spikeRun()
            case .pyramid: pyramid()
            case .trench: trench()
            }
        }
        // far end: turnaround area and back wall
        flat(12, features: false)
        let endX = x
        fill(endX, 0, endX + 1, H - 1, .solid)
        return finish(width: endX + 2, turnColumn: endX - 6)
    }

    private func finish(width W: Int, turnColumn T: Int) -> Level {
        // the same gates count on the way out and on the way back
        var gates: [Int] = [], last = 14
        for c in 24..<max(24, T - 14) where c - last >= 22 {
            if (-2...2).allSatisfy({ safe[c + $0] && surf[c + $0] == surf[c] }) { gates.append(c); last = c }
        }
        func cp(_ c: Int, _ dir: Int, turn: Bool = false) -> Checkpoint {
            Checkpoint(r: TRect(c, surf[c] - 9, 1, 9), spawnX: Double(c) + 0.5 + Double(dir) * 1.2, spawnFeet: Double(surf[c]), dir: dir, turn: turn)
        }
        var items: [TPoint] = [], lastItem = 16
        for c in 22..<max(22, T - 4) {
            if c - lastItem < 17 || !safe[c] || surf[c] < 0 || gates.contains(where: { abs($0 - c) < 3 }) { continue }
            items.append(TPoint(x: Double(c) + 0.5, y: Double(surf[c]) - 2.6)); lastItem = c
        }
        var g2 = [UInt8](repeating: 0, count: W * H)
        for y in 0..<H { for x in 0..<W { g2[y * W + x] = grid[y * maxW + x] } }
        // over void columns, die a few rows under the lowest nearby floor
        var kill = [Int](repeating: H, count: W)
        for c in 0..<W where g2[(H - 1) * W + c] == 0 {
            let lo = surf[max(0, c - 8)...min(W - 1, c + 8)].max() ?? -1
            if lo >= 0 { kill[c] = min(H, lo + 3) }
        }
        let l = Level(w: W, h: H, grid: g2)
        l.lowG = lowG; l.turns = turns; l.boosts = boosts; l.items = items; l.path = path
        l.checkpoints = [cp(14, 1, turn: true)] + gates.map { cp($0, 1) } + [cp(T, -1, turn: true)] + gates.reversed().map { cp($0, -1) }
        let f0 = Double(o.startRow ?? 22)
        l.starts = [12.2, 11.2, 10.2, 9.2, 8.2, 7.2].map { (x: $0, feet: f0) }
        l.shafts = shafts; l.water = water; l.winds = winds; l.movers = movers
        l.interior = o.interior; l.course = true; l.killRow = kill
        return l
    }
}
