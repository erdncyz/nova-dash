import NovaArt
import NovaCore
import SceneKit
import SwiftUI

struct RaceView: View {
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var phase
    let game: RaceGame

    var body: some View {
        GeometryReader { g in
            let i = g.safeAreaInsets
            let size = CGSize(width: g.size.width + i.leading + i.trailing, height: g.size.height + i.top + i.bottom)
            let layout = ControlsLayout(size: size, insets: i)
            ZStack(alignment: .topLeading) {
                SceneView(game: game)
                ControlsView(game: game, layout: layout).accessibilityHidden(true)
                if game.result == nil, !game.tutorialDone { RaceHUD(game: game, layout: layout, insets: i).transition(.opacity) }
                if game.paused { PauseView(game: game, exit: leave).transition(.opacity) }
                if let r = game.result { ResultView(game: game, result: r).transition(.opacity) }
                if game.tutorialDone { TutorialEndView().transition(.opacity) }
            }
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
            .animation(.easeOut(duration: 0.2), value: game.paused).animation(.easeOut(duration: 0.3), value: game.result != nil).animation(.easeOut(duration: 0.3), value: game.tutorialDone)
        }
        .defersSystemGestures(on: .all)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; game.close() }
        .onChange(of: phase) { _, p in
            guard p != .active, game.result == nil, !game.tutorialDone else { return }
            if p == .background { game.goOffline() }
            if game.canFreeze { game.paused = true }
        }
    }

    private func leave() { router.go(game.isTutorial ? .menu : .levels(world: game.setup.level / Levels.perWorld)) }
}

private struct SceneView: UIViewRepresentable {
    let game: RaceGame

    /// Builds the 3D course in the background and starts the race once it is ready.
    final class Host: UIView {
        private var scene: RaceScene?, work: Task<Void, Never>?
        private let spinner = UIActivityIndicatorView(style: .large)

        init(game: RaceGame) {
            super.init(frame: .zero)
            backgroundColor = UIColor(hex: game.def.theme.skyTop)
            isUserInteractionEnabled = false; isAccessibilityElement = false
            spinner.color = .white; spinner.startAnimating(); addSubview(spinner)
            let def = game.def, chars = game.chars, items = game.race.boxes.map { (x: $0.x, y: $0.y) }
            work = Task { [weak self] in
                let stage = await Task.detached(priority: .userInitiated) { await RaceScene.prepare(def: def, items: items, chars: chars) }.value
                while !Task.isCancelled, let self, !(self.window != nil && self.bounds.width > self.bounds.height && self.bounds.height > 0) { try? await Task.sleep(for: .milliseconds(10)) }
                guard !Task.isCancelled, let self else { return }
                let v = SCNView(frame: self.bounds)
                v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                v.preferredFramesPerSecond = 120; v.backgroundColor = self.backgroundColor; v.isUserInteractionEnabled = false; v.alpha = 0
                #if DEBUG
                v.showsStatistics = UserDefaults.standard.bool(forKey: "fps")
                #endif
                self.addSubview(v)
                // shaders are compiled before the first frame is shown
                _ = await v.prepare([stage.scene])
                guard !Task.isCancelled else { return }
                self.scene = RaceScene(game: game, view: v, stage: stage)
                UIView.animate(withDuration: 0.3, delay: 0.05) { v.alpha = 1 } completion: { _ in self.spinner.stopAnimating() }
            }
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() { super.layoutSubviews(); spinner.center = CGPoint(x: bounds.midX, y: bounds.midY) }
        func stop() { work?.cancel(); scene?.stop(); scene = nil }
    }

    func makeUIView(context: Context) -> Host { Host(game: game) }
    func updateUIView(_ v: Host, context: Context) {}
    static func dismantleUIView(_ v: Host, coordinator: ()) { v.stop() }
}

// MARK: HUD

private struct RaceHUD: View {
    let game: RaceGame
    let layout: ControlsLayout
    let insets: EdgeInsets
    @Environment(Router.self) private var router
    @State private var intro = true
    @State private var flash = 0.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: 0x9fe8ff).opacity(flash).ignoresSafeArea().allowsHitTesting(false)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 8.u) {
                    Button { Sound.shared.play(.click); game.paused = true } label: {
                        Image(systemName: "pause.fill").font(.nova(17)).foregroundStyle(.white).frame(width: 42.u, height: 42.u).background(.black.opacity(0.4), in: .circle)
                    }
                    .buttonStyle(PressStyle()).accessibilityLabel(L("Duraklat", "Pause"))
                    if !game.isTutorial { Ranking(game: game).allowsHitTesting(false) }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4.u) {
                    if game.isTutorial { ChipButton(title: L("Öğreticiyi atla", "Skip tutorial"), icon: "forward.fill") { TutorialEndView.reward(); router.go(.lobby(level: 0, mode: .random)) } }
                    ForEach(Array(game.lapTimes.enumerated()), id: \.offset) { i, t in
                        Text(L("Tur \(i + 1)  \(raceTime(t))", "Lap \(i + 1)  \(raceTime(t))")).font(.nova(13)).monospacedDigit().foregroundStyle(.white).shadow(radius: 2).allowsHitTesting(false)
                    }
                }
            }
            .padding(.leading, max(insets.leading, 14.u)).padding(.trailing, max(insets.trailing, 14.u)).padding(.top, 12.u)

            Group {
                VStack(spacing: 0) {
                    Text(L("TUR \(game.lap)/\(game.laps)", "LAP \(game.lap)/\(game.laps)")).font(.nova(18, .black)).foregroundStyle(.white)
                    Text(raceTime(game.clock)).font(.nova(15)).monospacedDigit().foregroundStyle(Color(hex: 0xc9d1ff))
                }
                .shadow(color: .black.opacity(0.7), radius: 3).padding(.top, 10.u)
                .frame(maxWidth: .infinity)

                if intro, !game.isTutorial { introCard.frame(maxWidth: .infinity).padding(.top, 62.u).transition(.opacity) }
                if let tip = game.tip { TipView(tip: tip, layout: layout).transition(.scale(scale: 0.85).combined(with: .opacity)) }
                if let t = game.toast {
                    Text(t.text).font(.nova(27, .black)).foregroundStyle(Color(hex: t.color)).shadow(color: .black, radius: 5)
                        .id(t.id).frame(maxWidth: .infinity).padding(.top, 62.u)
                        .transition(.asymmetric(insertion: .scale(scale: 0.5).combined(with: .opacity), removal: .scale(scale: 1.1).combined(with: .opacity)))
                }
                if !game.count.isEmpty {
                    Text(game.count).font(.nova(96, .black)).foregroundStyle(.white).glow(.rose, 18)
                        .id(game.count).frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 20.u)
                        .transition(.asymmetric(insertion: .scale(scale: 1.7).combined(with: .opacity), removal: .opacity))
                }
                Buttons(game: game, layout: layout)
            }
            .allowsHitTesting(false)
        }
        .animation(.spring(duration: 0.28, bounce: 0.4), value: game.toast).animation(.spring(duration: 0.3, bounce: 0.35), value: game.count).animation(.spring(duration: 0.3), value: game.tip)
        .task { try? await Task.sleep(for: .seconds(4.4)); withAnimation { intro = false } }
        .onChange(of: game.frozenFlash) { flash = 0.25; withAnimation(.easeIn(duration: Phys.timeFreezeTime)) { flash = 0 } }
    }

    private var introCard: some View {
        VStack(spacing: 3.u) {
            Text("\(game.def.planet.uppercased(with: Language.locale))  •  \(game.def.name)").font(.nova(14, .black)).foregroundStyle(Color.gold)
            Text(game.def.desc).font(.nova(13, .bold)).foregroundStyle(.white).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20.u).padding(.vertical, 10.u).frame(maxWidth: 430.u)
        .background(Color.ink.opacity(0.8), in: .rect(cornerRadius: 16.u)).fixedSize(horizontal: false, vertical: true)
    }
}

private struct Ranking: View {
    let game: RaceGame
    var body: some View {
        VStack(alignment: .leading, spacing: 3.u) {
            ForEach(Array(game.rows.enumerated()), id: \.element.id) { i, r in
                HStack(spacing: 5.u) {
                    Text("\(i + 1)").font(.nova(12.5, .black)).contentTransition(.identity).frame(width: 14.u)
                    CharacterView(char: r.char, height: 25)
                    Text(r.name).font(.nova(11.5)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(r.me ? Color.ink : .white)
                .padding(.horizontal, 6.u).frame(width: 118.u, height: 23.u)
                .background(r.me ? Color.cyan.opacity(0.92) : .ink.opacity(0.5), in: .rect(cornerRadius: 8.u))
            }
        }
        .animation(.spring(duration: 0.35), value: game.rows)
        .accessibilityElement(children: .ignore).accessibilityLabel(L("Sıran \(game.place)", "Your place: \(game.place)"))
    }
}

private struct Buttons: View {
    let game: RaceGame
    let layout: ControlsLayout

    var body: some View {
        ZStack(alignment: .topLeading) {
            turn("arrowtriangle.left.fill", layout.left)
            turn("arrowtriangle.right.fill", layout.right)
            item.position(layout.item)
            if !game.isTutorial {
                skill.position(layout.skill)
                Text("\(game.place)/\(game.rows.count)").font(.nova(30, .black)).foregroundStyle(.white).glow(.cyan, 7).contentTransition(.numericText())
                    .animation(.snappy, value: game.place)
                    .position(x: layout.right.x + layout.turnR + 40.u, y: layout.right.y)
            }
        }
    }

    private func turn(_ icon: String, _ c: CGPoint) -> some View {
        Image(systemName: icon).font(.nova(21)).foregroundStyle(.white)
            .frame(width: layout.turnR * 2, height: layout.turnR * 2)
            .background(Color.panel.opacity(0.72), in: .circle).overlay(Circle().strokeBorder(.white.opacity(0.55), lineWidth: 2.u))
            .position(c)
    }

    private var item: some View {
        let col = game.item.map { Color(hex: $0.color) }
        return ZStack {
            Circle().fill(game.item == nil ? Color.panel.opacity(0.72) : Color.panelOn)
            Circle().strokeBorder(col ?? .line, lineWidth: 3.5.u)
            if let i = game.item { Image(uiImage: ArtCache.icon(i)).resizable().scaledToFit().padding(9.u).id(i).transition(.scale(scale: 0.2).combined(with: .opacity)) }
            else { Image(systemName: "questionmark").font(.nova(22)).foregroundStyle(Color.line) }
        }
        .frame(width: layout.itemR * 2, height: layout.itemR * 2)
        .shadow(color: col?.opacity(0.9) ?? .clear, radius: 11.u)
        .animation(.spring(duration: 0.35, bounce: 0.55), value: game.item)
    }

    private var skill: some View {
        let ready = game.skill == .ready
        return ZStack {
            Circle().fill(Color.panelOn.opacity(0.92))
            CharacterView(char: game.setup.seats[game.setup.me].char, height: 72).offset(y: 14.u).frame(width: layout.skillR * 2, height: layout.skillR * 2).clipShape(.circle).opacity(ready ? 1 : 0.4)
            Circle().strokeBorder(Color.amber.opacity(ready ? 1 : 0.4), lineWidth: 3.5.u)
            switch game.skill {
            case .waiting(let n): Text("\(n)").font(.nova(25, .black)).foregroundStyle(.white)
            case .used: Image(systemName: "checkmark").font(.nova(24, .black)).foregroundStyle(.white)
            case .ready: EmptyView()
            }
        }
        .frame(width: layout.skillR * 2, height: layout.skillR * 2)
        .overlay(alignment: .top) { Text(L("ÖZEL", "SPECIAL")).font(.nova(11, .black)).foregroundStyle(Color.amber).shadow(color: .black, radius: 2).offset(y: -16.u) }
        .shadow(color: ready ? Color.amber.opacity(0.9) : .clear, radius: 11.u)
        .scaleEffect(ready ? 1 : 0.94).animation(.spring(duration: 0.4, bounce: 0.6), value: ready)
    }
}

private struct TipView: View {
    let tip: TutorialGuide.Tip
    let layout: ControlsLayout
    @State private var pulse = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(tip.text).font(.nova(16)).foregroundStyle(.white).multilineTextAlignment(.center)
                .padding(.horizontal, 20.u).padding(.vertical, 12.u).frame(maxWidth: 470.u).fixedSize(horizontal: false, vertical: true)
                .background(Color.ink.opacity(0.9), in: .rect(cornerRadius: 18.u)).overlay(RoundedRectangle(cornerRadius: 18.u).strokeBorder(Color.cyan, lineWidth: 2.u))
                .frame(maxWidth: .infinity).padding(.top, 62.u)
            if let c = tip.control {
                ForEach(Array((c == .item ? [layout.item] : [layout.left, layout.right]).enumerated()), id: \.offset) { _, p in
                    let r = (c == .item ? layout.itemR : layout.turnR) + 9.u
                    Circle().strokeBorder(Color.gold, lineWidth: 4.u).frame(width: r * 2, height: r * 2).opacity(pulse ? 0.25 : 1).position(p)
                }
            }
        }
        .onAppear { withAnimation(.easeInOut(duration: 0.45).repeatForever()) { pulse = true } }
    }
}

// MARK: Overlays

private struct PauseView: View {
    let game: RaceGame
    var exit: () -> Void
    @State private var store = SaveStore.shared

    var body: some View {
        ZStack {
            Color(hex: 0x05071a, 0.78)
            VStack(spacing: 12.u) {
                Text(game.canFreeze ? L("DURAKLATILDI", "PAUSED") : L("MENÜ", "MENU")).font(.nova(34, .black)).foregroundStyle(.white).glow(.cyan)
                if !game.canFreeze { Text(L("Çevrimiçi yarış arkada devam ediyor", "The online race is still going")).font(.nova(14, .bold)).foregroundStyle(Color(hex: 0xff9fb5)) }
                NovaButton(title: L("Devam et", "Resume"), icon: "play.fill", height: 50, width: 260) { game.paused = false }
                HStack(spacing: 10.u) {
                    NovaButton(title: L("Ses", "Sound"), icon: store.data.sound ? "speaker.wave.2.fill" : "speaker.slash.fill", color: store.data.sound ? .gold : .dim, height: 44, width: 125) { store.data.sound.toggle() }
                    NovaButton(title: L("Müzik", "Music"), icon: store.data.music ? "music.note" : "speaker.slash.fill", color: store.data.music ? .gold : .dim, height: 44, width: 125) { store.data.music.toggle(); Sound.shared.refreshMusic() }
                }
                NovaButton(title: game.isTutorial ? L("Menüye dön", "Back to menu") : L("Yarıştan çık", "Leave race"), icon: "rectangle.portrait.and.arrow.right", color: .rose, height: 44, width: 260, action: exit)
            }
        }
        .accessibilityAddTraits(.isModal)
    }
}

private struct TutorialEndView: View {
    @Environment(Router.self) private var router
    @State private var gained = false

    /// First completion pays 50 star dust.
    @discardableResult @MainActor
    static func reward() -> Bool {
        let s = SaveStore.shared
        guard !s.data.tutorialDone else { return false }
        s.data.tutorialDone = true; s.data.dust += 50
        return true
    }

    var body: some View {
        ZStack {
            Color(hex: 0x05071a, 0.84)
            VStack(spacing: 12.u) {
                Text(L("HAZIRSIN!", "YOU'RE READY!")).font(.nova(44, .black)).foregroundStyle(Color.gold).glow(.amber, 14)
                Text(L("Şimdi Uzay İstasyonu'nda 5 rakibe karşı yarış.\nİlk 3'e girersen yeni bölüm açılır.", "Now race 5 rivals on the Space Station.\nFinish in the top 3 to unlock a new level.")).font(.nova(16)).foregroundStyle(.white).multilineTextAlignment(.center)
                if gained { Label(L("Öğretici ödülü: +50 yıldız tozu", "Tutorial reward: +50 stardust"), systemImage: "sparkle").font(.nova(16, .black)).foregroundStyle(Color.gold) }
                HStack(spacing: 14.u) {
                    NovaButton(title: L("Menü", "Menu"), color: .rose, height: 50, width: 150) { router.go(.menu) }
                    NovaButton(title: L("Yarışa başla", "Start racing"), icon: "flag.checkered", height: 50, width: 210) { router.go(.lobby(level: 0, mode: .random)) }
                }
                .padding(.top, 6.u)
            }
        }
        .onAppear { gained = Self.reward() }
        .accessibilityAddTraits(.isModal)
    }
}

private struct ResultView: View {
    let game: RaceGame
    let result: RaceGame.Result
    @Environment(Router.self) private var router
    @State private var shown = false
    @State private var pulse = false
    @State private var store = SaveStore.shared
    @State private var target: OtherPlayer?
    @State private var notice: String?

    var body: some View {
        let level = game.setup.level, champion = result.finished && result.place == 0
        ZStack {
            Color(hex: 0x05071a, 0.86)
            if champion { Confetti() }
            HStack(spacing: 22.u) {
                VStack(spacing: 7.u) {
                    Text(!result.finished ? L("SÜRE DOLDU", "TIME'S UP") : champion ? L("ŞAMPİYON!", "CHAMPION!") : L("\(result.place + 1). OLDUN", "YOU'RE #\(result.place + 1)")).font(.nova(34, .black)).foregroundStyle(champion ? Color.gold : .white).glow(champion ? .amber : .cyan, 12)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    CharacterView(char: game.setup.seats[game.setup.me].char, height: 118, helmet: SaveStore.shared.data.equipped.contains("helmet"), alive: true, cheers: result.place < 3).padding(.bottom, 8.u)
                    if result.record { Label(L("Yeni rekor: \(raceTime(game.player.finishTime))", "New record: \(raceTime(game.player.finishTime))"), systemImage: "stopwatch.fill").font(.nova(14, .black)).foregroundStyle(Color.cyan) }
                    Label(L("+\(result.reward) yıldız tozu", "+\(result.reward) stardust"), systemImage: "sparkle").font(.nova(16, .black)).foregroundStyle(Color.gold)
                    Text(message).font(.nova(14, .black)).foregroundStyle(result.qualified ? Color.cyan : Color(hex: 0xff9fb5)).multilineTextAlignment(.center)
                        .scaleEffect(result.unlocked && pulse ? 1.07 : 1)
                }
                .frame(width: 280.u)
                VStack(spacing: 5.u) {
                    ForEach(Array(result.lines.enumerated()), id: \.element.id) { i, l in
                        line(i, l).offset(x: shown ? 0 : 60.u).opacity(shown ? 1 : 0).animation(.spring(duration: 0.4, bounce: 0.25).delay(0.15 + Double(i) * 0.08), value: shown)
                    }
                    HStack(spacing: 9.u) {
                        NovaButton(title: L("Bölümler", "Levels"), color: .rose, height: 46, width: 118) { router.go(.levels(world: level / Levels.perWorld)) }
                        NovaButton(title: L("Tekrar", "Again"), icon: "arrow.clockwise", color: canNext ? .gold : .cyan, height: 46, width: canNext ? 118 : 236) { router.go(.lobby(level: level, mode: .random)) }
                        if canNext { NovaButton(title: L("Sonraki", "Next"), icon: "chevron.right.2", height: 46, width: 130) { router.go(.lobby(level: level + 1, mode: .random)) } }
                    }
                    .padding(.top, 8.u)
                }
                .frame(width: 390.u)
                .animation(.spring(duration: 0.4, bounce: 0.2), value: result.lines)
            }
        }
        .notice($notice)
        .playerActions($target, notice: $notice)
        .onAppear { shown = true; withAnimation(.easeInOut(duration: 0.4).repeatForever()) { pulse = true } }
        .accessibilityAddTraits(.isModal)
    }

    private var canNext: Bool { result.hasNext && SaveStore.shared.data.unlocked > game.setup.level }
    private var message: String {
        if result.unlocked { return L("YENİ BÖLÜM AÇILDI:\n\(Levels.all[game.setup.level + 1].name)", "NEW LEVEL UNLOCKED:\n\(Levels.all[game.setup.level + 1].name)") }
        if result.qualified { return result.hasNext ? L("İlk 3! Sonraki bölüm zaten açık.", "Top 3! The next level is already open.") : L("Galaksinin son bölümünü de geçtin!", "You've beaten the last level in the galaxy!") }
        return L("Sonraki bölüm için ilk 3'e gir.\nTekrar dene!", "Finish in the top 3 for the next level.\nTry again!")
    }

    /// The real player behind a line, if it is someone else.
    private func other(_ l: RaceGame.Result.Line) -> OtherPlayer? {
        guard !l.me, let seats = game.setup.online?.info.seats, seats.indices.contains(l.id), !seats[l.id].bot else { return nil }
        return OtherPlayer(id: seats[l.id].id, name: game.setup.seats[l.id].name)
    }

    private func line(_ i: Int, _ l: RaceGame.Result.Line) -> some View {
        let other = other(l), hidden = other.map { store.isBlocked($0.id) } ?? false
        return HStack(spacing: 9.u) {
            Text("\(i + 1)").font(.nova(16, .black)).frame(width: 20.u)
            CharacterView(char: l.char, height: 36)
            Text(hidden ? L("Oyuncu", "Player") : l.name).font(.nova(15)).lineLimit(1).minimumScaleFactor(0.7)
            if let other, !hidden { FlagButton(player: other, target: $target) }
            Spacer()
            Text(l.time.map(raceTime) ?? L("yarışta", "racing")).font(.nova(14, .bold)).monospacedDigit()
            Label("\(l.reward)", systemImage: "sparkle").font(.nova(13)).foregroundStyle(l.me ? Color.ink : .gold).frame(width: 52.u, alignment: .trailing)
        }
        .foregroundStyle(l.me ? Color.ink : .white)
        .padding(.horizontal, 12.u).frame(height: 37.u)
        .background(l.me ? Color.cyan : .panel, in: .rect(cornerRadius: 11.u))
        .accessibilityElement(children: other == nil ? .combine : .contain)
    }
}

private struct Confetti: View {
    @State private var start = Date()
    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { c, size in
                let t = tl.date.timeIntervalSince(start)
                for i in 0..<90 {
                    let k = Double(i), r = { (n: Double) in let s = sin(k * 12.9898 + n * 78.233) * 43758.5; return s - floor(s) }
                    let age = t - r(1) * 2.2
                    guard age > 0, age < 5 else { continue }
                    let x = r(2) * size.width + sin(age * 2 + k) * 24, y = -20 + age * (110 + r(3) * 130)
                    var p = c
                    p.translateBy(x: x, y: y); p.rotate(by: .radians(age * (2 + r(4) * 4)))
                    p.scaleBy(x: 1, y: cos(age * 5 + k))
                    p.fill(Path(CGRect(x: -4, y: -6, width: 8, height: 12)), with: .color([Color.gold, .cyan, .rose, Color(hex: 0x8f7bff), .leaf][i % 5]))
                }
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }
}
