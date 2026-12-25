import XCTest
@testable import NovaCore

/// Plays a race on one device and shows it on another over a jittery link.
final class OnlineMotionTests: XCTestCase {
    /// How uneven rivals move on the receiving device: the average change of velocity between two steps, in points per second.
    private func roughness(level: Int, seed: UInt64) -> (sent: Double, shown: Double, snaps: Int, lag: Double) {
        let def = Levels.all[level], names = ["A", "B", "C", "D", "E", "F"]
        let host = Race(def: def, names: names, playerIndex: nil, seed: 7), guest = Race(def: def, names: names, playerIndex: nil, seed: 7)
        host.started = true; guest.started = true
        for r in guest.racers { r.remote = true }
        var g = seed
        func random() -> Double { g = g &* 6364136223846793005 &+ 1442695040888963407; return Double(g >> 40) / Double(1 << 24) }
        var wire: [(at: Double, t: Double, rows: [Racer.Snapshot])] = [], sendAt = 0.0, lastArrival = 0.0
        var a = host.racers.map { [$0.x, $0.y] }, b = a, va = a.map { _ in [0.0, 0.0] }, vb = va
        var sent = 0.0, shown = 0.0, n = 0.0, snaps = 0, lag = 0.0
        for k in 0..<Int(30 / STEP) {
            let now = Double(k) * STEP
            host.step(nil)
            if now >= sendAt {
                sendAt = now + 0.1
                // 60 to 160 ms, now and then a 250 ms hiccup; the link keeps the order
                lastArrival = max(lastArrival, now + 0.06 + 0.1 * random() + (random() < 0.05 ? 0.25 : 0))
                wire.append((lastArrival, host.time, host.racers.map(\.snapshot)))
            }
            while let p = wire.first, p.at <= now {
                wire.removeFirst()
                for (r, s) in zip(guest.racers, p.rows) { deliver(r, s, sentAt: p.t, now: guest.time) }
            }
            guest.step(nil)
            guard now > 2 else { for i in a.indices { a[i] = [host.racers[i].x, host.racers[i].y]; b[i] = [guest.racers[i].x, guest.racers[i].y] }; continue }
            for i in a.indices {
                let p = [host.racers[i].x, host.racers[i].y], q = [guest.racers[i].x, guest.racers[i].y]
                for c in 0...1 {
                    let u = (p[c] - a[i][c]) / STEP, v = (q[c] - b[i][c]) / STEP
                    if abs(u) < 3000, abs(va[i][c]) < 3000 { sent += abs(u - va[i][c]) }
                    if abs(v) < 3000, abs(vb[i][c]) < 3000 { shown += abs(v - vb[i][c]) } else if abs(v) >= 3000 { snaps += 1 }
                    va[i][c] = u; vb[i][c] = v
                }
                lag += abs(p[0] - q[0]) + abs(p[1] - q[1]); a[i] = p; b[i] = q; n += 1
            }
        }
        return (sent / n, shown / n, snaps, lag / n)
    }

    private func deliver(_ r: Racer, _ s: Racer.Snapshot, sentAt: Double, now: Double) { r.apply(remote: s, sentAt: sentAt, now: now) }

    func testRivalsMoveSmoothlyOverAJitteryLink() {
        for level in [3, 7, 14, 21] {
            let m = roughness(level: level, seed: UInt64(level) + 1)
            print("MOTION level \(level) sent \(Int(m.sent)) shown \(Int(m.shown)) jumps \(m.snaps) offset \(Int(m.lag))")
            XCTAssertLessThan(m.shown, m.sent * 1.5, "rivals stutter on level \(level)")
            XCTAssertLessThan(m.snaps, 8)
            XCTAssertLessThan(m.lag, 180)
        }
    }
}
