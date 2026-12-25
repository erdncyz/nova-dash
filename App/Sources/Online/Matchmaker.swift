@preconcurrency import FirebaseDatabase
import Foundation
import NovaCore
import Observation

/// Finds rivals: a shared random room per level, or a friend room with a code. Empty seats go to bots.
@MainActor @Observable
final class Matchmaker {
    enum Mode: Hashable { case random, create, join(String) }
    enum Phase: Equatable { case connecting, waiting, starting, offline, failed(String) }

    struct Seat: Identifiable, Equatable {
        enum Kind { case me, online, bot }
        var id: String, name: String, char: Int, kind: Kind
    }

    static let wait = 5.0
    static let maxSeats = 6
    private static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    let mode: Mode
    private(set) var phase = Phase.connecting
    private(set) var seats: [Seat] = []
    private(set) var level: Int
    private(set) var code: String?
    private(set) var startsAt: Date?
    private(set) var startInfo: StartInfo?
    var isHost: Bool { mode == .create }
    var humans: Int { seats.filter { $0.kind == .online }.count }

    @ObservationIgnored private var room: DatabaseReference?
    @ObservationIgnored private var uid = ""
    @ObservationIgnored private var hostID: String?
    @ObservationIgnored private var joined: [String: Double] = [:]
    @ObservationIgnored private var handles: [(DatabaseReference, DatabaseHandle)] = []
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var handedOver = false

    init(level: Int, mode: Mode) {
        self.level = level; self.mode = mode
        let d = SaveStore.shared.data
        seats = [Seat(id: "me", name: SaveStore.shared.displayName, char: d.char, kind: .me)]
    }

    func start() {
        guard task == nil else { return }
        task = Task {
            do {
                switch mode {
                case .random: try await joinRandom()
                case .create: try await createRoom()
                case .join(let code): try await joinRoom(code)
                }
            } catch {
                guard !Task.isCancelled else { return }
                leave()
                phase = mode == .random ? .offline : .failed((error as? RoomError)?.text ?? L("Bağlanılamadı. İnternetini kontrol et.", "Couldn't connect. Check your internet connection."))
            }
        }
    }

    enum RoomError: Error {
        case missing, started, full
        var text: String {
            switch self {
            case .missing: L("Bu kodla açık bir oda yok.", "There's no open room with this code.")
            case .started: L("Bu odada yarış başlamış.", "The race in this room has already started.")
            case .full: L("Oda dolu.", "The room is full.")
            }
        }
    }

    // MARK: Random rivals

    private func joinRandom() async throws {
        uid = try await Cloud.shared.user()
        let now = Cloud.shared.serverMs, fresh = "M-" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(20)
        let ref = Cloud.shared.root.child("match/l\(level)")
        let result: [String: Any] = try await withTimeout(5) {
            let (_, snap) = try await ref.runTransactionBlock { data in
                if let v = data.value as? [String: Any], let at = v["startAt"] as? Double, let n = v["n"] as? Int, let r = v["room"] as? String,
                   at - now > 1200, n < Self.maxSeats {
                    data.value = ["room": r, "startAt": at, "n": n + 1]
                } else {
                    data.value = ["room": fresh, "startAt": now + Self.wait * 1000, "n": 1]
                }
                return .success(withValue: data)
            }
            return snap.value as? [String: Any] ?? [:]
        }
        guard let id = result["room"] as? String, let at = result["startAt"] as? Double else { throw Cloud.Failure.offline }
        try await enter(Cloud.shared.root.child("rooms/\(id)"))
        startsAt = Cloud.shared.localDate(serverMs: at)
        phase = .waiting

        try await Task.sleep(for: .seconds(max(0, startsAt!.timeIntervalSinceNow)))
        if humans == 0 { throw Cloud.Failure.offline } // nobody else came: race against bots
        // the first to arrive starts the race, the others step in if that fails
        let order = joined.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.map(\.key)
        for turn in 0..<4 where startInfo == nil {
            if turn == (order.firstIndex(of: uid) ?? 0) { writeStart() }
            try await Task.sleep(for: .seconds(1))
        }
        if startInfo == nil { throw Cloud.Failure.offline }
    }

    // MARK: Friend rooms

    private func createRoom() async throws {
        uid = try await Cloud.shared.user()
        for _ in 0..<5 {
            let c = String((0..<5).map { _ in Self.alphabet.randomElement()! })
            let ref = Cloud.shared.root.child("rooms/F-\(c)")
            if try await Cloud.shared.read(ref).exists() { continue }
            try await withTimeout(6) { _ = try await ref.child("meta").setValue(["host": self.uid, "level": self.level, "at": ServerValue.timestamp()]) }
            hostID = uid
            try await enter(ref)
            code = c
            phase = .waiting
            return
        }
        throw Cloud.Failure.offline
    }

    private func joinRoom(_ c: String) async throws {
        uid = try await Cloud.shared.user()
        let ref = Cloud.shared.root.child("rooms/F-\(c)")
        let snap = try await Cloud.shared.read(ref)
        guard let meta = snap.childSnapshot(forPath: "meta").value as? [String: Any], let host = meta["host"] as? String,
              snap.hasChild("seats/\(host)") else { throw RoomError.missing }
        if snap.hasChild("start") { throw RoomError.started }
        if snap.childSnapshot(forPath: "seats").childrenCount >= Self.maxSeats { throw RoomError.full }
        hostID = host
        level = Self.valid(meta["level"] as? Int)
        code = c
        try await enter(ref)
        listen(ref.child("meta/level"), .value) { m, s in m.level = Self.valid(s.value as? Int) }
        phase = .waiting
    }

    private static func valid(_ l: Int?) -> Int { min(max(0, l ?? 0), Levels.all.count - 1) }

    func setLevel(_ l: Int) {
        guard isHost, phase == .waiting, let room else { return }
        level = l
        room.child("meta/level").setValue(l)
    }

    /// Host only.
    func startNow() { if phase == .waiting, humans > 0 { writeStart() } }

    // MARK: Shared

    private func enter(_ ref: DatabaseReference) async throws {
        room = ref
        let seat = ref.child("seats/\(uid)"), d = SaveStore.shared
        _ = try? await seat.onDisconnectRemoveValue()
        try await withTimeout(6) {
            _ = try await seat.setValue(["name": d.publicName, "char": d.data.char, "at": ServerValue.timestamp()])
        }
        listen(ref.child("seats"), .childAdded) { m, s in m.added(s) }
        listen(ref.child("seats"), .childRemoved) { m, s in m.removed(s.key) }
        listen(ref.child("start"), .value) { m, s in m.started(s.value as? String) }
    }

    private func listen(_ ref: DatabaseReference, _ type: DataEventType, _ body: @escaping (Matchmaker, DataSnapshot) -> Void) {
        handles.append((ref, ref.observe(type) { [weak self] s in MainActor.assumeIsolated { if let self { body(self, s) } } }))
    }

    private func added(_ s: DataSnapshot) {
        guard let v = s.value as? [String: Any], let name = v["name"] as? String, let char = v["char"] as? Int else { return }
        joined[s.key] = v["at"] as? Double ?? 0
        guard s.key != uid, phase != .starting, seats.count < Self.maxSeats, !seats.contains(where: { $0.id == s.key }) else { return }
        seats.append(Seat(id: s.key, name: SaveStore.isAllowed(name) ? name : L("Oyuncu", "Player"), char: char, kind: .online))
        Sound.shared.play(.click)
    }

    private func removed(_ id: String) {
        joined[id] = nil
        guard phase != .starting else { return }
        seats.removeAll { $0.id == id }
        if id == hostID, id != uid { leave(); phase = .failed(L("Oda sahibi ayrıldı.", "The host left the room.")) }
    }

    private func writeStart() {
        guard let room, startInfo == nil else { return }
        let people = joined.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.map(\.key).prefix(Self.maxSeats)
        var list = people.compactMap { id -> StartInfo.Seat? in
            let s = id == uid ? seats[0] : seats.first { $0.id == id }
            return s.map { StartInfo.Seat(id: id, name: id == uid ? SaveStore.shared.publicName : $0.name, char: $0.char, bot: false) }
        }
        for (k, c) in Roster.rivals(level: level, excluding: Set(list.map(\.char)), count: Self.maxSeats - list.count).enumerated() {
            list.append(.init(id: "b\(k)", name: Roster.at(c).name, char: c, bot: true))
        }
        let info = StartInfo(level: level, seats: list, goAt: Cloud.shared.serverMs + 7500, seed: .random(in: 0..<65536))
        guard let json = try? JSONEncoder().encode(info) else { return }
        room.child("start").setValue(String(decoding: json, as: UTF8.self)) { _, _ in }
    }

    private func started(_ json: String?) {
        guard startInfo == nil, let json, let info = try? JSONDecoder().decode(StartInfo.self, from: Data(json.utf8)),
              info.seats.count == Self.maxSeats, Levels.all.indices.contains(info.level), info.seats.allSatisfy({ Roster.all.indices.contains($0.char) }) else { return }
        guard info.seats.contains(where: { $0.id == uid }) else { // came a moment too late
            leave(); phase = .offline
            return
        }
        level = info.level
        startInfo = info
        phase = .starting
        let names = Dictionary(uniqueKeysWithValues: seats.map { ($0.id, $0) })
        seats = [seats[0]] + info.seats.filter { $0.id != uid }.map {
            names[$0.id] ?? Seat(id: $0.id, name: $0.bot ? Roster.at($0.char).name : SaveStore.isAllowed($0.name) ? $0.name : L("Oyuncu", "Player"), char: $0.char, kind: $0.bot ? .bot : .online)
        }
    }

    /// Fills the empty seats when racing without other players.
    func fillWithBots() {
        seats = [seats[0]] + Roster.rivals(level: level, excluding: [seats[0].char], count: Self.maxSeats - 1).enumerated().map {
            Seat(id: "b\($0.offset)", name: Roster.at($0.element).name, char: $0.element, kind: .bot)
        }
    }

    /// Passes the room on to the race. After this, `leave` does nothing.
    func handOver() -> OnlineRace? {
        guard let room, let startInfo, !handedOver else { return nil }
        handedOver = true
        stopListening()
        return OnlineRace(room: room, me: uid, info: startInfo)
    }

    private func stopListening() {
        for (ref, h) in handles { ref.removeObserver(withHandle: h) }
        handles = []
    }

    func leave() {
        task?.cancel()
        guard !handedOver else { return }
        stopListening()
        guard let room else { return }
        self.room = nil
        room.child("seats/\(uid)").removeValue { _, _ in room.removeValue { _, _ in } }
    }
}

/// Firebase calls wait forever without a connection; this gives up instead.
@MainActor
func withTimeout<T>(_ seconds: Double, _ work: @escaping @MainActor () async throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { (c: CheckedContinuation<T, Error>) in
        var open = true
        func finish(_ r: Result<T, Error>) { if open { open = false; c.resume(with: r) } }
        Task { @MainActor in
            do { finish(.success(try await work())) } catch { finish(.failure(error)) }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            finish(.failure(Cloud.Failure.offline))
        }
    }
}
