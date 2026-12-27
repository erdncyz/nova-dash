import FirebaseAuth
import FirebaseCore
@preconcurrency import FirebaseDatabase
import Foundation
import NovaCore
import Observation

struct TopEntry: Identifiable {
    var id: String, name: String, char: Int, ms: Int
}

/// Firebase account, cloud save and leaderboards. Everything here is optional: the game is fully playable offline.
@MainActor @Observable
final class Cloud {
    static let shared = Cloud()
    enum Failure: Error { case offline }

    private(set) var uid: String?
    private(set) var connected = false
    @ObservationIgnored private var serverOffset = 0.0
    @ObservationIgnored private var signIn: Task<String, Error>?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var restored = false

    /// Server clock, so devices agree on when a race starts.
    var serverNow: Date { Date().addingTimeInterval(serverOffset / 1000) }
    var serverMs: Double { (serverNow.timeIntervalSince1970 * 1000).rounded() }
    func localDate(serverMs: Double) -> Date { Date(timeIntervalSince1970: (serverMs - serverOffset) / 1000) }

    var root: DatabaseReference { Database.database().reference() }

    func start() {
        #if DEBUG
        if DebugOptions.dry { return }
        #endif
        root.child(".info/serverTimeOffset").observe(.value) { snap in
            MainActor.assumeIsolated { self.serverOffset = snap.value as? Double ?? 0 }
        }
        root.child(".info/connected").observe(.value) { snap in
            MainActor.assumeIsolated { self.connected = snap.value as? Bool ?? false }
        }
        Task { try? await restore() }
    }

    /// Signs in without asking for anything. The account lives in the keychain.
    func user() async throws -> String {
        #if DEBUG
        if DebugOptions.dry { throw Failure.offline }
        #endif
        if let uid { return uid }
        if let signIn { return try await signIn.value }
        let t = Task { () throws -> String in
            if let u = Auth.auth().currentUser { return u.uid }
            return try await Auth.auth().signInAnonymously().user.uid
        }
        signIn = t
        defer { signIn = nil }
        let id = try await t.value
        uid = id
        return id
    }

    /// Reads once, but never hangs without a connection.
    func read(_ query: DatabaseQuery, timeout: Double = 6) async throws -> DataSnapshot {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<DataSnapshot, Error>) in
            var open = true
            func finish(_ r: Result<DataSnapshot, Error>) { if open { open = false; c.resume(with: r) } }
            query.getData { error, snap in
                DispatchQueue.main.async { if let snap, error == nil { finish(.success(snap)) } else { finish(.failure(error ?? Failure.offline)) } }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish(.failure(Failure.offline)) }
        }
    }

    // MARK: Save

    private func restore() async throws {
        let id = try await user()
        let snap = try await read(root.child("users/\(id)/save"), timeout: 15)
        let store = SaveStore.shared
        if store.isFresh, let json = snap.value as? String, let old = try? JSONDecoder().decode(SaveData.self, from: Data(json.utf8)) {
            let name = store.data.name
            store.data = old
            if !name.isEmpty { store.data.name = name }
        }
        restored = true
        if !store.isFresh { scheduleSave(store.data) }
    }

    /// Uploads a few seconds after the last change. Never before the cloud copy has been checked.
    func scheduleSave(_ d: SaveData) {
        pendingSave?.cancel()
        pendingSave = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            if !restored { try? await restore() }
            guard restored, !Task.isCancelled, let id = uid, let json = try? JSONEncoder().encode(d) else { return }
            root.child("users/\(id)").setValue(["save": String(decoding: json, as: UTF8.self), "at": ServerValue.timestamp()]) { _, _ in }
        }
    }

    // MARK: Leaderboards

    /// The database rules keep only the better of the old and new time.
    func post(level: Int, name: String, char: Int, time: Double) {
        Task {
            guard let id = try? await user() else { return }
            root.child("top/l\(level)/\(id)").setValue(
                ["name": name, "char": char, "ms": Int((time * 1000).rounded()), "at": ServerValue.timestamp()]) { _, _ in }
        }
    }

    func top(level: Int) async throws -> [TopEntry] {
        _ = try await user()
        let snap = try await read(root.child("top/l\(level)").queryOrdered(byChild: "ms").queryLimited(toFirst: 10 + UInt(min(40, SaveStore.shared.blocked.count))))
        let rows = (snap.value as? [String: [String: Any]] ?? [:]).compactMap { id, v -> TopEntry? in
            guard !SaveStore.shared.isBlocked(id), let name = v["name"] as? String, let ms = v["ms"] as? Int else { return nil }
            return TopEntry(id: id, name: SaveStore.shared.visibleName(name, id: id), char: v["char"] as? Int ?? 0, ms: ms)
        }
        return Array(rows.sorted { $0.ms < $1.ms }.prefix(10))
    }

    /// Removes the save, every leaderboard entry and the account itself.
    func deleteEverything() async throws {
        let id = try await user()
        pendingSave?.cancel()
        guard connected else { throw Failure.offline }
        var paths: [String: Any] = ["users/\(id)": NSNull()]
        for l in Levels.all { paths["top/l\(l.id)/\(id)"] = NSNull() }
        try await root.updateChildValues(paths)
        try await Auth.auth().currentUser?.delete()
        uid = nil
    }
}
