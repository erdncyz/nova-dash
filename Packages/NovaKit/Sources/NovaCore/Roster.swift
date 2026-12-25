import Foundation

public enum Family: String, CaseIterable, Sendable, Identifiable {
    case cat, monkey, dog, snake
    public var id: String { rawValue }
    public var name: String {
        switch self { case .cat: L("Kedigiller", "Cats"); case .monkey: L("Maymunlar", "Monkeys"); case .dog: L("Köpekler", "Dogs"); case .snake: L("Yılanlar", "Snakes") }
    }
    /// Number of levels that must be beaten before the family goes on sale.
    public var unlockAt: Int {
        switch self { case .cat: 0; case .monkey: 8; case .dog: 15; case .snake: 22 }
    }
    public var color: Int {
        switch self { case .cat: 0xffb347; case .monkey: 0x9ad65a; case .dog: 0x4ec3ff; case .snake: 0xc58bff }
    }
}

public enum Look: String, Sendable {
    case tabby, ginger, lion, cheetah, van, tiger, boots, panther
    case chimp, gorilla, orangutan, lemur
    case kangal, dalmatian, greyhound, dachshund
    case cobra, python, viper, rattle
}

public struct CharDef: Sendable, Identifiable {
    public var id: String, family: Family, look: Look, name: String, color: Int, accent: Int, price: Int, skill: SkillDef
}

public enum Roster {
    /// Order matters: saves and online messages refer to characters by index.
    public static let all: [CharDef] = [
        CharDef(id: "tekir", family: .cat, look: .tabby, name: L("Tekir", "Tabby"), color: 0x9a8f86, accent: 0x5b524c, price: 0,
                skill: SkillDef(.shield, L("Dokuz Can", "Nine Lives"), L("12 saniye kalkan: bir saldırıyı ya da çarpmayı engeller, kalkan varken hızlı koşar.", "12-second shield: blocks one attack or crash and runs faster while it lasts."), t: 12, mul: 1.15)),
        CharDef(id: "sarman", family: .cat, look: .ginger, name: L("Sarman", "Ginger"), color: 0xffa64a, accent: 0xd9772a, price: 0,
                skill: SkillDef(.item, L("Şans Patisi", "Lucky Paw"), L("Anında rastgele bir güç kazanır.", "Gets a random power-up instantly."))),
        CharDef(id: "aslan", family: .cat, look: .lion, name: L("Aslan", "Lion"), color: 0xf2c46b, accent: 0xb5651d, price: 0,
                skill: SkillDef(.roar, L("Kükreme", "Mighty Roar"), L("Yakındaki rakipleri 1,6 saniye sersemletir.", "Stuns nearby rivals for 1.6 seconds."), t: 1.6, rad: 280)),
        CharDef(id: "cita", family: .cat, look: .cheetah, name: L("Çita", "Cheetah"), color: 0xf5c451, accent: 0x3a2a1a, price: 0,
                skill: SkillDef(.dash, L("Ani Hız", "Sprint"), L("2,5 saniye boyunca çok hızlı koşar.", "Runs very fast for 2.5 seconds."), t: 2.5, mul: 1.7)),
        CharDef(id: "van", family: .cat, look: .van, name: L("Van Kedisi", "Van Cat"), color: 0xfafaf5, accent: 0xe0a060, price: 200,
                skill: SkillDef(.airjump, L("Çevik Pati", "Nimble Paws"), L("6 saniye boyunca havadayken de zıplayabilir.", "Can jump in mid-air for 6 seconds."), t: 6)),
        CharDef(id: "kaplan", family: .cat, look: .tiger, name: L("Kaplan", "Tiger"), color: 0xff8c2a, accent: 0x2a1a10, price: 300,
                skill: SkillDef(.leap, L("Kaplan Sıçrayışı", "Tiger Leap"), L("Çok yükseğe ve ileri dev bir sıçrayış yapar, sonra hızlı koşar.", "Makes a huge leap up and forward, then runs fast."), t: 1.8, mul: 1.6, fwd: 1.5)),
        CharDef(id: "cizmeli", family: .cat, look: .boots, name: L("Çizmeli Kedi", "Puss in Boots"), color: 0xe8a050, accent: 0x7a3dbd, price: 400,
                skill: SkillDef(.blink, L("Yedi Fersah", "Seven Leagues"), L("Sihirli çizmeleriyle parkurda ileri ışınlanır.", "Teleports ahead with a pair of magic boots."))),
        CharDef(id: "panter", family: .cat, look: .panther, name: L("Kara Panter", "Panther"), color: 0x2c2c3a, accent: 0xffd23a, price: 500,
                skill: SkillDef(.stunLeader, L("Gölge Pençe", "Shadow Claw"), L("Hemen önündeki rakibi 3 saniye durdurur ve hızlanır.", "Stops the rival just ahead for 3 seconds and speeds up."), t: 3, mul: 1.6, ahead: true)),
        CharDef(id: "sempanze", family: .monkey, look: .chimp, name: L("Şempanze", "Chimp"), color: 0x6b4a32, accent: 0xf0c9a0, price: 450,
                skill: SkillDef(.leap, L("Sarmaşık Salıncağı", "Vine Swing"), L("Görünmez bir sarmaşıkla ileri savrulur.", "Swings forward on an invisible vine."), t: 2, mul: 1.5, fwd: 1.8)),
        CharDef(id: "goril", family: .monkey, look: .gorilla, name: L("Goril", "Gorilla"), color: 0x3a3a44, accent: 0xb8b8c8, price: 550,
                skill: SkillDef(.roar, L("Göğüs Davulu", "Chest Drum"), L("Geniş bir alandaki herkesi 1,3 saniye sersemletir.", "Stuns everyone in a wide area for 1.3 seconds."), t: 1.3, rad: 440)),
        CharDef(id: "orangutan", family: .monkey, look: .orangutan, name: "Orangutan", color: 0xd2652a, accent: 0xf2b07a, price: 650,
                skill: SkillDef(.airjump, L("Dal Dal", "Branch Hopper"), L("8 saniye boyunca havada da zıplar ve biraz hızlanır.", "Can jump in mid-air for 8 seconds and runs a bit faster."), t: 8, mul: 1.15)),
        CharDef(id: "lemur", family: .monkey, look: .lemur, name: "Lemur", color: 0x9aa0aa, accent: 0xff9a2a, price: 750,
                skill: SkillDef(.dash, L("Zıp Zıp Koşu", "Bouncy Dash"), L("3 saniye hızlanır, bu sırada havada da zıplayabilir.", "Speeds up for 3 seconds and can jump in mid-air."), t: 3, mul: 1.55, air: true)),
        CharDef(id: "kangal", family: .dog, look: .kangal, name: "Kangal", color: 0xe8d2a8, accent: 0x2a2420, price: 650,
                skill: SkillDef(.shield, L("Koruyucu", "Guardian"), L("8 saniye kalkan; bu sürede dokunan rakip sersemler.", "8-second shield that stuns any rival who touches it."), t: 8, thorns: true)),
        CharDef(id: "dalmacyali", family: .dog, look: .dalmatian, name: L("Dalmaçyalı", "Dalmatian"), color: 0xffffff, accent: 0x1b1b22, price: 750,
                skill: SkillDef(.item, L("Benekli Şans", "Spotted Luck"), L("Anında rastgele bir güç alır ve kısa bir an hızlanır.", "Gets a random power-up and a short burst of speed."), t: 0.7, mul: 1.4)),
        CharDef(id: "tazi", family: .dog, look: .greyhound, name: L("Tazı", "Greyhound"), color: 0xb8bcc6, accent: 0x7c808c, price: 850,
                skill: SkillDef(.dash, L("Rüzgâr Tazısı", "Wind Runner"), L("2,5 saniye boyunca en yüksek hızla koşar.", "Runs at top speed for 2.5 seconds."), t: 2.5, mul: 1.7)),
        CharDef(id: "sosis", family: .dog, look: .dachshund, name: L("Sosis Köpek", "Dachshund"), color: 0xa0522d, accent: 0x6a3018, price: 950,
                skill: SkillDef(.blink, L("Tünel Kazıcı", "Tunnel Digger"), L("Yerin altından kazıp ileride çıkar.", "Digs underground and pops up further ahead."))),
        CharDef(id: "kobra", family: .snake, look: .cobra, name: L("Kobra", "Cobra"), color: 0xc9a227, accent: 0x3a2a10, price: 850,
                skill: SkillDef(.freezeAll, L("Hipnoz Bakışı", "Hypnotic Gaze"), L("Tüm rakipleri 1 saniye dondurur.", "Freezes every rival for 1 second."), t: 1, ready: 20)),
        CharDef(id: "piton", family: .snake, look: .python, name: L("Piton", "Python"), color: 0x7a9a3a, accent: 0x3a4a18, price: 950,
                skill: SkillDef(.stunLeader, L("Sıkıştırma", "Big Squeeze"), L("Lideri 4 saniye sıkıştırıp durdurur ve hızlanır.", "Squeezes the leader to a stop for 4 seconds and speeds up."), t: 4, mul: 1.4, ready: 12)),
        CharDef(id: "engerek", family: .snake, look: .viper, name: L("Engerek", "Viper"), color: 0x8a6a9a, accent: 0x3a2040, price: 1050,
                skill: SkillDef(.swap, L("Sinsi Takas", "Sneaky Swap"), L("Hemen önündeki rakiple yer değiştirir.", "Swaps places with the rival just ahead."), ready: 15)),
        CharDef(id: "cingirak", family: .snake, look: .rattle, name: L("Çıngıraklı", "Rattler"), color: 0xc8a070, accent: 0x6a4a2a, price: 1150,
                skill: SkillDef(.roar, L("Çıngırak Korkusu", "Rattle Scare"), L("Yakındaki rakipleri 1,6 saniye dondurur.", "Freezes nearby rivals for 1.6 seconds."), t: 1.6, rad: 380, freeze: true)),
    ]

    public static func at(_ i: Int) -> CharDef { all.indices.contains(i) ? all[i] : all[0] }

    /// Bots for the empty seats. Later levels meet later families more often.
    public static func rivals(level: Int, excluding used: Set<Int>, count: Int) -> [Int] {
        let favourite = Family.allCases[min(3, max(0, level) / 10)]
        return all.indices.filter { !used.contains($0) }
            .map { (i: $0, k: Double.random(in: 0..<1) - (all[$0].family == favourite ? 0.35 : 0)) }
            .sorted { $0.k < $1.k }.prefix(count).map(\.i)
    }
}
