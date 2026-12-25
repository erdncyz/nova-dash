import XCTest
@testable import NovaCore

/// Compares courses and full bot races with output recorded from the original web game.
final class GoldenTests: XCTestCase {
    struct Golden: Decodable {
        struct L: Decodable {
            var id: Int, name: String, desc: String, w: Int, h: Int, laps: Int, grid: UInt32, checkpoints: Int, items: Int, path: Int, pathSum: Double
            var movers: Int, winds: Int, turns: Int, water: Int, boosts: Int, killSum: Int
        }
        struct R: Decodable { var level: Int, seed: Int, skills: Bool, finished: Int, order: [Int], times: [Double], deaths: Int, mid: Double }
        var levels: [L], races: [R]
    }
    static let golden: Golden = {
        let url = Bundle.module.url(forResource: "golden", withExtension: "json")!
        return try! JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }()

    private func def(_ id: Int) -> LevelDef { id < 0 ? Levels.tutorial : Levels.all[id] }

    func testCoursesMatchOriginal() {
        XCTAssertEqual(Levels.all.count, 30)
        for g in Self.golden.levels {
            let d = def(g.id), l = d.level
            let hash = l.grid.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
            XCTAssertEqual(d.name, g.name); XCTAssertEqual(d.desc, g.desc)
            XCTAssertEqual([l.w, l.h, d.laps, l.checkpoints.count, l.items.count, l.path.count], [g.w, g.h, g.laps, g.checkpoints, g.items, g.path], g.name)
            XCTAssertEqual([l.movers.count, l.winds.count, l.turns.count, l.water.count, l.boosts.count], [g.movers, g.winds, g.turns, g.water, g.boosts], g.name)
            XCTAssertEqual(hash, g.grid, "grid of \(g.name)")
            XCTAssertEqual(l.killRow.reduce(0, +), g.killSum, g.name)
            XCTAssertEqual(l.path.reduce(0) { $0 + $1.x * 3 + $1.y }, g.pathSum, accuracy: 1e-6, g.name)
        }
    }

    func testRacesMatchOriginal() {
        let skills = [SkillDef.Kind.dash, .roar, .leap, .shield, .blink, .airjump, .stunLeader, .item, .freezeAll, .swap]
            .map { SkillDef($0, $0.rawValue, "", t: 2, mul: 1.6, rad: 300) }
        // Racing lines are cached lazily: fill the caches before going parallel.
        let races = Self.golden.races
        for d in [Levels.tutorial] + Levels.all { _ = d.level.checkpointS }
        let failures = Failures()
        DispatchQueue.concurrentPerform(iterations: races.count) { i in
            let g = races[i]
            let race = Race(def: def(g.level), names: ["A", "B", "C", "D", "E", "F"], playerIndex: nil, seed: g.seed)
            race.started = true
            // the original tutorial keeps id 0
            if g.skills { for r in race.racers { r.skill = skills[(g.seed * 3 + r.id + max(0, g.level)) % skills.count] } }
            var t = 0.0, deaths = 0
            while t < 200, race.finishOrder.count < 6 {
                race.step(nil); t += STEP
                for r in race.racers { deaths += r.events.filter { $0 == .die }.count; r.events.removeAll() }
                race.events.removeAll()
            }
            let label = "level \(g.level) seed \(g.seed) skills \(g.skills)"
            let sameTimes = zip(race.racers, g.times).allSatisfy { abs($0.finishTime - $1) < 1e-6 }
            if race.finishOrder != g.order || deaths != g.deaths || !sameTimes { failures.add(label) }
        }
        XCTAssertEqual(failures.list, [])
    }

    /// The order on screen must not jump while a racer simply runs or jumps
    /// (steep dips in a course may shift it by a few tiles).
    func testStandingsAreSteady() {
        let defs = Levels.all
        for d in defs { _ = (d.level.checkpointS, d.level.courseS); XCTAssertTrue(d.level.course) }
        let jumps = Failures(), old = Failures()
        DispatchQueue.concurrentPerform(iterations: defs.count) { i in
            let race = Race(def: defs[i], names: ["A", "B", "C", "D", "E", "F"], playerIndex: nil, seed: 7)
            race.started = true
            var last = race.racers.map { ($0.x, $0.y, $0.cpCount, $0.standing, $0.progress) }, new = 0, was = 0
            for _ in 0..<Int(60 / STEP) {
                race.step(nil)
                for r in race.racers {
                    r.events.removeAll()
                    let l = last[r.id], moved = hypot(r.x - l.0, r.y - l.1)
                    if !r.finished, r.cpCount == l.2, r.cpCount > 0, moved < 60 {
                        if l.3 - r.standing > 8 * TILE { new += 1 }
                        if l.4 - r.progress > 8 * TILE { was += 1 }
                    }
                    last[r.id] = (r.x, r.y, r.cpCount, r.standing, r.progress)
                }
                race.events.removeAll()
            }
            if new > 0 { jumps.add("\(defs[i].name): \(new)") }
            if was > 0 { old.add("\(defs[i].name): \(was)") }
        }
        print("levels where the original order jumps:", old.list.count, old.list)
        XCTAssertEqual(jumps.list, [])
    }

    private final class Failures: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var list: [String] = []
        func add(_ s: String) { lock.lock(); list.append(s); lock.unlock() }
    }
}
