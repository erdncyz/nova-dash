import FirebaseCore
import NovaCore
import SwiftUI

@main
struct NovaDashApp: App {
    init() {
        FirebaseApp.configure()
        Cloud.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
        }
    }
}

enum Screen: Equatable {
    case menu, chars, shop, settings
    case levels(world: Int?)
    case lobby(level: Int, mode: Matchmaker.Mode)
    /// Carries the running game, so redrawing the view can never create a second one.
    case race(RaceGame)

    static func == (a: Screen, b: Screen) -> Bool { a.key == b.key }
    var key: String {
        switch self {
        case .menu: "menu"; case .chars: "chars"; case .shop: "shop"; case .settings: "settings"; case .levels: "levels"
        case .lobby(let l, let m): "lobby\(l)\(m)"; case .race(let g): g.setup.id.uuidString
        }
    }
}

@MainActor @Observable
final class Router {
    var screen = Screen.menu
    func go(_ s: Screen) { withAnimation(.easeInOut(duration: 0.28)) { screen = s } }
}

struct RootView: View {
    @State private var router = Router()

    var body: some View {
        GeometryReader { g in
            let _ = UI.fit(CGSize(width: g.size.width + g.safeAreaInsets.leading + g.safeAreaInsets.trailing, height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom))
            ZStack {
                Color.night.ignoresSafeArea()
                Group {
                    switch router.screen {
                    case .menu: MenuView()
                    case .chars: CharactersView()
                    case .shop: ShopView()
                    case .settings: SettingsView()
                    case .levels(let w): LevelsView(world: w)
                    case .lobby(let l, let m): LobbyView(level: l, mode: m)
                    case .race(let g): RaceView(game: g)
                    }
                }
                .id(router.screen.key)
                .transition(.opacity)
            }
        }
        .environment(router)
        .onChange(of: router.screen, initial: true) { _, s in
            if case .race = s { Sound.shared.music(.race) } else { Sound.shared.music(.menu) }
        }
        #if DEBUG
        .onAppear { if let s = DebugOptions.screen { router.screen = s } }
        #endif
    }
}

#if DEBUG
/// Launch arguments for automated checks, e.g. `-screen race -level 4 -autopilot 1`.
@MainActor
enum DebugOptions {
    private static let d = UserDefaults.standard
    static var autopilot: Bool { d.bool(forKey: "autopilot") }
    /// Finish races without saving anything, and never connect to Firebase.
    static var dry: Bool { d.bool(forKey: "dry") }
    /// Race as this character, owned or not.
    static var hero: Int? { d.object(forKey: "hero") == nil ? nil : d.integer(forKey: "hero") }
    /// Wear every costume in races without buying it.
    static var costumes: Bool { d.bool(forKey: "costumes") }
    /// Keep handing the player this item and using it.
    static var item: ItemKind? { d.string(forKey: "item").flatMap(ItemKind.init) }
    static var screen: Screen? {
        let level = d.integer(forKey: "level")
        switch d.string(forKey: "screen") {
        case "race": return .race(RaceGame(.bots(level: level)))
        case "tutorial": return .race(RaceGame(.tutorial()))
        case "lobby": return .lobby(level: level, mode: .random)
        case "create": return .lobby(level: level, mode: .create)
        case "join": return .lobby(level: 0, mode: .join(d.string(forKey: "code") ?? ""))
        case "levels": return .levels(world: level / Levels.perWorld)
        case "chars": return .chars
        case "shop": return .shop
        case "settings": return .settings
        default: return nil
        }
    }
}
#endif
