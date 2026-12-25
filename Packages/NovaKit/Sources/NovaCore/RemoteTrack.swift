import Foundation

/// Turns the position reports of a racer driven by another device into smooth movement.
///
/// Reports arrive about ten times a second and never quite on time. Playing them slightly late means the
/// next one is nearly always here already, so the path between two reports can be drawn instead of guessed.
struct RemoteTrack {
    struct Report { var t: Double, state: Racer.Snapshot, events: [RacerEvent] }

    private var reports: [Report] = []
    /// Shortest recent travel time (this also absorbs different race clocks) and how much later the slow ones come.
    private var base: Double?, jitter = 0.05
    private var clock: Double?
    /// After a swap, reports from before it are still on their way.
    private var ignoreFar: (x: Double, y: Double, until: Double)?

    static let interval = 0.1

    mutating func add(_ r: Report, now: Double) {
        if let f = ignoreFar {
            if now < f.until, abs(r.state.x - f.x) > 300 || abs(r.state.y - f.y) > 300 { return }
            ignoreFar = nil
        }
        if let last = reports.last, r.t <= last.t { return }
        let trip = now - r.t
        let b = min(trip, (base ?? trip) + 0.002)
        base = b
        jitter = max(min(trip - b, 0.35), jitter - 0.012)
        reports.append(r)
    }

    mutating func restart(x: Double, y: Double, now: Double) {
        reports = []; clock = nil
        ignoreFar = (x, y, now + 0.8)
    }

    /// One step of movement: where the racer should be, how far the path moved it, and the reports passed on the way.
    mutating func step(_ dt: Double, now: Double) -> (at: TPoint, by: TPoint, passed: [Report])? {
        guard let first = reports.first, let base else { return nil }
        let goal = now - base - jitter - Self.interval - 0.02
        // follow the wanted delay by playing a little faster or slower, nobody sees that
        var t = clock ?? goal
        if abs(goal - t) > 1 { t = goal } else { t += dt * (1 + max(-0.12, min(0.12, (goal - dt - t) * 1.5))) }
        let before = clock ?? t
        clock = t
        guard t >= first.t else { return (TPoint(x: first.state.x, y: first.state.y), TPoint(x: 0, y: 0), []) }
        var passed: [Report] = []
        let p0 = place(at: max(before, first.t))
        while reports.count > 1, reports[1].t <= t { reports.removeFirst(); passed.append(reports[0]) }
        if before < first.t || !started { started = true; passed.insert(first, at: 0) }
        let p1 = place(at: t)
        return (p1, TPoint(x: p1.x - p0.x, y: p1.y - p0.y), passed)
    }
    private var started = false

    /// A jump that nobody can run: respawn, teleport or swap.
    static func isJump(_ a: Report, _ b: Report) -> Bool {
        let limit = 130 + 1300 * (b.t - a.t)
        return abs(b.state.x - a.state.x) > limit || abs(b.state.y - a.state.y) > limit || a.state.dead != b.state.dead
    }

    private func place(at t: Double) -> TPoint {
        let i = max(0, (reports.firstIndex { $0.t > t } ?? reports.count) - 1), a = reports[i], s = a.state
        guard i + 1 < reports.count else {
            // nothing newer yet: coast along the floor for a moment, then wait
            let u = s.dead || s.stun || s.freeze || s.finishTime != nil ? 0 : min(0.2, max(0, t - a.t))
            return TPoint(x: s.x + s.vx * u, y: s.y + (s.vy == 0 ? 0 : s.vy * u * 0.5))
        }
        let b = reports[i + 1], h = b.t - a.t
        if Self.isJump(a, b) { return TPoint(x: s.x, y: s.y) }
        let u = (t - a.t) / h
        return TPoint(x: Self.curve(s.x, s.vx, b.state.x, b.state.vx, u, h), y: Self.curve(s.y, s.vy, b.state.y, b.state.vy, u, h))
    }

    /// Curve through two positions that respects the speed at both ends.
    private static func curve(_ p: Double, _ v: Double, _ q: Double, _ w: Double, _ u: Double, _ h: Double) -> Double {
        let u2 = u * u, u3 = u2 * u
        let r = (2 * u3 - 3 * u2 + 1) * p + (u3 - 2 * u2 + u) * h * v + (3 * u2 - 2 * u3) * q + (u3 - u2) * h * w
        // only the top of a jump may leave the range between both ends: no dipping into the floor or walls
        return v * w < 0 ? r : max(min(p, q), min(max(p, q), r))
    }
}
