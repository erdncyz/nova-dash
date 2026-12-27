import NovaArt
import NovaCore
import SwiftUI

struct LevelsView: View {
    @Environment(Router.self) private var router
    @State private var store = SaveStore.shared
    @State private var world: Int
    @State private var top: LevelDef?
    @State private var friends = false
    @State private var notice: String?

    init(world: Int?) {
        _world = State(initialValue: world ?? min(Levels.worlds.count - 1, SaveStore.shared.data.unlocked / Levels.perWorld))
    }

    var body: some View {
        let W = Levels.worlds[world]
        ZStack {
            SpaceBackground(planet: .init(x: 0.94, y: 0.02), color: W.theme.planet)
            VStack(spacing: 8.u) {
                ScreenHeader(title: L("BÖLÜM SEÇ", "CHOOSE A LEVEL"), subtitle: L("İlk 3'e girersen sonraki bölüm açılır", "Finish in the top 3 to unlock the next level"), back: { router.go(.menu) }) {
                    ChipButton(title: L("Arkadaşla", "With friends"), icon: "person.2.fill") { friends = true }
                    DustBadge()
                }
                tabs
                Text("\(W.name): \(W.blurb)").font(.nova(12.5, .bold)).foregroundStyle(Color.soft).lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 14.u) {
                    ForEach(0..<Levels.perWorld, id: \.self) { k in LevelCard(level: world * Levels.perWorld + k, trophy: { top = $0 }, shut: { notice = L("Önce \($0). bölümde ilk 3'e gir", "Finish in the top 3 on level \($0) first") }) }
                }
                .id(world).transition(.opacity)
                .frame(maxHeight: .infinity)
            }
            .padding(.top, 12.u).padding(.bottom, 8.u)

            if let top { LeaderboardView(def: top) { self.top = nil }.transition(.opacity).zIndex(5) }
            if friends { FriendsView(level: min(store.data.unlocked, world * Levels.perWorld + Levels.perWorld - 1)) { friends = false }.transition(.opacity).zIndex(5) }
        }
        .animation(.easeOut(duration: 0.2), value: top?.id).animation(.easeOut(duration: 0.2), value: friends)
        .notice($notice)
    }

    private var tabs: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7.u) { ForEach(Levels.worlds.indices, id: \.self) { tab($0).id($0) } }.padding(.horizontal, 2.u).padding(.vertical, 2.u)
            }
            .onAppear { reader.scrollTo(world, anchor: .center) }
            .onChange(of: world) { _, w in withAnimation { reader.scrollTo(w, anchor: .center) } }
        }
        .frame(height: 46.u)
    }

    private func tab(_ i: Int) -> some View {
        let w = Levels.worlds[i], locked = i * Levels.perWorld > store.data.unlocked, sel = i == world
        let done = (0..<Levels.perWorld).filter { (store.data.place[i * Levels.perWorld + $0] ?? 99) <= 3 }.count
        return Button { Sound.shared.play(.click); withAnimation(.snappy) { world = i } } label: {
            HStack(spacing: 7.u) {
                Circle().fill(RadialGradient(colors: [Color(hex: mix(w.theme.planet, 0xffffff, 0.4)), Color(hex: w.theme.planet)], center: .topLeading, startRadius: 0, endRadius: 18.u)).frame(width: 18.u)
                VStack(alignment: .leading, spacing: 0) {
                    Text(w.shortName).font(.nova(12, .black)).foregroundStyle(.white)
                    if locked { Image(systemName: "lock.fill").font(.nova(9)).foregroundStyle(Color.gold) }
                    else { HStack(spacing: 2.u) { ForEach(0..<Levels.perWorld, id: \.self) { Image(systemName: $0 < done ? "star.fill" : "star").font(.nova(8)) } }.foregroundStyle(Color.gold) }
                }
            }
            .padding(.horizontal, 11.u).frame(height: 42.u)
            .background(Color(hex: w.theme.skyBottom), in: .rect(cornerRadius: 13.u))
            .overlay(RoundedRectangle(cornerRadius: 13.u).strokeBorder(sel ? Color.gold : .white.opacity(0.22), lineWidth: sel ? 2.5.u : 1.u))
            .opacity(locked && !sel ? 0.6 : 1)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(w.name), \(locked ? L("kilitli", "locked") : L("\(done)/\(Levels.perWorld) tamamlandı", "\(done)/\(Levels.perWorld) completed"))").accessibilityAddTraits(sel ? .isSelected : [])
    }
}

private struct LevelCard: View {
    let level: Int
    var trophy: (LevelDef) -> Void
    var shut: (Int) -> Void

    @Environment(Router.self) private var router
    @State private var store = SaveStore.shared
    @State private var picture: UIImage?
    @State private var map: UIImage?
    @State private var shown = false

    var body: some View {
        let d = Levels.all[level], locked = level > store.data.unlocked, place = store.data.place[level], best = store.data.best[level]
        Button {
            if locked { Sound.shared.play(.land); Haptics.warning(); shut(level) } else { Sound.shared.play(.go); Haptics.hit(); router.go(.lobby(level: level, mode: .random)) }
        } label: {
            VStack(spacing: 3.u) {
                ZStack {
                    Color(hex: d.theme.skyTop)
                    if let picture { Image(uiImage: picture).resizable().scaledToFill().transition(.opacity) }
                }
                .frame(width: 236.u, height: 108.u).clipped()
                .overlay(alignment: .topLeading) {
                    Text(L("BÖLÜM \(level + 1)", "LEVEL \(level + 1)")).font(.nova(11, .black)).foregroundStyle(.white)
                        .padding(.horizontal, 9.u).frame(height: 22.u).background(Color.ink.opacity(0.75), in: .capsule).padding(8.u)
                }
                .overlay {
                    if !locked { Image(systemName: "play.fill").font(.nova(18)).foregroundStyle(Color(hex: 0x1a1033)).frame(width: 44.u, height: 44.u).background(Color(hex: d.theme.edge), in: .circle).shadow(radius: 6) }
                }
                Text(d.name).font(.nova(17, .black)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 2.u)
                Text(d.desc).font(.nova(11, .semibold)).foregroundStyle(Color(hex: 0xe6e9ff)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).frame(height: 28.u).padding(.horizontal, 12.u)
                ZStack { if let map { Image(uiImage: map).resizable() } }.frame(width: 204.u, height: 24.u).padding(5.u).background(.black.opacity(0.28), in: .rect(cornerRadius: 8.u))
                Text(best.map { L("\(place ?? 6). sıra  •  \(raceTime($0))", "#\(place ?? 6)  •  \(raceTime($0))") } ?? L("Henüz yarışılmadı", "Not raced yet")).font(.nova(12)).foregroundStyle(best == nil ? Color.dim : .gold).padding(.top, 2.u)
                Spacer(minLength: 0)
            }
            .frame(width: 236.u).frame(maxHeight: 242.u)
            .background(Color(hex: mix(d.theme.skyBottom, 0x0b0f2e, 0.45)))
            .overlay {
                if locked {
                    VStack(spacing: 7.u) {
                        Image(systemName: "lock.fill").font(.nova(34))
                        Text(L("Bölüm \(level)'de\nilk 3'e gir", "Finish in the top 3\non level \(level)")).font(.nova(15, .black)).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: 0x05071a, 0.9))
                }
            }
            .clipShape(.rect(cornerRadius: 20.u, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20.u, style: .continuous).strokeBorder(locked ? Color.line : Color(hex: d.theme.edge), lineWidth: 2.5.u))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(locked ? L("Bölüm \(level + 1), kilitli", "Level \(level + 1), locked") : L("Bölüm \(level + 1), \(d.name)", "Level \(level + 1), \(d.name)"))
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 5.u) {
                if let place, place <= 3 {
                    Text("\(place)").font(.nova(14, .black)).foregroundStyle(Color(hex: 0x1a1033)).frame(width: 30.u, height: 30.u)
                        .background(Color(hex: [0xffd34a, 0xd7e0f0, 0xe0925a][place - 1]), in: .circle).overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 2.u))
                        .accessibilityHidden(true)
                }
                if !locked {
                    Button { Sound.shared.play(.click); trophy(d) } label: {
                        Image(systemName: "trophy.fill").font(.nova(14)).foregroundStyle(Color.gold).frame(width: 34.u, height: 34.u).background(Color.ink.opacity(0.85), in: .circle)
                            .frame(width: 44.u, height: 44.u).contentShape(Rectangle())
                    }
                    .accessibilityLabel(L("Bölüm \(level + 1) en iyi süreler", "Level \(level + 1) best times"))
                }
            }
            .padding(.top, 2.u).padding(.trailing, 4.u)
        }
        .scaleEffect(shown ? 1 : 0.92).opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(duration: 0.4, bounce: 0.35).delay(Double(level % 3) * 0.07)) { shown = true } }
        .task {
            let p = await ArtCache.level(level), m = await ArtCache.map(level)
            withAnimation(.easeOut(duration: 0.2)) { picture = p; map = m }
        }
    }
}

/// Dimmed background with a centred box, used by the leaderboard and friend dialogs.
struct Dialog<Content: View>: View {
    var border = Color.gold
    var close: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Color(hex: 0x05071a, 0.82).ignoresSafeArea().onTapGesture(perform: close).accessibilityHidden(true)
            content.padding(16.u).panel(border: border, width: 2.5, radius: 24)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }
}

private struct LeaderboardView: View {
    let def: LevelDef
    var close: () -> Void
    @State private var rows: [TopEntry]?
    @State private var offline = false
    @State private var store = SaveStore.shared
    @State private var target: OtherPlayer?
    @State private var notice: String?

    var body: some View {
        Dialog(close: close) {
            VStack(spacing: 6.u) {
                ZStack {
                    VStack(spacing: 0) {
                        Label(L("EN İYİLER", "BEST TIMES"), systemImage: "trophy.fill").font(.nova(20, .black)).foregroundStyle(Color.gold)
                        Text(L("Bölüm \(def.id + 1) • \(def.name)", "Level \(def.id + 1) • \(def.name)")).font(.nova(12, .bold)).foregroundStyle(Color.soft)
                    }
                    HStack { Spacer(); ChipButton(icon: "xmark", label: L("Kapat", "Close"), action: close) }
                }
                if offline { Text(L("Çevrimdışı: sadece kendi rekorun görünüyor", "Offline: showing only your own record")).font(.nova(12, .bold)).foregroundStyle(Color.dim) }
                Group {
                    if let rows = rows?.filter({ !store.isBlocked($0.id) }), !rows.isEmpty {
                        ScrollView { VStack(spacing: 4.u) { ForEach(Array(rows.enumerated()), id: \.element.id) { row($0, $1) } } }.scrollBounceBehavior(.basedOnSize)
                    } else if rows != nil { Text(L("Henüz kimse bitirmedi. İlk sen ol!", "Nobody has finished yet. Be the first!")).font(.nova(16)).foregroundStyle(.white) }
                    else { ProgressView().tint(.white).controlSize(.large) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: 430.u, height: 290.u)
        }
        .notice($notice)
        .playerActions($target, notice: $notice)
        .task {
            do { rows = try await Cloud.shared.top(level: def.id) } catch {
                offline = true
                let d = SaveStore.shared.data
                rows = d.best[def.id].map { [TopEntry(id: "me", name: SaveStore.shared.displayName, char: d.char, ms: Int($0 * 1000))] } ?? []
            }
        }
    }

    private func row(_ i: Int, _ r: TopEntry) -> some View {
        let me = r.id == "me" || r.id == Cloud.shared.uid
        return HStack(spacing: 10.u) {
            Text("\(i + 1)").font(.nova(15, .black)).foregroundStyle(me ? Color.ink : i < 3 ? .gold : .white).frame(width: 26.u)
            CharacterView(char: r.char, height: 32)
            Text(me ? SaveStore.shared.displayName : r.name).foregroundStyle(me ? Color.ink : .white)
            Spacer()
            Text(raceTime(Double(r.ms) / 1000)).monospacedDigit().foregroundStyle(me ? Color.ink : .white)
            if me { Color.clear.frame(width: 34.u) } else { FlagButton(player: .init(id: r.id, name: r.name), target: $target) }
        }
        .font(.nova(15)).padding(.horizontal, 10.u).frame(height: 34.u)
        .background(me ? Color.cyan : .ink.opacity(0.6), in: .rect(cornerRadius: 10.u))
        .accessibilityElement(children: .contain)
    }
}

private struct FriendsView: View {
    var level: Int
    var close: () -> Void
    @Environment(Router.self) private var router
    @State private var code = ""
    @FocusState private var typing: Bool

    var body: some View {
        Dialog(border: .amber, close: close) {
            VStack(spacing: 14.u) {
                ZStack {
                    Text(L("ARKADAŞLA YARIŞ", "RACE WITH FRIENDS")).font(.nova(20, .black)).foregroundStyle(Color.amber)
                    HStack { Spacer(); ChipButton(icon: "xmark", label: L("Kapat", "Close"), action: close) }
                }
                HStack(spacing: 16.u) {
                    VStack(spacing: 10.u) {
                        Text(L("Oda kur, çıkan kodu arkadaşlarına gönder.", "Create a room and send the code to your friends.")).font(.nova(13, .bold)).foregroundStyle(Color.soft).multilineTextAlignment(.center).frame(height: 40.u)
                        Color.clear.frame(height: 44.u).overlay { Image(systemName: "person.3.fill").font(.nova(26)).foregroundStyle(Color.amber) }
                        NovaButton(title: L("Oda kur", "Create room"), color: .amber, height: 44, width: 180) { router.go(.lobby(level: level, mode: .create)) }
                    }
                    Rectangle().fill(Color.line).frame(width: 1.5.u, height: 140.u)
                    VStack(spacing: 10.u) {
                        Text(L("Arkadaşının verdiği 5 haneli kodu yaz.", "Enter the 5-character code your friend gave you.")).font(.nova(13, .bold)).foregroundStyle(Color.soft).multilineTextAlignment(.center).frame(height: 40.u)
                        TextField("", text: $code, prompt: Text(L("KOD", "CODE")).foregroundStyle(.white.opacity(0.35)))
                            .focused($typing).textInputAutocapitalization(.characters).autocorrectionDisabled().keyboardType(.asciiCapable).submitLabel(.join)
                            .font(.nova(22, .black)).kerning(5).foregroundStyle(.white).multilineTextAlignment(.center)
                            .frame(width: 180.u, height: 44.u).background(Color.ink, in: .capsule).overlay(Capsule().strokeBorder(Color.amber, lineWidth: 2.u))
                            .onChange(of: code) { _, c in
                                let n = String(c.uppercased(with: Locale(identifier: "en_US")).filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(5))
                                if n != c { code = n }
                            }
                            .onSubmit(join).accessibilityLabel(L("Oda kodu", "Room code"))
                        NovaButton(title: L("Katıl", "Join"), height: 44, width: 180, action: join).disabled(code.count != 5)
                    }
                }
            }
            .frame(width: 430.u)
        }
    }

    private func join() { if code.count == 5 { typing = false; router.go(.lobby(level: level, mode: .join(code))) } }
}
