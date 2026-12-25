import Foundation

/// A planet: its look, its own obstacle pieces and its moving hazard.
public struct World: Sendable {
    public var key: WorldKey, name: String, hazard: String, blurb: String
    public var interior: Bool, mover: Mover.Kind, moverName: String
    /// Pieces drawn at random, and pieces every level of this world gets.
    var pool: [Piece], signature: [Piece]
    var flatMix: [(FlatFeature, Double)]
    var names: [String]
    public var theme: Theme
    var accelMul = 1.0
    var startRow: Int?
    /// Name slots (0...3) that get a wind section.
    var windIn: [Int] = []

    /// Short label for tight spaces.
    public var shortName: String {
        [" Gezegeni", "Dünyanın ", " Planet", "Egyptian ", "Center of the "].reduce(name) { $0.replacingOccurrences(of: $1, with: "") }
    }
}

public enum Levels {
    public static let perWorld = 3
    public static let all: [LevelDef] = (0..<worlds.count * perWorld).map { generate(world: $0 / perWorld, index: $0 % perWorld) }
    public static func world(of level: Int) -> World { worlds[level / perWorld] }

    /// Which of a world's four authored names and wind slots each level uses.
    private static let slots = [0, 1, 3]
    /// Seed tweaks for courses that bots could not finish with the default seed.
    private static let seedFix = [7: 101]

    static func generate(world wi: Int, index k: Int) -> LevelDef {
        let wd = worlds[wi]
        let g = wi * perWorld + k, slot = slots[k]
        let d = Double(g) / Double(worlds.count * perWorld - 1)
        var rng = RNG(5000 + g * 7919 + (seedFix[g] ?? 0))
        let count = 3 + (slot + 1) / 2 + wi / 4
        var pieces = wd.signature
        while pieces.count < count { pieces.append(wd.pool[Int(floor(rng.next() * Double(wd.pool.count)))]) }
        if wd.windIn.contains(slot) { pieces.append(.windRun) }
        // shuffle, then break up identical neighbours
        for i in stride(from: pieces.count - 1, to: 0, by: -1) { pieces.swapAt(i, Int(floor(rng.next() * Double(i + 1)))) }
        for i in 1..<pieces.count where pieces[i] == pieces[i - 1] {
            if let j = pieces.indices.first(where: { $0 > i && pieces[$0] != pieces[i] }) { pieces.swapAt(i, j) }
        }
        var seq: [Piece] = []
        for (i, p) in pieces.enumerated() {
            seq.append(p)
            if i < pieces.count - 1, rng.next() < 0.3 { seq.append(.flat) }
        }
        let level = CourseBuilder.build(
            CourseOptions(interior: wd.interior, pieces: seq, d: d, startRow: wd.startRow, flatMix: wd.flatMix, mover: wd.mover, slippery: wd.accelMul < 1), rng: rng)
        level.accelMul = wd.accelMul

        var feats: [String] = []
        for p in seq {
            guard let t = p == .moverRun ? wd.moverName : featureName[p], !feats.contains(t) else { continue }
            feats.append(t)
        }
        return LevelDef(
            id: g, name: wd.names[slot], planet: wd.name, world: wd.key, desc: L("Bu parkurda: ", "On this track: ") + feats.prefix(4).joined(separator: ", ") + ".",
            laps: level.w >= 160 ? 1 : level.w < 90 ? 3 : 2, level: level,
            botSkill: (0.3 + 0.5 * d, 0.6 + 0.4 * d), botSpeed: (0.86 + 0.1 * d, 0.93 + 0.08 * d), theme: wd.theme)
    }

    private static let featureName: [Piece: String] = [
        .climb: L("baca tırmanışı", "a chimney climb"), .drop: L("derin düşüş", "a deep drop"), .liftUp: L("ışın asansörü", "a beam lift"), .liftDown: L("ışın asansörü", "a beam lift"), .islands: L("uçan adalar", "floating islands"),
        .bounceGap: L("zıplatıcıyla uçurum", "a trampoline gap"), .geyserGap: L("gayzerler", "geysers"), .pool: L("yüzme havuzu", "a swimming pool"), .lowgRoom: L("yerçekimsiz oda", "a zero-gravity room"),
        .windRun: L("rüzgâr", "wind"), .spikeRun: L("tuzak koridoru", "a trap corridor"), .pyramid: L("basamaklı tepe", "a stepped hill"), .trench: L("hendek", "a trench"), .gap: L("uçurum", "a chasm"),
    ]

    // MARK: Tutorial

    /// Hand-made moon base loop: bottom corridor, chimney on the right, top corridor, drop on the left.
    public static let tutorial: LevelDef = {
        let W = 64, H = 24
        var grid = [UInt8](repeating: 0, count: W * H)
        func fill(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ v: Tile) {
            for y in y0...y1 { for x in x0...x1 { grid[y * W + x] = v.rawValue } }
        }
        fill(0, 0, 63, 23, .solid)
        fill(1, 9, 60, 20, .empty); fill(1, 1, 60, 6, .empty); fill(1, 1, 7, 20, .empty); fill(58, 1, 60, 20, .empty)
        fill(56, 9, 57, 16, .solid)
        for (a, b) in [(17, 18), (40, 42)] { fill(a, 21, b, 22, .empty); fill(a, 23, b, 23, .lava) }
        fill(23, 20, 24, 20, .solid)
        fill(40, 7, 41, 7, .empty); fill(40, 8, 41, 8, .lava)
        fill(34, 6, 34, 6, .solid)

        let l = Level(w: W, h: H, grid: grid)
        l.turns = [
            TurnZone(r: TRect(1, 10, 7, 11), dir: 1, air: true), TurnZone(r: TRect(1, 18, 13, 3), dir: 1, air: false),
            TurnZone(r: TRect(49, 18, 12, 3), dir: 1, air: false), TurnZone(r: TRect(46, 1, 12, 6), dir: -1, air: false),
            TurnZone(r: TRect(1, 1, 7, 8), dir: 0, air: true),
        ]
        l.checkpoints = [
            Checkpoint(r: TRect(10, 9, 1, 12), spawnX: 9, spawnFeet: 21, dir: 1),
            Checkpoint(r: TRect(36, 9, 1, 12), spawnX: 35, spawnFeet: 21, dir: 1),
            Checkpoint(r: TRect(52, 1, 1, 6), spawnX: 53, spawnFeet: 7, dir: -1),
            Checkpoint(r: TRect(20, 1, 1, 6), spawnX: 19.5, spawnFeet: 7, dir: -1),
        ]
        l.path = [(10.5, 20), (59, 20), (59, 4), (4, 4), (4, 20)].map { TPoint(x: $0.0, y: $0.1) }
        l.starts = [8.4, 7.6, 6.8, 6.0, 5.2, 4.4].map { (x: $0, feet: 21) }
        l.shafts = [15, 11, 7].map { TPoint(x: 59.5, y: $0) }
        l.lowG = [TRect(37, 9, 9, 12)]
        l.boosts = [TRect(46, 6, 4, 1), TRect(13, 6, 4, 1), TRect(27, 20, 4, 1)]
        l.items = [(27.5, 17.5), (51.5, 18.5), (37.5, 4.5), (11.5, 4.5)].map { TPoint(x: $0.0, y: $0.1) }
        return LevelDef(
            id: -1, name: L("Öğretici", "Tutorial"), planet: "Luna", world: .space, desc: L("Kolay başlangıç. Kısa çukurlar, yavaş rakipler.", "An easy start. Short gaps, slow rivals."), laps: 2, level: l,
            botSkill: (0.3, 0.6), botSpeed: (0.86, 0.93), theme: moonTheme)
    }()
}
