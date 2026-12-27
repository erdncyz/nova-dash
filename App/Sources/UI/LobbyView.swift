import NovaCore
import SwiftUI

/// Waiting room: shows who joins, then starts the race.
struct LobbyView: View {
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var phase
    @State private var store = SaveStore.shared
    @State private var match: Matchmaker
    @State private var left: Int?
    @State private var shown = 1
    @State private var done = false
    @State private var target: OtherPlayer?
    @State private var notice: String?

    private let friend: Bool

    init(level: Int, mode: Matchmaker.Mode) {
        _match = State(initialValue: Matchmaker(level: level, mode: mode))
        friend = mode != .random
    }

    var body: some View {
        let def = Levels.all[match.level]
        ZStack {
            SpaceBackground(planet: .init(x: 0.95, y: 1), color: def.theme.planet)
            VStack(spacing: 10.u) {
                ScreenHeader(title: friend ? L("ARKADAŞ ODASI", "FRIENDS' ROOM") : L("ÇEVRİMİÇİ YARIŞ", "ONLINE RACE"), subtitle: L("Bölüm \(match.level + 1) • \(def.name)", "Level \(match.level + 1) • \(def.name)"), backTitle: L("Vazgeç", "Cancel"), back: quit) {
                    if match.isHost, match.phase == .waiting { levelPicker }
                }
                Text(status).font(.nova(15, .black)).foregroundStyle(failure == nil ? Color.cyan : Color(hex: 0xff9fb5)).contentTransition(.opacity)
                HStack(spacing: 10.u) { ForEach(0..<Matchmaker.maxSeats, id: \.self) { slot($0) } }.frame(maxHeight: .infinity)
                footer.frame(height: 62.u)
            }
            .padding(.top, 12.u).padding(.bottom, 8.u)
        }
        .animation(.spring(duration: 0.35, bounce: 0.35), value: visible)
        .notice($notice)
        .playerActions($target, notice: $notice)
        .task { match.start(); await run() }
        .onChange(of: phase) { _, p in if p == .background, !done { quit() } }
        .onDisappear { if !done { match.leave() } }
    }

    private var visible: [Matchmaker.Seat] { match.phase == .starting || match.phase == .offline ? Array(match.seats.prefix(shown)) : match.seats }
    private var failure: String? { if case .failed(let t) = match.phase { t } else { nil } }

    private var status: String {
        switch match.phase {
        case .connecting: friend ? L("Odaya bağlanılıyor…", "Joining the room…") : L("Rakip aranıyor…", "Looking for rivals…")
        case .waiting:
            if !friend { match.humans > 0 ? L("\(match.humans) rakip bulundu!", "Rivals found: \(match.humans)") : L("Rakip aranıyor…", "Looking for rivals…") }
            else if match.isHost { match.humans > 0 ? L("\(match.humans) arkadaşın geldi. Hazır olunca başlat!", "Friends here: \(match.humans). Start when you're ready!") : L("Arkadaşların bekleniyor…", "Waiting for your friends…") }
            else { L("Odaya girdin, başlamasını bekle", "You're in! Wait for the race to start") }
        case .starting: match.humans == 0 ? L("Yarış başlıyor!", "The race is starting!") : L("\(match.humans) oyuncu var, yarış başlıyor!", "Rivals joined: \(match.humans). Starting!")
        case .offline: L("Şu an çevrimiçi rakip yok, botlarla yarışıyorsun", "No one is online right now, so you're racing bots")
        case .failed(let t): t
        }
    }

    @ViewBuilder private var footer: some View {
        if failure != nil { NovaButton(title: L("Bölümlere dön", "Back to levels"), height: 48, width: 220, action: quit) }
        else if friend, let code = match.code, match.phase == .waiting {
            HStack(spacing: 14.u) {
                VStack(spacing: 0) {
                    Text(L("ODA KODU", "ROOM CODE")).font(.nova(10, .black)).foregroundStyle(Color.dim)
                    Text(code).font(.nova(30, .black)).kerning(5).foregroundStyle(Color.gold).textSelection(.enabled)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(L("Oda kodu", "Room code") + " " + code.map(String.init).joined(separator: " "))
                ShareLink(item: L("Nova Dash'te yarışalım! Oda kodum: \(code)", "Race me in Nova Dash! My room code: \(code)")) {
                    HStack(spacing: 6.u) { Image(systemName: "square.and.arrow.up"); Text(L("Kodu gönder", "Send code")) }.font(.nova(16, .black))
                }
                .buttonStyle(NovaButtonStyle(color: .amber, height: 46))
                if match.isHost { NovaButton(title: L("Yarışı başlat", "Start race"), icon: "flag.checkered", height: 46) { match.startNow() }.disabled(match.humans == 0) }
            }
        } else if let left, left > 0 { Text("\(left)").font(.nova(42, .black)).foregroundStyle(.white).contentTransition(.numericText(countsDown: true)).monospacedDigit() }
    }

    private var levelPicker: some View {
        HStack(spacing: 4.u) {
            ChipButton(icon: "minus", label: L("Önceki bölüm", "Previous level")) { match.setLevel(max(0, match.level - 1)) }
            ChipButton(icon: "plus", label: L("Sonraki bölüm", "Next level")) { match.setLevel(min(store.data.unlocked, Levels.all.count - 1, match.level + 1)) }
        }
    }

    private func slot(_ i: Int) -> some View {
        let seat = visible.indices.contains(i) ? visible[i] : nil
        return ZStack {
            if let s = seat {
                let c = Roster.at(s.char), col = s.kind == .me ? Color.cyan : s.kind == .online ? .leaf : .dim
                VStack(spacing: 3.u) {
                    Text(s.kind == .me ? L("SEN", "YOU") : s.kind == .online ? L("ÇEVRİMİÇİ", "ONLINE") : "BOT").font(.nova(10.5, .black)).kerning(1).foregroundStyle(col)
                    CharacterView(char: s.char, height: 112, helmet: s.kind == .me && store.data.equipped.contains("helmet"), alive: s.kind == .me).frame(height: 104.u, alignment: .bottom)
                    Text(s.kind == .online ? store.visibleName(s.name, id: s.id) : s.name).font(.nova(14, .black)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 5.u)
                    Text(c.skill.name).font(.nova(10.5, .heavy)).foregroundStyle(Color.amber).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8).frame(height: 28.u, alignment: .top)
                }
                .padding(6.u).transition(.scale(scale: 0.5).combined(with: .opacity))
                .accessibilityElement(children: .combine)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .topTrailing) {
                    if s.kind == .online, !store.isBlocked(s.id) { FlagButton(player: .init(id: s.id, name: s.name), target: $target).padding(.top, 18.u) }
                }
            } else { WaitingDots() }
        }
        .frame(maxWidth: 122.u, maxHeight: 200.u)
        .panel(seat?.kind == .me, border: seat?.kind == .me ? .cyan : seat?.kind == .online ? .leaf : .line, width: seat?.kind == .me ? 3 : 1.5)
    }

    // MARK: Flow

    private func run() async {
        while !Task.isCancelled {
            if match.phase == .starting || match.phase == .offline { break }
            if let at = match.startsAt { let n = max(0, Int(ceil(at.timeIntervalSinceNow))); if n != left { withAnimation { left = n } } }
            try? await Task.sleep(for: .seconds(0.05))
        }
        guard !Task.isCancelled else { return }
        left = nil
        shown = match.seats.count
        if match.phase == .offline { match.fillWithBots() }
        while shown < match.seats.count, !Task.isCancelled {
            shown += 1
            Sound.shared.play(.click); Haptics.tap()
            try? await Task.sleep(for: .seconds(0.16))
        }
        try? await Task.sleep(for: .seconds(0.7))
        guard !Task.isCancelled, !done else { return }
        done = true
        if let online = match.handOver() {
            router.go(.race(RaceGame(RaceSetup(level: online.info.level, seats: online.info.seats.enumerated().map { i, s in
                .init(name: i == online.meIndex ? SaveStore.shared.displayName : s.bot ? s.name : store.visibleName(match.seats.first { $0.id == s.id }?.name ?? s.name, id: s.id), char: s.char)
            }, me: online.meIndex, online: online))))
        } else {
            router.go(.race(RaceGame(RaceSetup(level: match.level, seats: match.seats.map { .init(name: $0.name, char: $0.char) }))))
        }
    }

    private func quit() {
        done = true
        match.leave()
        router.go(.levels(world: match.level / Levels.perWorld))
    }
}

private struct WaitingDots: View {
    @State private var on = false
    var body: some View {
        HStack(spacing: 6.u) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(Color.line).frame(width: 9.u).opacity(on ? 1 : 0.3).animation(.easeInOut(duration: 0.5).repeatForever().delay(Double(i) * 0.15), value: on)
            }
        }
        .onAppear { on = true }.accessibilityLabel(L("Boş yer", "Empty seat"))
    }
}
