import Foundation

public enum ItemKind: String, CaseIterable, Sendable { case comet, bomb, timefreeze, ice, shield }

public struct RacerInput {
    public var jumpPressed = false, jumpHeld = false, usePressed = false, skillPressed = false
    /// -1 or 1 to turn around, 0 for no change.
    public var turnTo = 0
    public init(jumpPressed: Bool = false, jumpHeld: Bool = false, usePressed: Bool = false, skillPressed: Bool = false, turnTo: Int = 0) {
        self.jumpPressed = jumpPressed; self.jumpHeld = jumpHeld; self.usePressed = usePressed
        self.skillPressed = skillPressed; self.turnTo = turnTo
    }
}

/// A character's once-per-race special ability.
public struct SkillDef: Sendable {
    public enum Kind: String, Sendable, CaseIterable { case dash, roar, leap, shield, blink, airjump, stunLeader, item, freezeAll, swap }
    /// Skills unlock this many seconds into the race, so nobody wins on the first second.
    public static let defaultReady = 8.0

    public var kind: Kind, name: String, desc: String
    public var t: Double?, mul: Double?, rad: Double?, fwd: Double?
    public var freeze = false, thorns = false, air = false, ahead = false
    public var ready = SkillDef.defaultReady

    public init(_ kind: Kind, _ name: String, _ desc: String, t: Double? = nil, mul: Double? = nil, rad: Double? = nil, fwd: Double? = nil,
                freeze: Bool = false, thorns: Bool = false, air: Bool = false, ahead: Bool = false, ready: Double = SkillDef.defaultReady) {
        self.kind = kind; self.name = name; self.desc = desc
        self.t = t; self.mul = mul; self.rad = rad; self.fwd = fwd
        self.freeze = freeze; self.thorns = thorns; self.air = air; self.ahead = ahead; self.ready = ready
    }
}

public enum RacerEvent: String, Sendable {
    case jump, walljump, land, die, respawn, checkpoint, lap, finish, item, boostpad, comet, bomb, stunned, frozen
    case shieldup, blocked, timefreeze, ice, turn, bounce, swim, autoturn, knocked, skill
}

public final class Racer {
    public enum Hit: String, Sendable { case stun, freeze }

    public let id: Int
    public var name: String
    public let isPlayer: Bool
    let level: Level

    /// Centre x, feet y, world points (y grows downwards).
    public var x = 0.0, y = 0.0, vx = 0.0, vy = 0.0
    public var dir = 1
    public internal(set) var grounded = false, onWall = false, gliding = false, inWater = false
    public var boost = 0.0, comet = 0.0, stun = 0.0, freeze = 0.0, shield = 0.0, dead = 0.0
    public var item: ItemKind?
    public var skill: SkillDef?
    public internal(set) var skillUsed = false
    /// Checkpoints crossed in order, and the last one crossed.
    public var cpCount = 0, lastCp = 0
    public var lapTimes: [Double] = []
    public var finished = false, finishTime = 0.0
    public var speedMul = 1.0
    public var laps = 3
    public var events: [RacerEvent] = []
    public internal(set) var progress = 0.0

    /// Online: another player's game drives this racer, we only show it.
    public var remote = false
    var track = RemoteTrack()
    /// Online: called instead of applying a hit to a remote racer.
    public var onRemoteHit: ((Hit, Double) -> Void)?

    var wasGrounded = false, coyote = 0.0, buffer = 0.0
    var zones = 0, manualTurn = 0.0, chute = false
    var wantSkill = false, useItem: ItemKind?
    var dashT = 0.0, dashMul = 1.0, airJumpT = 0.0, thornsT = 0.0
    var inLowG = false, onSlow = false, swimCd = 0.0
    var lapStart = 0.0

    init(id: Int, name: String, isPlayer: Bool, level: Level) {
        self.id = id; self.name = name; self.isPlayer = isPlayer; self.level = level
    }

    public var lap: Int { min(laps, max(1, Int(floor(Double(cpCount - 1) / Double(level.checkpoints.count))) + 1)) }
    /// Direction of travel the course expects right now.
    public var phase: Int { cpCount == 0 ? 1 : level.checkpoints[lastCp].dir }
    public var isDashing: Bool { dashT > 0 }

    private var belowKill: Bool {
        let c = Int(floor(x / TILE))
        if level.killRow.indices.contains(c), y > Double(level.killRow[c]) * TILE { return true }
        return y > Double(level.h) * TILE
    }

    func place(x tx: Double, feet: Double, dir: Int) {
        x = tx * TILE; y = feet * TILE - 0.01
        vx = 0; vy = 0; self.dir = dir
    }

    private func solid(_ px: Double, _ py: Double) -> Bool { level.tileAt(px: px, py: py).isSolid }

    /// Only tall walls count, so low steps never flip the direction.
    private func touchingWall() -> Bool {
        let hw = Phys.bodyW / 2
        let px = dir > 0 ? x + hw + 1 : x - hw - 1
        return solid(px, y - Phys.bodyH / 2) && solid(px, y - Phys.bodyH - 62)
    }

    func update(_ dt: Double, _ inp: RacerInput, time: Double) {
        typealias P = Phys
        if finished { // coast to a stop
            vx *= 0.9; vy = min(vy + P.gravity * dt, P.maxFall)
            move(dt)
            return
        }
        if dead > 0 {
            dead -= dt
            if dead <= 0 {
                let cp = level.checkpoints[lastCp]
                place(x: cp.spawnX, feet: cp.spawnFeet, dir: cp.dir)
                stun = 0; freeze = 0; boost = 0; comet = 0; dashT = 0
                events.append(.respawn)
            }
            return
        }
        shield = max(0, shield - dt)
        if freeze > 0 {
            freeze -= dt
            vx = 0; vy = min(vy + P.gravity * dt, P.maxFall)
            move(dt)
            if belowKill || level.tileAt(px: x, py: y - 2) == .lava { die() }
            progress = computeProgress()
            return
        }
        if stun > 0 {
            stun -= dt
            vx *= 0.85; vy = -45
            move(dt)
            return
        }

        let midY = y - P.bodyH / 2
        inLowG = level.lowG.contains { $0.contains(px: x, py: midY) }
        let wasWater = inWater
        inWater = level.water.contains { $0.contains(px: x, py: midY) }
        if inWater, !wasWater, vy > 200 { vy = 200 }
        swimCd -= dt
        var windX = 0.0, windY = 0.0
        let phase = self.phase
        for w in level.winds where (w.phase == 0 || w.phase == phase) && w.r.contains(px: x, py: midY) { windX += w.fx; windY += w.fy }
        manualTurn -= dt

        // zones act once, on entry, so the player can still turn around freely
        var zmask = 0
        chute = false
        for (i, z) in level.turns.enumerated() {
            if z.phase != 0, z.phase != phase { continue }
            guard z.air || grounded, z.r.contains(px: x, py: y - 2) else { continue }
            if z.dir == 0, grounded { continue }
            zmask |= 1 << i
            if z.dir == 0 { chute = true } else if zones & (1 << i) == 0, manualTurn <= 0 { dir = z.dir }
        }
        zones = zmask
        if inp.turnTo != 0, inp.turnTo != dir {
            dir = inp.turnTo
            manualTurn = 3 // respect the player's choice for a while
            if grounded { vx *= 0.3 }
            events.append(.turn)
        }
        if grounded, level.boosts.contains(where: { $0.contains(px: x, py: y - 2) }) {
            if boost <= 0.05 { events.append(.boostpad) }
            boost = P.boostPadTime
        }
        boost = max(0, boost - dt); comet = max(0, comet - dt)
        dashT = max(0, dashT - dt); airJumpT = max(0, airJumpT - dt); thornsT = max(0, thornsT - dt)
        if inp.skillPressed, let skill, !skillUsed, time >= skill.ready { skillUsed = true; wantSkill = true; events.append(.skill) }
        if inp.usePressed, let item { useItem = item }

        let speed = P.runSpeed * speedMul * (boost > 0 ? P.boostPadMult : 1) * (comet > 0 ? P.cometMult : 1) * (dashT > 0 ? dashMul : 1)
        var sp = speed
        if grounded, onSlow, comet <= 0 { sp *= P.slowMul }
        if inWater { sp *= P.waterSpeed }
        let d = Double(dir)
        var target = chute ? 0 : d * sp + windX
        if !chute, d * target < 0.5 * sp { target = d * 0.5 * sp } // headwind never stops you
        let acc = (grounded ? P.accelGround * level.accelMul : P.accelAir) * dt
        if vx < target { vx = min(target, vx + acc) } else if vx > target { vx = max(target, vx - acc) }

        coyote = grounded ? P.coyote : coyote - dt
        buffer = inp.jumpPressed ? P.jumpBuffer : buffer - dt
        onWall = !grounded && !chute && touchingWall()

        if buffer > 0 {
            if grounded || coyote > 0 {
                vy = -P.jumpVel; buffer = 0; coyote = 0; grounded = false
                events.append(.jump)
            } else if onWall {
                dir = -dir
                vx = Double(dir) * max(speed, P.runSpeed)
                vy = inWater ? -P.swimVel : -P.wallJumpVel; buffer = 0; onWall = false
                events.append(.walljump)
            } else if inWater, swimCd <= 0 {
                vy = -P.swimVel; buffer = 0; swimCd = P.swimCd
                events.append(.swim)
            } else if airJumpT > 0, !inWater {
                vy = -P.jumpVel * 0.92; buffer = 0
                events.append(.jump)
            }
        }

        let g = P.gravity * (inWater ? P.waterGravity : inLowG ? P.lowGravityFactor : 1)
        vy += (g + windY) * dt
        if windY < 0, vy < -P.windUpMax { vy = -P.windUpMax }
        gliding = false
        if onWall, vy > P.wallSlideMax { vy = P.wallSlideMax }
        if inp.jumpHeld, !onWall, vy > 0 { gliding = true; vy = min(vy, P.glideMax) }
        vy = min(vy, P.maxFall)
        if inWater { vy = min(vy, P.waterMaxFall) }

        wasGrounded = grounded
        move(dt)
        if grounded {
            let under = level.tileAt(px: x, py: y + 2)
            onSlow = under == .slow
            if under == .bounce {
                vy = -P.bounceVel * (inLowG ? 0.75 : 1); grounded = false; coyote = 0
                events.append(.bounce)
            } else if !wasGrounded { events.append(.land) }
        }

        let hw = P.bodyW / 2 - 3
        if level.tileAt(px: x - hw, py: y - 2) == .lava || level.tileAt(px: x + hw, py: y - 2) == .lava
            || (level.tileAt(px: x, py: y + 1) == .lava && grounded) || belowKill {
            die()
            return
        }
        crossCheckpoint(time)
        progress = computeProgress()
    }

    private func crossCheckpoint(_ time: Double) {
        let n = level.checkpoints.count, next = cpCount % n
        let cp = level.checkpoints[next]
        guard cp.r.contains(px: x, py: y - Phys.bodyH / 2) else { return }
        cpCount += 1
        lastCp = next
        if cp.turn, dir != cp.dir { dir = cp.dir; manualTurn = 0; events.append(.autoturn) }
        guard next == 0 else { events.append(.checkpoint); return }
        if cpCount > 1 { lapTimes.append(time - lapStart); events.append(.lap) }
        lapStart = time
        if cpCount >= 1 + laps * n { finished = true; finishTime = time; events.append(.finish) }
    }

    func computeProgress() -> Double {
        if finished { return 1e9 - finishTime }
        let line = level.racingLine, n = level.checkpoints.count
        var d = abs(level.checkpointS[cpCount % n] - line.project(x, y - Phys.bodyH / 2))
        if d > line.total / 2, !level.course { d = line.total - d } // closed loops wrap around
        return Double(cpCount) * 1e5 - d
    }

    /// Like `progress`, but steady during high jumps. For what players see; the race rules keep using `progress`.
    public var standing: Double {
        guard level.course, !finished else { return computeProgress() }
        let s = level.racingLine.project(x, y - Phys.bodyH / 2, open: true)
        return Double(cpCount) * 1e5 - abs(level.courseS[cpCount % level.courseS.count] - s)
    }

    /// Hit by a rival's power. Returns false if the shield absorbed it.
    @discardableResult
    public func hit(_ kind: Hit, _ t: Double) -> Bool {
        if dead > 0 || finished { return false }
        if shield > 0 {
            if !remote { shield = 0 }
            events.append(.blocked)
            return false
        }
        if remote { onRemoteHit?(kind, t) } else if kind == .stun { stun = t } else { freeze = t }
        events.append(kind == .stun ? .stunned : .frozen)
        return true
    }

    private func die() {
        guard dead <= 0 else { return }
        dead = Phys.respawnDelay
        vx = 0; vy = 0
        events.append(.die)
    }

    private func move(_ dt: Double) {
        let hw = Phys.bodyW / 2, h = Phys.bodyH
        var nx = x + vx * dt
        if vx > 0 {
            let tx = Int(floor((nx + hw) / TILE))
            if colSolid(tx, y - h + 1, y - 1) { nx = Double(tx) * TILE - hw - 0.01; vx = 0 }
        } else if vx < 0 {
            let tx = Int(floor((nx - hw) / TILE))
            if colSolid(tx, y - h + 1, y - 1) { nx = Double(tx + 1) * TILE + hw + 0.01; vx = 0 }
        }
        x = nx
        var ny = y + vy * dt
        grounded = false
        if vy >= 0 {
            let ty = Int(floor(ny / TILE))
            if rowSolid(ty, x - hw + 1, x + hw - 1) { ny = Double(ty) * TILE - 0.01; vy = 0; grounded = true }
        } else {
            let ty = Int(floor((ny - h) / TILE))
            if rowSolid(ty, x - hw + 1, x + hw - 1, ceiling: true) { ny = Double(ty + 1) * TILE + h + 0.01; vy = 0 }
        }
        y = ny
    }

    private func colSolid(_ tx: Int, _ y0: Double, _ y1: Double) -> Bool {
        var ty = Int(floor(y0 / TILE)); let end = Int(floor(y1 / TILE))
        while ty <= end { if level.tile(tx, ty).isSolid { return true }; ty += 1 }
        return false
    }
    private func rowSolid(_ ty: Int, _ x0: Double, _ x1: Double, ceiling: Bool = false) -> Bool {
        var tx = Int(floor(x0 / TILE)); let end = Int(floor(x1 / TILE))
        while tx <= end {
            let t = level.tile(tx, ty)
            if t.isSolid || (ceiling && t == .lava) { return true } // hazard pits are solid from below
            tx += 1
        }
        return false
    }

    // MARK: Online state

    /// What the other devices need to draw this racer.
    public struct Snapshot: Sendable {
        public var x, y, vx, vy: Double
        public var dir, cpCount, lastCp: Int
        public var finishTime: Double?
        public var shield, dead, stun, freeze: Bool
        public init(x: Double, y: Double, vx: Double, vy: Double, dir: Int, cpCount: Int, lastCp: Int, finishTime: Double?, shield: Bool, dead: Bool, stun: Bool, freeze: Bool) {
            self.x = x; self.y = y; self.vx = vx; self.vy = vy; self.dir = dir; self.cpCount = cpCount; self.lastCp = lastCp
            self.finishTime = finishTime; self.shield = shield; self.dead = dead; self.stun = stun; self.freeze = freeze
        }
    }

    public var snapshot: Snapshot {
        Snapshot(x: x, y: y, vx: vx, vy: vy, dir: dir, cpCount: cpCount, lastCp: lastCp, finishTime: finished ? finishTime : nil,
                 shield: shield > 0, dead: dead > 0, stun: stun > 0, freeze: freeze > 0)
    }

    /// Position report for a racer another device drives.
    /// - Parameters:
    ///   - sentAt: race time on the sending device
    ///   - now: race time here
    public func apply(remote s: Snapshot, sentAt: Double, now: Double, events e: [RacerEvent] = []) {
        track.add(.init(t: sentAt, state: s, events: e), now: now)
        // the result counts at once, the picture follows a moment later
        if let t = s.finishTime, !finished { finished = true; finishTime = t; events.append(.finish) }
    }

    /// Moves a racer driven by another device along its reported path.
    func follow(_ dt: Double, now: Double) {
        guard let s = track.step(dt, now: now) else { return }
        for r in s.passed {
            let s = r.state
            adopt(s)
            shield = s.shield ? 1 : 0; dead = s.dead ? 0.1 : 0; stun = s.stun ? 0.1 : 0; freeze = s.freeze ? 0.1 : 0
            grounded = s.vy == 0
            events += r.events
        }
        let dx = s.at.x - x, dy = s.at.y - y
        if abs(dx) > 130 || abs(dy) > 130 { x = s.at.x; y = s.at.y; return }
        // move with the path and quietly remove what is left of a wrong guess
        x += s.by.x + (dx - s.by.x) * 0.12; y += s.by.y + (dy - s.by.y) * 0.12
    }

    /// A rival swapped places with this locally driven racer.
    public func apply(swap s: Snapshot) {
        x = s.x; y = s.y
        adopt(s)
        zones = 0; manualTurn = 0; chute = false
        events.append(.knocked)
    }

    private func adopt(_ s: Snapshot) {
        vx = s.vx; vy = s.vy; dir = s.dir < 0 ? -1 : 1
        cpCount = max(0, s.cpCount)
        lastCp = min(max(0, s.lastCp), level.checkpoints.count - 1)
    }

    /// The player driving this racer left: hand it to a local bot.
    public func takeOver() { remote = false; track = RemoteTrack(); dead = 0; stun = 0; freeze = 0 }
}
