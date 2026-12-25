@preconcurrency import FirebaseDatabase
import Foundation
import NovaCore

/// Final seat list of a race, identical on every device.
struct StartInfo: Codable {
    struct Seat: Codable, Identifiable {
        /// Account id, or "b0", "b1"… for bots.
        var id: String, name: String, char: Int, bot: Bool
    }
    var level: Int, seats: [Seat], goAt: Double, seed: Int
}

/// Live link between the devices in one race: positions ten times a second, hits as they happen.
@MainActor
final class OnlineRace {
    let info: StartInfo
    let me: String
    var meIndex: Int { info.seats.firstIndex { $0.id == me } ?? 0 }
    var goDate: Date { Cloud.shared.localDate(serverMs: info.goAt) }

    /// Seat, state, race time on the sending device, events since the last report.
    var onState: ((Int, Racer.Snapshot, Double, [RacerEvent]) -> Void)?
    var onHit: ((_ from: Int, _ to: Int, Racer.Hit, Double) -> Void)?
    var onSwap: ((_ to: Int, Racer.Snapshot) -> Void)?
    /// A player left. Argument: seat index.
    var onLeft: ((Int) -> Void)?
    /// This device lost its place, carry on alone.
    var onLost: (() -> Void)?

    private let room: DatabaseReference
    private var present: Set<String>
    private var handles: [(DatabaseReference, DatabaseHandle)] = []
    private var closed = false

    init(room: DatabaseReference, me: String, info: StartInfo) {
        self.room = room; self.me = me; self.info = info
        present = Set(info.seats.filter { !$0.bot }.map(\.id))
        room.child("state/\(me)").onDisconnectRemoveValue()
        for type in [DataEventType.childAdded, .childChanged] { on("state", type) { $0.received(state: $1) } }
        on("fx", .childAdded) { $0.received(fx: $1) }
        on("seats", .childRemoved) { $0.left($1.key) }
        // someone may have left between the start signal and now
        Task { [weak self] in
            guard let self, let snap = try? await Cloud.shared.read(room.child("seats")) else { return }
            let here = Set((snap.value as? [String: Any] ?? [:]).keys)
            for id in present.subtracting(here) { left(id) }
        }
    }

    private func on(_ path: String, _ type: DataEventType, _ body: @escaping (OnlineRace, DataSnapshot) -> Void) {
        let ref = room.child(path)
        handles.append((ref, ref.observe(type) { [weak self] snap in MainActor.assumeIsolated { if let self, !self.closed { body(self, snap) } } }))
    }

    /// The first player still here drives the bots.
    var host: String? { info.seats.first { !$0.bot && present.contains($0.id) }?.id }
    func drives(_ i: Int) -> Bool { info.seats[i].id == me || (host == me && !present.contains(info.seats[i].id)) }

    private func left(_ id: String) {
        guard present.remove(id) != nil, let i = info.seats.firstIndex(where: { $0.id == id }) else { return }
        if id == me { close(); onLost?() } else { onLeft?(i) }
    }

    // MARK: Wire format

    static func pack(_ s: Racer.Snapshot) -> String {
        let flags = (s.shield ? 1 : 0) | (s.dead ? 2 : 0) | (s.stun ? 4 : 0) | (s.freeze ? 8 : 0)
        let v = [s.x, s.y, s.vx, s.vy].map { Int($0.rounded()) } + [s.dir, s.cpCount, s.lastCp, s.finishTime.map { Int(($0 * 1000).rounded()) } ?? -1, flags]
        return v.map(String.init).joined(separator: ",")
    }

    static func unpack(_ s: Substring) -> Racer.Snapshot? {
        let v = s.split(separator: ",").compactMap { Int($0) }
        guard v.count == 9, v[0..<4].allSatisfy({ abs($0) < 1_000_000 }) else { return nil }
        return Racer.Snapshot(
            x: Double(v[0]), y: Double(v[1]), vx: Double(v[2]), vy: Double(v[3]), dir: v[4], cpCount: v[5], lastCp: v[6],
            finishTime: v[7] >= 0 ? Double(v[7]) / 1000 : nil, shield: v[8] & 1 != 0, dead: v[8] & 2 != 0, stun: v[8] & 4 != 0, freeze: v[8] & 8 != 0)
    }

    /// Race time in ms, then "seat:snapshot:events" per racer this device drives, joined by "|".
    func send(_ rows: [(Int, Racer.Snapshot, [RacerEvent])], time: Double) {
        guard !closed else { return }
        room.child("state/\(me)").setValue(([String(Int(time * 1000))] + rows.map { "\($0.0):\(Self.pack($0.1)):\($0.2.prefix(6).map(\.rawValue).joined(separator: ","))" }).joined(separator: "|"))
    }

    private func received(state snap: DataSnapshot) {
        guard snap.key != me, present.contains(snap.key), let text = snap.value as? String else { return }
        let rows = text.split(separator: "|")
        guard let ms = rows.first.flatMap({ Int($0) }), 0..<3_600_000 ~= ms else { return }
        for row in rows.dropFirst() {
            let p = row.split(separator: ":", omittingEmptySubsequences: false)
            guard p.count == 3, let i = Int(p[0]), info.seats.indices.contains(i), let s = Self.unpack(p[1]) else { continue }
            // a player reports itself, only the host reports the others
            guard info.seats[i].id == snap.key || (snap.key == host && !present.contains(info.seats[i].id)) else { continue }
            onState?(i, s, Double(ms) / 1000, p[2].split(separator: ",").compactMap { RacerEvent(rawValue: String($0)) })
        }
    }

    func sendHit(_ to: Int, _ kind: Racer.Hit, _ t: Double) { fx("h:\(to):\(kind.rawValue):\(t)") }
    func sendSwap(_ to: Int, _ s: Racer.Snapshot) { fx("s:\(to):\(Self.pack(s))") }
    private func fx(_ m: String) { if !closed { room.child("fx").childByAutoId().setValue(["from": me, "m": m]) } }

    private func received(fx snap: DataSnapshot) {
        guard let v = snap.value as? [String: String], let from = v["from"], from != me, let m = v["m"],
              let f = info.seats.firstIndex(where: { $0.id == from }) else { return }
        let p = m.split(separator: ":")
        guard p.count >= 3, let to = Int(p[1]), info.seats.indices.contains(to), drives(to) else { return }
        if p[0] == "h", p.count == 4, let kind = Racer.Hit(rawValue: String(p[2])), let t = Double(p[3]) { onHit?(f, to, kind, min(5, max(0, t))) }
        if p[0] == "s", let s = Self.unpack(p[2]) { onSwap?(to, s) }
    }

    func close() {
        guard !closed else { return }
        closed = true
        for (ref, h) in handles { ref.removeObserver(withHandle: h) }
        room.child("state/\(me)").removeValue()
        room.child("seats/\(me)").removeValue { [room] _, _ in room.removeValue { _, _ in } } // only succeeds for the last one out
    }
}
