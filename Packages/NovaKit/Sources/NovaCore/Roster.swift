import Foundation

public enum Family: String, CaseIterable, Sendable, Identifiable {
    case cat, monkey, dog, snake
    public var id: String { rawValue }
    public var name: String {
        switch self { case .cat: "Kedigiller"; case .monkey: "Maymunlar"; case .dog: "Köpekler"; case .snake: "Yılanlar" }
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
        CharDef(id: "tekir", family: .cat, look: .tabby, name: "Tekir", color: 0x9a8f86, accent: 0x5b524c, price: 0,
                skill: SkillDef(.shield, "Dokuz Can", "12 saniye kalkan: bir saldırıyı ya da çarpmayı engeller, kalkan varken hızlı koşar.", t: 12, mul: 1.15)),
        CharDef(id: "sarman", family: .cat, look: .ginger, name: "Sarman", color: 0xffa64a, accent: 0xd9772a, price: 0,
                skill: SkillDef(.item, "Şans Patisi", "Anında rastgele bir güç kazanır.")),
        CharDef(id: "aslan", family: .cat, look: .lion, name: "Aslan", color: 0xf2c46b, accent: 0xb5651d, price: 0,
                skill: SkillDef(.roar, "Kükreme", "Yakındaki rakipleri 1,6 saniye sersemletir.", t: 1.6, rad: 280)),
        CharDef(id: "cita", family: .cat, look: .cheetah, name: "Çita", color: 0xf5c451, accent: 0x3a2a1a, price: 0,
                skill: SkillDef(.dash, "Ani Hız", "2,5 saniye boyunca çok hızlı koşar.", t: 2.5, mul: 1.7)),
        CharDef(id: "van", family: .cat, look: .van, name: "Van Kedisi", color: 0xfafaf5, accent: 0xe0a060, price: 200,
                skill: SkillDef(.airjump, "Çevik Pati", "6 saniye boyunca havadayken de zıplayabilir.", t: 6)),
        CharDef(id: "kaplan", family: .cat, look: .tiger, name: "Kaplan", color: 0xff8c2a, accent: 0x2a1a10, price: 300,
                skill: SkillDef(.leap, "Kaplan Sıçrayışı", "Çok yükseğe ve ileri dev bir sıçrayış yapar, sonra hızlı koşar.", t: 1.8, mul: 1.6, fwd: 1.5)),
        CharDef(id: "cizmeli", family: .cat, look: .boots, name: "Çizmeli Kedi", color: 0xe8a050, accent: 0x7a3dbd, price: 400,
                skill: SkillDef(.blink, "Yedi Fersah", "Sihirli çizmeleriyle parkurda ileri ışınlanır.")),
        CharDef(id: "panter", family: .cat, look: .panther, name: "Kara Panter", color: 0x2c2c3a, accent: 0xffd23a, price: 500,
                skill: SkillDef(.stunLeader, "Gölge Pençe", "Hemen önündeki rakibi 3 saniye durdurur ve hızlanır.", t: 3, mul: 1.6, ahead: true)),
        CharDef(id: "sempanze", family: .monkey, look: .chimp, name: "Şempanze", color: 0x6b4a32, accent: 0xf0c9a0, price: 450,
                skill: SkillDef(.leap, "Sarmaşık Salıncağı", "Görünmez bir sarmaşıkla ileri savrulur.", t: 2, mul: 1.5, fwd: 1.8)),
        CharDef(id: "goril", family: .monkey, look: .gorilla, name: "Goril", color: 0x3a3a44, accent: 0xb8b8c8, price: 550,
                skill: SkillDef(.roar, "Göğüs Davulu", "Geniş bir alandaki herkesi 1,3 saniye sersemletir.", t: 1.3, rad: 440)),
        CharDef(id: "orangutan", family: .monkey, look: .orangutan, name: "Orangutan", color: 0xd2652a, accent: 0xf2b07a, price: 650,
                skill: SkillDef(.airjump, "Dal Dal", "8 saniye boyunca havada da zıplar ve biraz hızlanır.", t: 8, mul: 1.15)),
        CharDef(id: "lemur", family: .monkey, look: .lemur, name: "Lemur", color: 0x9aa0aa, accent: 0xff9a2a, price: 750,
                skill: SkillDef(.dash, "Zıp Zıp Koşu", "3 saniye hızlanır, bu sırada havada da zıplayabilir.", t: 3, mul: 1.55, air: true)),
        CharDef(id: "kangal", family: .dog, look: .kangal, name: "Kangal", color: 0xe8d2a8, accent: 0x2a2420, price: 650,
                skill: SkillDef(.shield, "Koruyucu", "8 saniye kalkan; bu sürede dokunan rakip sersemler.", t: 8, thorns: true)),
        CharDef(id: "dalmacyali", family: .dog, look: .dalmatian, name: "Dalmaçyalı", color: 0xffffff, accent: 0x1b1b22, price: 750,
                skill: SkillDef(.item, "Benekli Şans", "Anında rastgele bir güç alır ve kısa bir an hızlanır.", t: 0.7, mul: 1.4)),
        CharDef(id: "tazi", family: .dog, look: .greyhound, name: "Tazı", color: 0xb8bcc6, accent: 0x7c808c, price: 850,
                skill: SkillDef(.dash, "Rüzgâr Tazısı", "2,5 saniye boyunca en yüksek hızla koşar.", t: 2.5, mul: 1.7)),
        CharDef(id: "sosis", family: .dog, look: .dachshund, name: "Sosis Köpek", color: 0xa0522d, accent: 0x6a3018, price: 950,
                skill: SkillDef(.blink, "Tünel Kazıcı", "Yerin altından kazıp ileride çıkar.")),
        CharDef(id: "kobra", family: .snake, look: .cobra, name: "Kobra", color: 0xc9a227, accent: 0x3a2a10, price: 850,
                skill: SkillDef(.freezeAll, "Hipnoz Bakışı", "Tüm rakipleri 1 saniye dondurur.", t: 1, ready: 20)),
        CharDef(id: "piton", family: .snake, look: .python, name: "Piton", color: 0x7a9a3a, accent: 0x3a4a18, price: 950,
                skill: SkillDef(.stunLeader, "Sıkıştırma", "Lideri 4 saniye sıkıştırıp durdurur ve hızlanır.", t: 4, mul: 1.4, ready: 12)),
        CharDef(id: "engerek", family: .snake, look: .viper, name: "Engerek", color: 0x8a6a9a, accent: 0x3a2040, price: 1050,
                skill: SkillDef(.swap, "Sinsi Takas", "Hemen önündeki rakiple yer değiştirir.", ready: 15)),
        CharDef(id: "cingirak", family: .snake, look: .rattle, name: "Çıngıraklı", color: 0xc8a070, accent: 0x6a4a2a, price: 1150,
                skill: SkillDef(.roar, "Çıngırak Korkusu", "Yakındaki rakipleri 1,6 saniye dondurur.", t: 1.6, rad: 380, freeze: true)),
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
