import Foundation
import NovaCore
import Observation

struct SaveData: Codable, Equatable {
    var name = ""
    var char = 0
    /// Star dust, the only currency.
    var dust = 0
    /// Best finish time (seconds) and best place per level id.
    var best: [Int: Double] = [:]
    var place: [Int: Int] = [:]
    /// Highest level index that may be raced.
    var unlocked = 0
    var races = 0
    var wins = 0
    var owned: Set<String> = []
    var equipped: Set<String> = []
    var tutorialDone = false
    var sound = true
    var music = true
    var haptics = true
    /// Optional, because saves from before build 4 don't have it.
    var blocked: [String: String]?
}

struct Costume: Identifiable {
    var id: String, name: String, desc: String, price: Int

    static let all = [
        Costume(id: "helmet", name: L("Altın Kask", "Golden Helmet"), desc: L("Parlayan altın bir kask", "A shiny golden helmet"), price: 100),
        Costume(id: "trail", name: L("Gökkuşağı Roket İzi", "Rainbow Rocket Trail"), desc: L("Koşarken gökkuşağı iz bırakır", "Leaves a rainbow behind as you run"), price: 150),
        Costume(id: "neon", name: L("Neon Renk Paketi", "Neon Color Pack"), desc: L("Karakterin neon ışıkla parlar", "Your character glows with neon light"), price: 200),
    ]
}

/// The player's progress: saved on the device right away, copied to the cloud shortly after.
@MainActor @Observable
final class SaveStore {
    static let shared = SaveStore()
    static let maxName = 14
    private static let key = "novadash.save"

    var data: SaveData {
        didSet {
            guard data != oldValue else { return }
            if let json = try? JSONEncoder().encode(data) { UserDefaults.standard.set(json, forKey: Self.key) }
            Cloud.shared.scheduleSave(data)
        }
    }

    private init() {
        data = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(SaveData.self, from: $0) } ?? SaveData()
        if !owns(data.char) { data.char = 0 }
    }

    /// Nothing worth keeping yet, so a cloud save may replace it.
    var isFresh: Bool { data.races == 0 && !data.tutorialDone && data.dust == 0 }
    var displayName: String { data.name.isEmpty ? L("Sen", "You") : data.name }
    /// What other players see: L("Sen", "You") would mean themselves to them.
    var publicName: String { data.name.isEmpty ? L("Oyuncu", "Player") : data.name }

    // MARK: Characters

    func owns(_ i: Int) -> Bool {
        guard Roster.all.indices.contains(i) else { return false }
        let c = Roster.all[i]
        return c.price == 0 || data.owned.contains("c_" + c.id)
    }
    func isOpen(_ f: Family) -> Bool { data.unlocked >= f.unlockAt }
    var ownedCount: Int { Roster.all.indices.filter(owns).count }

    func buy(char i: Int) -> Bool {
        let c = Roster.all[i]
        guard !owns(i), isOpen(c.family), data.dust >= c.price else { return false }
        data.dust -= c.price; data.owned.insert("c_" + c.id); data.char = i
        return true
    }

    // MARK: Costumes

    func buy(_ c: Costume) -> Bool {
        guard !data.owned.contains(c.id), data.dust >= c.price else { return false }
        data.dust -= c.price; data.owned.insert(c.id); data.equipped.insert(c.id)
        return true
    }
    func toggle(_ c: Costume) { if data.equipped.remove(c.id) == nil { data.equipped.insert(c.id) } }

    // MARK: Names

    static func clean(_ s: String) -> String {
        String(s.filter { !$0.isNewline && $0 != "<" && $0 != ">" }.prefix(maxName))
    }

    /// Other players see the name, so the worst words are refused.
    static func isAllowed(_ s: String) -> Bool {
        let t = s.lowercased(with: Locale(identifier: "tr_TR")).folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: "ı", with: "i").filter(\.isLetter)
        return !["orospu", "siktir", "sikis", "yarrak", "amcik", "pezevenk", "gavat", "fuck", "nigger", "faggot", "hitler", "cunt"].contains { t.contains($0) }
    }

    func reset() { data = SaveData() }
}

/// Minutes, seconds and hundredths, as shown on every clock in the game.
func raceTime(_ t: Double) -> String {
    let c = Int((t * 100).rounded(.down))
    return String(format: "%d:%02d.%02d", c / 6000, c / 100 % 60, c % 100)
}
