import Foundation
import NovaArt
import NovaCore
import Observation

/// What a race starts from.
struct RaceSetup: Identifiable {
    struct Seat { var name: String, char: Int }
    let id = UUID()
    /// -1 is the tutorial.
    var level: Int
    var seats: [Seat]
    /// Index of the player in `seats`.
    var me = 0
    var online: OnlineRace?

    @MainActor static func tutorial() -> RaceSetup {
        RaceSetup(level: -1, seats: [Seat(name: SaveStore.shared.displayName, char: SaveStore.shared.data.char)])
    }
    @MainActor static func bots(level: Int) -> RaceSetup {
        var c = SaveStore.shared.data.char
        #if DEBUG
        c = DebugOptions.hero ?? c
        #endif
        return RaceSetup(level: level, seats: [Seat(name: SaveStore.shared.displayName, char: c)]
            + Roster.rivals(level: level, excluding: [c], count: 5).map { Seat(name: Roster.at($0).name, char: $0) })
    }
}

/// Visual effects the scene draws for things that happen in the race.
@MainActor
protocol RaceEffects: AnyObject {
    func show(_ e: RacerEvent, of r: Racer)
    func show(_ e: RaceEvent)
}

/// Runs one race: fixed-step simulation, countdown, input, sounds, tutorial, online sync and results.
/// The scene draws it and the HUD observes it.
@MainActor @Observable
final class RaceGame {
    static let reward = [60, 40, 28, 18, 12, 8]

    struct Row: Identifiable, Equatable { var id: Int, name: String, char: Int, me: Bool }
    struct Toast: Equatable { var id: Int, text: String, color: Int }
    enum SkillState: Equatable { case waiting(Int), ready, used }
    struct Result {
        struct Line: Identifiable, Equatable { var id: Int, name: String, char: Int, time: Double?, reward: Int, me: Bool }
        var place: Int, finished: Bool, lines: [Line], reward: Int, record: Bool, unlocked: Bool, qualified: Bool, hasNext: Bool
    }

    // MARK: Observed by the HUD

    private(set) var clock = 0.0
    private(set) var lap = 1
    private(set) var lapTimes: [Double] = []
    private(set) var rows: [Row] = []
    private(set) var item: ItemKind?
    private(set) var skill = SkillState.waiting(8)
    private(set) var count = ""
    private(set) var toast: Toast?
    private(set) var frozenFlash = 0
    private(set) var tip: TutorialGuide.Tip?
    private(set) var result: Result?
    private(set) var tutorialDone = false
    private(set) var started = false
    var paused = false { didSet { if paused { holding = false } } }

    // MARK: Fixed

    let setup: RaceSetup
    let def: LevelDef
    let race: Race
    let player: Racer
    let chars: [CharDef]
    let laps: Int
    var isTutorial: Bool { setup.level < 0 }
    var place: Int { (rows.firstIndex(where: \.me) ?? 0) + 1 }
    /// Online races cannot be stopped for everyone.
    var canFreeze: Bool { online == nil }

    // MARK: Internals

    @ObservationIgnored weak var effects: RaceEffects?
    @ObservationIgnored private(set) var online: OnlineRace?
    @ObservationIgnored private var acc = 0.0
    /// Online: race time still to be made up after a stall.
    @ObservationIgnored private var behind = 0.0
    @ObservationIgnored private var countdown = 3.6
    @ObservationIgnored private var hudTimer = 0.0
    @ObservationIgnored private var netTimer = 0.0
    @ObservationIgnored private var outbox: [[RacerEvent]]
    @ObservationIgnored private var ended = false
    @ObservationIgnored private var closed = false
    @ObservationIgnored private var guide: TutorialGuide?
    @ObservationIgnored private var input = RacerInput()
    @ObservationIgnored var holding = false
    /// How far between two simulation steps the picture is, 0...1.
    @ObservationIgnored private(set) var alpha = 0.0
    @ObservationIgnored private(set) var previous: [TPoint]

    init(_ s: RaceSetup) {
        setup = s
        def = s.level < 0 ? Levels.tutorial : Levels.all[s.level]
        online = s.online
        race = Race(def: def, names: s.seats.map(\.name), playerIndex: s.me, seed: s.online?.info.seed ?? .random(in: 0..<65536))
        player = race.racers[s.me]
        chars = s.seats.map { Roster.at($0.char) }
        laps = s.level < 0 ? 1 : def.laps
        outbox = Array(repeating: [], count: s.seats.count)
        previous = race.racers.map { TPoint(x: $0.x, y: $0.y) }
        for (r, c) in zip(race.racers, chars) { r.skill = c.skill }
        if isTutorial { player.laps = 1; countdown = 0.7; guide = TutorialGuide(player) }
        if let o = online { connect(o); countdown = o.goDate.timeIntervalSinceNow + 0.6 }
        #if DEBUG
        if DebugOptions.autopilot { race.autopilot(s.me) }
        #endif
        refreshRanking()
    }

    // MARK: Input

    func jump() { input.jumpPressed = true; holding = true }
    func release() { holding = false }
    func useItem() { input.usePressed = true }
    func useSkill() { input.skillPressed = true }
    func turn(_ d: Int) { input.turnTo = d }

    // MARK: Loop

    func tick(_ delta: Double) {
        if closed || (paused && canFreeze) { return }
        let dt = min(delta, 0.05)
        if !race.started { runCountdown(dt) }
        #if DEBUG
        if race.started, online == nil, let item = DebugOptions.item { player.item = item; input.usePressed = Int(race.time * 60) % 150 == 0 }
        #endif

        var speed = 1.0
        if let guide {
            guide.tick(dt, input: &input, started: race.started)
            if guide.tip != tip { if tip != nil, guide.tip == nil { Sound.shared.play(.cp) }; tip = guide.tip }
            if guide.waiting { acc = 0; alpha = 1; refreshHUD(dt); return }
            if guide.slow { speed = 0.3 }
        }
        acc += dt * speed
        // online, make up for a stall bit by bit: every device stays on the same clock and nobody leaps ahead
        if online != nil {
            behind = min(2, behind + delta - dt)
            let more = min(behind, dt * 0.3)
            behind -= more; acc += more
        }
        while acc >= STEP {
            acc -= STEP
            for (i, r) in race.racers.enumerated() { previous[i] = TPoint(x: r.x, y: r.y) }
            input.jumpHeld = holding
            race.step(ended || paused ? nil : input)
            input = RacerInput()
            drainEvents()
        }
        alpha = acc / STEP
        syncOnline(dt)
        refreshHUD(dt)
        if !ended, player.finished || race.time > 300 { finish() }
    }

    private func runCountdown(_ dt: Double) {
        let before = Int(ceil(countdown - 0.6))
        if let online { countdown = online.goDate.timeIntervalSinceNow + 0.6 } else { countdown -= dt }
        let now = Int(ceil(countdown - 0.6))
        if countdown <= 0.6 {
            race.started = true; started = true
            // a device that was still loading when the race began catches up too
            behind = online == nil ? 0 : min(2, 0.6 - countdown)
            count = "GO!"; Sound.shared.play(.go); Haptics.hit()
            after(0.8) { $0.count = "" }
        } else if now <= 3, now != before || count.isEmpty { count = String(now); Sound.shared.play(.count); Haptics.tap() }
    }

    private func after(_ s: Double, _ body: @escaping (RaceGame) -> Void) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(s))
            if let self, !self.closed { body(self) }
        }
    }

    private func say(_ text: String, _ color: Int = 0xffffff) {
        let id = (toast?.id ?? 0) + 1
        toast = Toast(id: id, text: text, color: color)
        after(1.3) { if $0.toast?.id == id { $0.toast = nil } }
    }

    // MARK: HUD

    private func refreshHUD(_ dt: Double) {
        hudTimer -= dt
        guard hudTimer <= 0 else { return }
        hudTimer = 0.05
        clock = player.finished ? player.finishTime : race.time
        let l = player.finished ? laps : player.lap
        if l != lap { lap = l }
        if lapTimes != player.lapTimes { lapTimes = player.lapTimes }
        if item != player.item { item = player.item }
        let wait = Int(ceil((player.skill?.ready ?? 0) - race.time))
        let s: SkillState = player.skillUsed ? .used : wait > 0 ? .waiting(wait) : .ready
        if s != skill { skill = s; if s == .ready { Haptics.tap() } }
        refreshRanking()
        refreshResult()
    }

    private func refreshRanking() {
        let new = race.standings().map { Row(id: $0.id, name: $0.name, char: setup.seats[$0.id].char, me: $0 === player) }
        if new != rows { rows = new }
    }

    // MARK: Events

    private static let shared: Set<RacerEvent> = [.skill, .die, .comet, .shieldup, .jump, .walljump]

    private func drainEvents() {
        for r in race.racers where !r.events.isEmpty {
            for e in r.events {
                if online != nil, !r.remote, Self.shared.contains(e) { outbox[r.id].append(e) }
                if r === player { react(e) } else { overhear(e) }
                effects?.show(e, of: r)
            }
            r.events.removeAll()
        }
        for e in race.events {
            switch e.kind {
            case .timefreeze: frozenFlash += 1
            case .swap where e.target == player.id: say(L("Yer değiştirildin!", "You were swapped!"), 0xc58bff)
            default: break
            }
            effects?.show(e)
        }
        race.events.removeAll()
    }

    /// Powers of rivals can be heard too.
    private func overhear(_ e: RacerEvent) {
        switch e {
        case .bomb: Sound.shared.play(.bomb)
        case .frozen, .ice: Sound.shared.play(.freeze)
        case .timefreeze: Sound.shared.play(.timefreeze)
        default: break
        }
    }

    private func react(_ e: RacerEvent) {
        let s = Sound.shared
        switch e {
        case .jump, .swim: s.play(.jump)
        case .walljump: s.play(.wall); Haptics.tap()
        case .land: s.play(.land)
        case .die: s.play(.die); Haptics.hit(); guide?.died()
        case .checkpoint: s.play(.cp)
        case .autoturn: if player.dir < 0 { say(L("GERİ DÖN!", "TURN BACK!"), 0xffe066) }; s.play(.cp)
        case .knocked: say(L("Çarpıldın!", "You got hit!"), 0xff6fd8); s.play(.bomb); Haptics.hit()
        case .lap:
            s.play(.lap); Haptics.success()
            let n = player.lapTimes.count + 1
            if n <= laps { say(n == laps ? L("SON TUR!", "FINAL LAP!") : L("TUR \(n)", "LAP \(n)"), n == laps ? 0xffe066 : 0x4ef0ff) }
        case .item: s.play(.item); Haptics.tap(); if let i = player.item { say(i.title, i.color) }
        case .comet: s.play(.comet)
        case .bomb: s.play(.bomb); Haptics.hit()
        case .boostpad, .bounce: s.play(.boost); Haptics.tap()
        case .turn: s.play(.click)
        case .stunned: say(L("Havada kaldın!", "You're floating!"), 0xc58bff); Haptics.warning()
        case .frozen: say(L("Dondun!", "Frozen!"), 0x9fe8ff); s.play(.freeze); Haptics.warning()
        case .shieldup: s.play(.shield)
        case .blocked: say(L("Kalkan korudu!", "Shield saved you!"), 0xffe066); s.play(.shield)
        case .timefreeze: s.play(.timefreeze); say(L("Zaman durdu!", "Time stopped!"), 0x9fe8ff)
        case .ice: s.play(.freeze)
        case .finish: s.play(.win); Haptics.success()
        case .skill: s.play(.unlock); Haptics.hit(); say((player.skill?.name ?? "") + "!", 0xffb347)
        case .respawn: break
        }
    }

    // MARK: Online

    private func connect(_ o: OnlineRace) {
        for (i, r) in race.racers.enumerated() where r !== player {
            r.remote = !o.drives(i)
            r.onRemoteHit = { [weak o] kind, t in MainActor.assumeIsolated { o?.sendHit(i, kind, t) } }
        }
        race.onRemoteSwap = { [weak o] r in MainActor.assumeIsolated { o?.sendSwap(r.id, r.snapshot) } }
        o.onState = { [weak self] i, s, sentAt, events in
            guard let self, race.racers[i].remote else { return }
            race.racers[i].apply(remote: s, sentAt: sentAt, now: race.time, events: events)
        }
        o.onHit = { [weak self] from, to, kind, t in
            guard let self, !race.racers[to].remote else { return }
            let r = race.racers[to]
            if r.hit(kind, t) { race.events.append(RaceEvent(kind: .stun, x: r.x, y: r.y, by: from, target: to)) }
        }
        o.onSwap = { [weak self] to, s in
            guard let self, !race.racers[to].remote else { return }
            race.racers[to].apply(swap: s)
            if to == player.id { say(L("Yer değiştirildin!", "You were swapped!"), 0xc58bff) }
        }
        o.onLeft = { [weak self, weak o] i in
            guard let self, let o else { return }
            if !race.racers[i].finished { race.racers[i].name += " (bot)" }
            for (k, r) in race.racers.enumerated() where r.remote && o.drives(k) { r.takeOver() }
        }
        o.onLost = { [weak self] in self?.goOffline(L("Bağlantı koptu, botlarla devam", "Connection lost, racing bots now")) }
    }

    /// Leaves the shared race. Bots replace the other players so this one can still be finished.
    func goOffline(_ message: String? = nil) {
        guard let o = online else { return }
        online = nil
        o.close()
        for r in race.racers where r.remote { r.takeOver() }
        if let message { say(message, 0xff9fb5) }
    }

    private func syncOnline(_ dt: Double) {
        guard let online, race.started else { return }
        netTimer -= dt
        guard netTimer <= 0 else { return }
        netTimer = 0.1
        online.send(race.racers.filter { !$0.remote }.map { ($0.id, $0.snapshot, outbox[$0.id]) }, time: race.time)
        for i in outbox.indices { outbox[i] = [] }
    }

    func close() { closed = true; online?.close(); online = nil }

    // MARK: End

    private func finish() {
        ended = true
        holding = false
        after(1.4) { if $0.isTutorial { $0.tutorialDone = true; Sound.shared.play(.win) } else { $0.settle() } }
    }

    private func settle() {
        let store = SaveStore.shared, rank = race.standings(), id = def.id
        let place = rank.firstIndex { $0 === player } ?? 5, fin = player.finished, time = player.finishTime
        let hasNext = setup.level + 1 < Levels.all.count
        let qualified = fin && place < 3
        let record = fin && time < store.data.best[id] ?? .infinity
        let unlocked = qualified && hasNext && store.data.unlocked < setup.level + 1

        var d = store.data
        d.dust += Self.reward[place]; d.races += 1
        if place == 0, fin { d.wins += 1 }
        if record { d.best[id] = time }
        if fin { d.place[id] = min(place + 1, d.place[id] ?? 99) }
        if unlocked { d.unlocked = setup.level + 1 }
        #if DEBUG
        let save = !DebugOptions.dry
        #else
        let save = true
        #endif
        if save { store.data = d }
        if save, record { Cloud.shared.post(level: id, name: store.publicName, char: setup.seats[setup.me].char, time: time) }

        result = Result(
            place: place, finished: fin,
            lines: resultLines(place: place),
            reward: Self.reward[place], record: record, unlocked: unlocked, qualified: qualified, hasNext: hasNext)
        if unlocked { Sound.shared.play(.unlock) }
    }

    /// The final table. The player's place is already paid out, so it stays; the others keep racing around it.
    private func resultLines(place: Int) -> [Result.Line] {
        var order = race.standings().filter { $0 !== player }
        order.insert(player, at: min(place, order.count))
        return order.enumerated().map { i, r in
            .init(id: r.id, name: r.name, char: setup.seats[r.id].char, time: r.finished ? r.finishTime : nil, reward: Self.reward[i], me: r === player)
        }
    }

    /// Fills in the times of racers who finish while the results are showing.
    private func refreshResult() {
        guard let r = result else { return }
        let lines = resultLines(place: r.place)
        if lines != r.lines { result?.lines = lines }
    }
}

extension ItemKind {
    var title: String {
        switch self {
        case .comet: L("Kuyruklu Yıldız", "Comet")
        case .bomb: L("Yerçekimi Bombası", "Gravity Bomb")
        case .timefreeze: L("Zamanı Dondur", "Time Freeze")
        case .ice: L("Buz Patlaması", "Ice Blast")
        case .shield: L("Kalkan", "Shield")
        }
    }
}

extension ItemKind { var color: Int { IconArt.color(self) } }
