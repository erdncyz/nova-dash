import NovaArt
import NovaCore
import SwiftUI

struct CharactersView: View {
    @Environment(Router.self) private var router
    @State private var store = SaveStore.shared
    @State private var family = Roster.at(SaveStore.shared.data.char).family
    @State private var notice: String?

    var body: some View {
        ZStack {
            SpaceBackground(planet: .init(x: 0.95, y: 0.1), color: family.color)
            VStack(spacing: 10.u) {
                ScreenHeader(title: L("KARAKTERLER", "CHARACTERS"), subtitle: L("Her karakterin yarışta 1 kez kullandığı özel bir yeteneği var", "Each character has a special power to use once per race"), glow: .amber, back: { router.go(.menu) }) { DustBadge() }
                HStack(spacing: 8.u) { ForEach(Family.allCases) { tab($0) } }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12.u) {
                        ForEach(Roster.all.indices.filter { Roster.all[$0].family == family }, id: \.self) { card($0) }
                    }
                    .padding(.horizontal, 4.u).padding(.vertical, 4.u)
                    .frame(minWidth: 0, maxHeight: .infinity)
                }
                .scrollClipDisabled()
                .id(family)
            }
            .padding(.top, 12.u).padding(.bottom, 8.u)
        }
        .notice($notice)
    }

    private func tab(_ f: Family) -> some View {
        let sel = f == family, open = store.isOpen(f), all = Roster.all.indices.filter { Roster.all[$0].family == f }
        return Button { Sound.shared.play(.click); withAnimation(.snappy) { family = f } } label: {
            HStack(spacing: 6.u) {
                if !open { Image(systemName: "lock.fill") }
                Text(f.name)
                Text("\(all.filter(store.owns).count)/\(all.count)").opacity(0.7)
            }
            .font(.nova(14, .black)).foregroundStyle(sel ? Color(hex: 0x1a1033) : .white.opacity(open ? 1 : 0.6))
            .frame(maxWidth: .infinity).frame(height: 36.u)
            .background(sel ? Color(hex: f.color) : .panel, in: .rect(cornerRadius: 13.u))
            .overlay(RoundedRectangle(cornerRadius: 13.u).strokeBorder(Color(hex: f.color, open ? 0.9 : 0.35), lineWidth: 1.5.u))
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(sel ? .isSelected : [])
    }

    private func card(_ i: Int) -> some View {
        let c = Roster.all[i], owned = store.owns(i), sel = store.data.char == i, open = store.isOpen(c.family), col = Color(hex: c.family.color)
        return VStack(spacing: 4.u) {
            ZStack(alignment: .bottom) {
                Circle().fill(RadialGradient(colors: [col.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 60.u)).frame(width: 120.u, height: 100.u)
                CharacterView(char: i, height: 102, alive: sel).saturation(owned || open ? 1 : 0.35).opacity(owned || open ? 1 : 0.75)
            }
            .frame(height: 88.u)
            Text(c.name).font(.nova(17, .black)).foregroundStyle(.white).padding(.top, 5.u)
            Label(c.skill.name, systemImage: "star.fill").font(.nova(12, .black)).foregroundStyle(Color.amber).lineLimit(1).minimumScaleFactor(0.7)
            Text(c.skill.desc).font(.nova(11.5, .semibold)).foregroundStyle(Color.soft).multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.8)
                .frame(maxHeight: .infinity, alignment: .top)
            action(i, c, owned: owned, sel: sel, open: open)
        }
        .padding(10.u)
        .frame(width: 180.u)
        .frame(maxHeight: 272.u)
        .panel(sel, border: sel ? col : .line, width: sel ? 3 : 1.5)
    }

    @ViewBuilder
    private func action(_ i: Int, _ c: CharDef, owned: Bool, sel: Bool, open: Bool) -> some View {
        if owned {
            NovaButton(title: sel ? L("Seçili", "Selected") : L("Seç", "Select"), icon: sel ? "checkmark" : nil, color: sel ? .leaf : .cyan, height: 38, width: 156) { store.data.char = i }
        } else if !open {
            NovaButton(title: L("\(c.family.unlockAt). bölüm", "Level \(c.family.unlockAt)"), icon: "lock.fill", color: Color(hex: 0x8a90b8), height: 38, width: 156) {
                notice = L("\(c.family.name) \(c.family.unlockAt). bölümü geçince açılır", "\(c.family.name) unlock after you pass level \(c.family.unlockAt)")
            }
        } else {
            NovaButton(title: "\(c.price)", icon: "sparkle", color: store.data.dust >= c.price ? .gold : Color(hex: 0x8a90b8), height: 38, width: 156) {
                if store.buy(char: i) { Sound.shared.play(.unlock); Haptics.success(); notice = L("\(c.name) senin!", "\(c.name) is yours!") }
                else { Haptics.warning(); notice = L("\(c.price - store.data.dust) yıldız tozu daha lazım", "You need \(c.price - store.data.dust) more stardust") }
            }
            .accessibilityLabel(L("\(c.price) yıldız tozuna al", "Buy for \(c.price) stardust"))
        }
    }
}
