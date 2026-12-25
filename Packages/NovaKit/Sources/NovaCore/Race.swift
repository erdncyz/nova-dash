import Foundation

private struct BotBrain {
    var skill: Double          // 0...1
    var jumpTimer = -1.0       // > 0: jump scheduled
    var wallTimer = -1.0
    var itemTimer = -1.0
    var cooldown = 0.0
    var skillAt: Double        // race time after which the special skill may be used
    var wrongT = 0.0           // time spent facing against the course
}

public struct ItemBox { public let x: Double, y: Double; public internal(set) var respawn = 0.0 }

public struct RaceEvent {
    public enum Kind { case bomb, pickup, stun, ice, timefreeze, roar, blink, swap }
    public var kind: Kind, x: Double, y: Double, by: Int, target: Int?
    public init(kind: Kind, x: Double, y: Double, by: Int, target: Int? = nil) {
        self.kind = kind; self.x = x; self.y = y; self.by = by; self.target = target
    }
}

/// One race: six racers, items, skills and bots, advanced in fixed steps.
public final class Race {
    public let def: LevelDef
    public let level: Level
    public private(set) var racers: [Racer] = []
    public private(set) var boxes: [ItemBox]
    public private(set) var time = 0.0
    public var started = false
    public var events: [RaceEvent] = []
    public private(set) var finishOrder: [Int] = []
    /// Online: a remote racer was swapped with ours, tell its owner the new state.
    public var onRemoteSwap: ((Racer) -> Void)?

    private var brains: [Int: BotBrain] = [:]
    private var rng: RNG

    public init(def: LevelDef, names: [String], playerIndex: Int?, seed: Int) {
        self.def = def
        level = def.level
        rng = RNG(seed)
        boxes = level.items.map { ItemBox(x: $0.x * TILE, y: $0.y * TILE) }
        for (i, name) in names.enumerated() {
            let r = Racer(id: i, name: name, isPlayer: i == playerIndex, level: level)
            r.laps = def.laps
            r.place(x: level.starts[i].x, feet: level.starts[i].feet, dir: 1)
            if i != playerIndex {
                let k = rng.next()
                let skill = def.botSkill.0 + (def.botSkill.1 - def.botSkill.0) * k
                r.speedMul = def.botSpeed.0 + (def.botSpeed.1 - def.botSpeed.0) * (0.3 * rng.next() + 0.7 * k)
                brains[i] = BotBrain(skill: skill, skillAt: 6 + rng.next() * 40)
            }
            racers.append(r)
        }
    }

    /// Let the AI drive a racer (demos and automated checks).
    public func autopilot(_ id: Int) { brains[id] = BotBrain(skill: 1, skillAt: 10) }

    /// Advance one fixed step.
    public func step(_ playerInput: RacerInput?) {
        let dt = STEP
        guard started else {
            for r in racers { r.progress = r.computeProgress() }
            return
        }
        time += dt
        for r in racers {
            var inp = RacerInput()
            if brains[r.id] != nil { inp = think(r, dt) } else if r.isPlayer, let playerInput { inp = playerInput }
            if r.remote {
                // online puppet: glide towards the last reported position
                if var t = r.netTarget {
                    t.x += r.vx * dt; r.netTarget = t
                    r.x += (t.x - r.x) * 0.25; r.y += (t.y - r.y) * 0.25
                }
                r.progress = r.computeProgress()
            } else {
                r.update(dt, inp, time: time)
                if let item = r.useItem { applyItem(r, item); r.useItem = nil }
                if r.wantSkill { r.wantSkill = false; if let s = r.skill { applySkill(r, s) } }
            }
            if r.finished, !finishOrder.contains(r.id) { finishOrder.append(r.id) }
        }
        stepMovers()
        stepThorns()
        stepBoxes(dt)
    }

    private func stepMovers() {
        for m in level.movers {
            let q = m.frame(at: time)
            for r in racers where r.dead <= 0 && !r.finished && r.stun <= 0 && !r.remote {
                let hw = Phys.bodyW / 2 - 4
                guard r.x + hw > q.x, r.x - hw < q.x + q.w, r.y > q.y + 6, r.y - Phys.bodyH < q.y + q.h else { continue }
                if r.hit(.stun, 0.9) { r.vx = q.dir * 420; r.events.append(.knocked) } else { r.vy = -520 }
            }
        }
    }

    private func stepThorns() {
        for r in racers where r.thornsT > 0 && r.shield > 0 {
            for o in racers where o !== r && o.stun <= 0 && o.dead <= 0 {
                if abs(o.x - r.x) < 40, abs(o.y - r.y) < 50, o.hit(.stun, 0.8) {
                    events.append(RaceEvent(kind: .stun, x: o.x, y: o.y, by: r.id, target: o.id))
                }
            }
        }
    }

    private func stepBoxes(_ dt: Double) {
        for i in boxes.indices {
            if boxes[i].respawn > 0 { boxes[i].respawn -= dt; continue }
            let b = boxes[i]
            for r in racers where r.dead <= 0 && r.item == nil && !r.finished && !r.remote {
                guard abs(r.x - b.x) < 34, abs((r.y - Phys.bodyH / 2) - b.y) < 40 else { continue }
                r.item = pickItem(r)
                boxes[i].respawn = 4
                r.events.append(.item)
                events.append(RaceEvent(kind: .pickup, x: b.x, y: b.y, by: r.id))
                break
            }
        }
    }

    /// Racers from first to last (stable for ties).
    public func ranking() -> [Racer] {
        racers.sorted { $0.progress != $1.progress ? $0.progress > $1.progress : $0.id < $1.id }
    }

    /// The order shown to players.
    public func standings() -> [Racer] {
        racers.map { ($0, $0.standing) }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.id < $1.0.id }.map(\.0)
    }

    /// Leaders get defensive items, racers behind get catch-up items.
    private func pickItem(_ r: Racer) -> ItemKind {
        let pos = ranking().firstIndex { $0 === r } ?? 0
        let back = Double(pos) / 5
        let table: [(ItemKind, Double)] = [
            (.comet, 1 + back * 2), (.timefreeze, 0.2 + back * 1.6), (.ice, 1), (.bomb, 1), (.shield, 1.4 - back),
        ]
        var x = rng.next() * table.reduce(0) { $0 + $1.1 }
        for (k, w) in table { x -= w; if x <= 0 { return k } }
        return .comet
    }

    private func dash(_ r: Racer, _ t: Double, _ mul: Double) { r.dashT = t; r.dashMul = mul }
    private func distance(_ a: Racer, _ b: Racer) -> Double { hypot(a.x - b.x, a.y - b.y) }

    private func applySkill(_ r: Racer, _ k: SkillDef) {
        let others = racers.filter { $0 !== r && !$0.finished && $0.dead <= 0 }
        switch k.kind {
        case .dash:
            dash(r, k.t ?? 2.5, k.mul ?? 1.6)
            if k.air { r.airJumpT = r.dashT }
        case .airjump:
            r.airJumpT = k.t ?? 6
            if let m = k.mul { dash(r, r.airJumpT, m) }
        case .shield:
            r.shield = k.t ?? 8
            if k.thorns { r.thornsT = r.shield }
            if let m = k.mul { dash(r, 4, m) }
            r.events.append(.shieldup)
        case .leap:
            r.vy = -Phys.jumpVel * (k.mul ?? 1.6)
            r.vx = Double(r.dir) * Phys.runSpeed * (k.fwd ?? 1.3); r.grounded = false
            dash(r, k.t ?? 0.9, k.fwd ?? 1.3)
        case .item:
            if let held = r.item { applyItem(r, held) }
            r.item = pickItem(r); r.events.append(.item)
            if let t = k.t { dash(r, t, k.mul ?? 1.4) }
        case .roar:
            events.append(RaceEvent(kind: .roar, x: r.x, y: r.y - 20, by: r.id))
            for o in others where distance(o, r) < (k.rad ?? 280) && o.hit(k.freeze ? .freeze : .stun, k.t ?? 1.5) {
                events.append(RaceEvent(kind: .stun, x: o.x, y: o.y, by: r.id, target: o.id))
            }
        case .freezeAll:
            events.append(RaceEvent(kind: .timefreeze, x: r.x, y: r.y - 20, by: r.id))
            for o in others { o.hit(.freeze, k.t ?? 1.8) }
        case .stunLeader:
            let all = ranking(), me = all.firstIndex { $0 === r } ?? 0
            let target = k.ahead ? all[..<me].last { !$0.finished } : all.first { !$0.finished && $0 !== r }
            if let o = target, o.hit(.stun, k.t ?? 2) { events.append(RaceEvent(kind: .stun, x: o.x, y: o.y, by: r.id, target: o.id)) }
            if let m = k.mul { dash(r, 2, m) }
        case .swap:
            let all = ranking(), me = all.firstIndex { $0 === r } ?? 0
            guard let o = all[..<me].last(where: { !$0.finished && $0.dead <= 0 }) else { dash(r, 2, 1.6); break }
            events.append(RaceEvent(kind: .swap, x: r.x, y: r.y - 20, by: r.id, target: o.id))
            swapPlaces(r, o)
        case .blink: blink(r)
        }
    }

    private func swapPlaces(_ r: Racer, _ o: Racer) {
        func sw<T>(_ k: ReferenceWritableKeyPath<Racer, T>) { let t = r[keyPath: k]; r[keyPath: k] = o[keyPath: k]; o[keyPath: k] = t }
        sw(\.x); sw(\.y); sw(\.vx); sw(\.vy); sw(\.dir); sw(\.cpCount); sw(\.lastCp); sw(\.manualTurn)
        sw(\.lapStart); sw(\.lapTimes); sw(\.grounded); sw(\.zones); sw(\.chute)
        if o.remote { onRemoteSwap?(o); o.netTarget = TPoint(x: o.x, y: o.y) }
        r.progress = r.computeProgress(); o.progress = o.computeProgress()
    }

    /// Teleport forward along the course onto solid ground, never past the next checkpoint.
    private func blink(_ r: Racer) {
        let T = TILE, n = level.checkpoints.count, line = level.racingLine
        let s = line.project(r.x, r.y - Phys.bodyH / 2)
        let dir = Double(r.phase), cp = level.checkpoints[r.cpCount % n], sNext = level.checkpointS[r.cpCount % n]
        let from = (x: r.x, y: r.y), want = 16 * T
        if (sNext - s) * dir > 0, (sNext - s) * dir <= want {
            r.place(x: cp.r.x + 0.5, feet: cp.spawnFeet, dir: r.dir)
        } else {
            var best: (x: Double, y: Double)?, bestD = Double.infinity
            for g in line.segs {
                let ds = (g.s0 - s) * dir
                if ds < 9 * T || ds > want || (sNext - g.s0) * dir < 2 * T { continue }
                let tx = Int(floor(g.ax / T)), ty = Int(floor(g.ay / T)) + 1
                guard level.tile(tx, ty).isSolid, !level.tile(tx, ty - 1).isSolid, !level.tile(tx, ty - 2).isSolid else { continue }
                let d = abs(ds - 14 * T)
                if d < bestD { bestD = d; best = (Double(tx) + 0.5, Double(ty)) }
            }
            guard let best else { dash(r, 2, 1.6); return }
            r.place(x: best.x, feet: best.y, dir: r.dir)
        }
        r.vx = Double(r.dir) * Phys.runSpeed
        events.append(RaceEvent(kind: .blink, x: from.x, y: from.y - 20, by: r.id, target: r.id))
    }

    private func applyItem(_ r: Racer, _ kind: ItemKind) {
        r.item = nil
        switch kind {
        case .comet: r.comet = Phys.cometTime; r.events.append(.comet)
        case .shield: r.shield = Phys.shieldTime; r.events.append(.shieldup)
        case .timefreeze:
            r.events.append(.timefreeze)
            events.append(RaceEvent(kind: .timefreeze, x: r.x, y: r.y - 20, by: r.id))
            for o in racers where o !== r { o.hit(.freeze, Phys.timeFreezeTime) }
        case .ice, .bomb:
            let ice = kind == .ice
            r.events.append(ice ? .ice : .bomb)
            events.append(RaceEvent(kind: ice ? .ice : .bomb, x: r.x, y: r.y - 20, by: r.id))
            for o in racers where o !== r && distance(o, r) < (ice ? Phys.iceRadius : Phys.bombRadius) {
                if o.hit(ice ? .freeze : .stun, ice ? Phys.iceTime : Phys.stunTime) {
                    events.append(RaceEvent(kind: .stun, x: o.x, y: o.y, by: r.id, target: o.id))
                }
            }
        }
    }

    // MARK: Bots

    /// Simple sensor-based driver.
    private func think(_ r: Racer, _ dt: Double) -> RacerInput {
        guard var b = brains[r.id] else { return RacerInput() }
        defer { brains[r.id] = b }
        var out = RacerInput()
        if r.dead > 0 || r.finished { b.jumpTimer = -1; b.wallTimer = -1; return out }
        let L = level, hw = Phys.bodyW / 2, dir = Double(r.dir)
        let front = r.x + dir * (hw + 1)
        b.cooldown -= dt

        if r.grounded {
            b.wallTimer = -1
            let look = 10 + 14 * (abs(r.vx) / Phys.runSpeed)
            let wallAhead = L.tileAt(px: front + dir * (look + 40), py: r.y - 20).isSolid || L.tileAt(px: front + dir * 4, py: r.y - 20).isSolid
            // a gap is a drop with no safe ground within 2 tiles (step-downs are fine)
            var gapAhead = true
            for k in 0..<3 {
                let t = L.tileAt(px: front + dir * look, py: r.y + 8 + Double(k) * TILE)
                if t.isSolid { gapAhead = false; break }
                if t == .lava { break }
            }
            var moverAhead = false
            for m in L.movers {
                let q = m.frame(at: time)
                if r.y <= q.y || r.y - Phys.bodyH > q.y + q.h { continue }
                let gapPx = r.dir > 0 ? q.x - (r.x + hw) : r.x - hw - (q.x + q.w)
                let closing = abs(r.vx) + (q.dir == -dir ? 260 : -120)
                if gapPx > -10, gapPx < max(40, closing * 0.28) { moverAhead = true }
            }
            if moverAhead, b.jumpTimer < 0, b.cooldown <= 0, rng.next() < 0.35 + b.skill * 0.6 { b.jumpTimer = 0 }
            if wallAhead || gapAhead, b.jumpTimer < 0, b.cooldown <= 0 {
                // occasional slow reaction based on skill
                let slow = rng.next() > 0.9 + b.skill * 0.09
                b.jumpTimer = slow ? 0.12 + rng.next() * 0.1 : rng.next() * 0.03
            }
        } else if r.inWater {
            if !r.onWall { b.wallTimer = -1 }
            let ahead = L.tileAt(px: front + dir * 26, py: r.y - 8).isSolid
            if r.onWall, b.wallTimer < 0 { b.wallTimer = 0.04 + rng.next() * (0.2 - b.skill * 0.15) }
            var below = false
            for k in 1..<4 {
                let t = L.tileAt(px: r.x + dir * 20, py: r.y + Double(k) * TILE * 0.7)
                if t.isSolid { break }
                if t == .lava { below = true; break }
            }
            if !r.chute, ahead || below, r.swimCd <= 0, rng.next() < 0.5 + b.skill * 0.5 { out.jumpPressed = true }
        } else {
            b.jumpTimer = -1
            if !r.onWall { b.wallTimer = -1 } else if b.wallTimer < 0 { b.wallTimer = 0.04 + rng.next() * (0.2 - b.skill * 0.15) }
        }

        if b.jumpTimer >= 0 {
            b.jumpTimer -= dt
            if b.jumpTimer < 0 { out.jumpPressed = true; b.cooldown = 0.25 }
        }
        if b.wallTimer >= 0 {
            b.wallTimer -= dt
            if b.wallTimer < 0 { out.jumpPressed = true; b.wallTimer = 0.5 }
        }

        // glide over danger
        if !r.grounded, r.vy > 0 {
            for k in 1..<8 {
                let t = L.tileAt(px: r.x, py: r.y + Double(k) * TILE)
                if t.isSolid { break }
                if t == .lava { out.jumpHeld = true; break }
            }
        }
        thinkItem(r, &b, &out, dt)

        // facing the wrong way for a while (knocked, swapped): turn around
        if r.dir != r.phase {
            b.wrongT += dt
            if b.wrongT > 1.5, r.grounded, r.stun <= 0 { out.turnTo = r.phase; b.wrongT = 0 }
        } else { b.wrongT = 0 }

        if let k = r.skill, !r.skillUsed, time > max(b.skillAt, k.ready) {
            if wantsSkill(r, k) { out.skillPressed = true } else { b.skillAt = time + 0.5 }
        }
        return out
    }

    private func thinkItem(_ r: Racer, _ b: inout BotBrain, _ out: inout RacerInput, _ dt: Double) {
        guard let item = r.item else { b.itemTimer = -1; return }
        if b.itemTimer < 0 { b.itemTimer = 0.6 + rng.next() * 2.5 }
        b.itemTimer -= dt
        guard b.itemTimer < 0 else { return }
        switch item {
        case .bomb, .ice:
            let rad = (item == .ice ? Phys.iceRadius : Phys.bombRadius) * 0.8
            if racers.contains(where: { $0 !== r && $0.dead == 0 && distance($0, r) < rad }) { out.usePressed = true } else { b.itemTimer = 0.4 }
        case .timefreeze:
            if ranking()[0] !== r { out.usePressed = true } else { b.itemTimer = 0.5 }
        case .shield: out.usePressed = true
        case .comet: if r.grounded { out.usePressed = true } else { b.itemTimer = 0.2 }
        }
    }

    private func wantsSkill(_ r: Racer, _ k: SkillDef) -> Bool {
        switch k.kind {
        case .roar: return racers.contains { $0 !== r && $0.dead <= 0 && distance($0, r) < (k.rad ?? 280) * 0.7 }
        case .stunLeader, .freezeAll, .swap: return ranking()[0] !== r
        case .item: return r.item == nil
        case .shield: return true
        default: return r.grounded && r.stun <= 0
        }
    }
}
