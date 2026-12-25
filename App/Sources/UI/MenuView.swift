import NovaCore
import SwiftUI

struct MenuView: View {
    @Environment(Router.self) private var router
    @State private var store = SaveStore.shared
    @State private var name = SaveStore.shared.data.name
    @State private var nudge = 0
    @State private var float = false
    @State private var notice: String?
    @FocusState private var typing: Bool

    private var char: CharDef { Roster.at(store.data.char) }

    var body: some View {
        ZStack {
            SpaceBackground(planet: .init(x: 0.08, y: 1.02), color: 0x7a5cff)
            HStack(alignment: .center, spacing: 18.u) {
                hero.frame(maxWidth: .infinity)
                controls.frame(width: 372.u)
            }
            .padding(.horizontal, 10.u).padding(.top, 40.u)
            .ignoresSafeArea(.keyboard)

            VStack {
                HStack(spacing: 8.u) {
                    ChipButton(icon: "gearshape.fill", label: L("Ayarlar", "Settings")) { save(); router.go(.settings) }
                    ChipButton(title: L("Nasıl oynanır", "How to play"), icon: "questionmark.circle.fill") { play(tutorial: true) }
                    Spacer()
                    if store.data.wins > 0 {
                        Label("\(store.data.wins)", systemImage: "trophy.fill").font(.nova(15, .black)).foregroundStyle(Color.amber)
                            .padding(.horizontal, 14.u).frame(height: 42.u).background(Color.ink.opacity(0.65), in: .capsule)
                            .accessibilityLabel(L("\(store.data.wins) galibiyet", "\(store.data.wins) wins"))
                    }
                    DustBadge()
                }
                Spacer()
            }
            .padding(.top, 12.u)
        }
        .contentShape(Rectangle())
        .onTapGesture { typing = false }
        .notice($notice)
        .onAppear { withAnimation(.easeInOut(duration: 1.8).repeatForever()) { float = true } }
    }

    private var hero: some View {
        let fam = Color(hex: char.family.color)
        return Button { save(); Sound.shared.play(.click); router.go(.chars) } label: {
            VStack(spacing: 8.u) {
                ZStack(alignment: .bottom) {
                    Circle().fill(RadialGradient(colors: [fam.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: 115.u)).frame(width: 230.u, height: 230.u).offset(y: 26.u)
                    Ellipse().fill(Color.panel).overlay(Ellipse().strokeBorder(fam, lineWidth: 2.5.u)).frame(width: 168.u, height: 30.u).offset(y: 14.u)
                    if store.data.equipped.contains("neon") { Circle().fill(Color.cyan.opacity(0.35)).frame(width: 130.u).blur(radius: 24.u) }
                    CharacterView(char: store.data.char, height: 208, helmet: store.data.equipped.contains("helmet"), alive: true)
                }
                .frame(height: 196.u)
                VStack(spacing: 2.u) {
                    Text(char.name).font(.nova(24, .black)).foregroundStyle(.white)
                    Label(char.skill.name, systemImage: "star.fill").font(.nova(13, .black)).foregroundStyle(Color.amber)
                }
                .padding(.top, 21.u)
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(L("\(char.name), \(char.skill.name). Karakter seç", "\(char.name), \(char.skill.name). Choose a character"))
    }

    private var controls: some View {
        VStack(spacing: 11.u) {
            Image(uiImage: ArtCache.logo).resizable().scaledToFit().frame(width: 372.u)
                .offset(y: float ? 3.u : -3.u)
                .accessibilityLabel("Nova Dash")
            Text(L("GALAKSİ GRAND PRIX  •  10 DÜNYA, 30 BÖLÜM", "GALAXY GRAND PRIX  •  10 WORLDS, 30 LEVELS")).font(.nova(11.5, .heavy)).kerning(1.2).foregroundStyle(Color(hex: 0xffd38a)).padding(.top, -8.u)

            TextField("", text: $name, prompt: Text(L("Adını yaz", "Enter your name")).foregroundStyle(.white.opacity(0.4)))
                .focused($typing).submitLabel(.done).autocorrectionDisabled().textInputAutocapitalization(.words)
                .font(.nova(18)).foregroundStyle(.white).multilineTextAlignment(.center)
                .frame(width: 300.u, height: 44.u)
                .background(Color.ink.opacity(0.85), in: .capsule)
                .overlay(Capsule().strokeBorder(nudge > 0 && name.isEmpty ? Color.rose : .cyan, lineWidth: 2.u))
                .modifier(Shake(times: nudge))
                .onChange(of: name) { _, n in let c = SaveStore.clean(n); if c != n { name = c } }
                .onChange(of: typing) { _, on in if !on { save() } }
                .accessibilityLabel(L("Kullanıcı adın", "Your player name"))

            NovaButton(title: L("OYNA", "PLAY"), icon: "play.fill", height: 58, width: 300) { play(tutorial: !store.data.tutorialDone) }
            HStack(spacing: 10.u) {
                NovaButton(title: L("Karakterler", "Characters"), icon: "pawprint.fill", color: .amber, height: 42, width: 145) { save(); router.go(.chars) }
                NovaButton(title: L("Dükkân", "Shop"), icon: "bag.fill", color: .rose, height: 42, width: 145) { save(); router.go(.shop) }
            }
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        if SaveStore.isAllowed(n) { store.data.name = n }
    }

    private func play(tutorial: Bool) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, SaveStore.isAllowed(n) else {
            withAnimation(.linear(duration: 0.35)) { nudge += 1 }
            Haptics.warning(); notice = n.isEmpty ? L("Önce adını yaz", "Enter your name first") : L("Bu ad kullanılamaz", "You can't use this name"); typing = true
            return
        }
        save(); typing = false
        router.go(tutorial ? .race(RaceGame(.tutorial())) : .levels(world: nil))
    }
}

struct Shake: GeometryEffect {
    var animatableData: CGFloat
    init(times: Int) { animatableData = CGFloat(times) }
    func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(translationX: 8 * sin(animatableData * .pi * 6), y: 0)) }
}
