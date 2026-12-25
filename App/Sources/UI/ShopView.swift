import NovaCore
import SwiftUI

struct ShopView: View {
    @Environment(Router.self) private var router
    @State private var store = SaveStore.shared
    @State private var notice: String?

    var body: some View {
        ZStack {
            SpaceBackground(planet: .init(x: 0.05, y: 0.95), color: 0xffb347)
            VStack(spacing: 14.u) {
                ScreenHeader(title: L("DÜKKÂN", "SHOP"), subtitle: L("Yarışlarda kazandığın yıldız tozuyla kostüm aç", "Unlock costumes with the stardust you win in races"), glow: .gold, back: { router.go(.menu) }) { DustBadge() }
                HStack(spacing: 18.u) { ForEach(Costume.all) { card($0) } }
                    .frame(maxHeight: .infinity)
            }
            .padding(.top, 12.u).padding(.bottom, 10.u)
        }
        .notice($notice)
    }

    private func card(_ c: Costume) -> some View {
        let owned = store.data.owned.contains(c.id), on = store.data.equipped.contains(c.id)
        return VStack(spacing: 5.u) {
            ZStack(alignment: .bottom) {
                if c.id == "neon" { Circle().fill(Color.cyan.opacity(0.6)).frame(width: 90.u).blur(radius: 18.u).offset(y: -12.u) }
                if c.id == "trail" {
                    ForEach(Array([0xff5b6e, 0xffb347, 0xffe066, 0x58d68d, 0x4ef0ff, 0x8f7bff].enumerated()), id: \.offset) { k, col in
                        Circle().fill(Color(hex: col)).frame(width: (17 - k * 2).u).offset(x: (-30 - k * 13).u, y: (-34 + (k % 2) * 6).u)
                    }
                }
                CharacterView(char: store.data.char, height: 136, helmet: c.id == "helmet", alive: on)
            }
            .frame(height: 124.u)
            Text(c.name).font(.nova(17, .black)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 8.u)
            Text(c.desc).font(.nova(12.5, .semibold)).foregroundStyle(Color.soft).multilineTextAlignment(.center).frame(maxHeight: 34.u, alignment: .top)
            if owned {
                NovaButton(title: on ? L("Çıkar", "Take off") : L("Tak", "Wear"), color: on ? .rose : .cyan, height: 42, width: 180) { store.toggle(c) }
            } else {
                NovaButton(title: "\(c.price)", icon: "sparkle", color: store.data.dust >= c.price ? .gold : Color(hex: 0x8a90b8), height: 42, width: 180) {
                    if store.buy(c) { Sound.shared.play(.unlock); Haptics.success(); notice = L("\(c.name) açıldı!", "\(c.name) unlocked!") }
                    else { Haptics.warning(); notice = L("\(c.price - store.data.dust) yıldız tozu daha lazım", "You need \(c.price - store.data.dust) more stardust") }
                }
                .accessibilityLabel(L("\(c.price) yıldız tozuna al", "Buy for \(c.price) stardust"))
            }
        }
        .padding(14.u).frame(width: 216.u)
        .panel(owned, border: on ? .gold : .line, width: on ? 3 : 1.5)
    }
}
