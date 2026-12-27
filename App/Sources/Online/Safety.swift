import FirebaseDatabase
import NovaCore
import SwiftUI

/// Another real player whose name is on screen.
struct OtherPlayer: Equatable {
    var id: String, name: String
}

enum ReportReason: String {
    case name, cheating
}

extension SaveStore {
    /// More than this would not fit in the cloud save.
    static let maxBlocked = 200

    /// Blocked players by account id, with the name they had.
    var blocked: [String: String] { data.blocked ?? [:] }
    func isBlocked(_ id: String) -> Bool { data.blocked?[id] != nil }
    func block(_ p: OtherPlayer) -> Bool {
        guard isBlocked(p.id) || blocked.count < Self.maxBlocked else { return false }
        data.blocked = blocked.merging([p.id: p.name]) { $1 }
        return true
    }
    func unblock(_ id: String) { data.blocked?[id] = nil }

    /// The name to show for another player: blocked players and offensive names stay hidden.
    func visibleName(_ name: String, id: String) -> String {
        isBlocked(id) || !Self.isAllowed(name) ? L("Oyuncu", "Player") : name
    }
}

extension Cloud {
    /// Goes to the developer only: the database rules let nobody read reports. One per player and reporter.
    func report(_ p: OtherPlayer, _ reason: ReportReason) async throws {
        let id = try await user()
        guard connected else { throw Failure.offline }
        try await withTimeout(6) {
            _ = try await self.root.child("reports/\(p.id)/\(id)").setValue(["name": p.name, "reason": reason.rawValue, "at": ServerValue.timestamp()])
        }
    }
}

/// Small flag next to another player's name.
struct FlagButton: View {
    var player: OtherPlayer
    @Binding var target: OtherPlayer?

    var body: some View {
        Button { Sound.shared.play(.click); target = player } label: {
            Image(systemName: "flag.fill").font(.nova(12)).foregroundStyle(Color.soft).frame(width: 34.u, height: 34.u).contentShape(Rectangle())
        }
        .accessibilityLabel(L("\(player.name): bildir veya engelle", "Report or block \(player.name)"))
    }
}

private struct PlayerActions: ViewModifier {
    @Binding var target: OtherPlayer?
    @Binding var notice: String?
    @State private var shown: OtherPlayer?

    func body(content: Content) -> some View {
        content
            .onChange(of: target) { _, t in if let t { shown = t } }
            .alert(shown?.name ?? "", isPresented: Binding { target != nil } set: { if !$0 { target = nil } }) {
                if let p = shown {
                    Button(L("Uygunsuz adı bildir", "Report offensive name")) { report(p, .name) }
                    Button(L("Hileyi bildir", "Report cheating")) { report(p, .cheating) }
                    Button(L("Oyuncuyu engelle", "Block player"), role: .destructive) { block(p) }
                }
                Button(L("Vazgeç", "Cancel"), role: .cancel) {}
            } message: {
                Text(L("Engellediğin oyuncunun adını bir daha görmezsin. Engeli Ayarlar'dan kaldırabilirsin.", "You won't see a blocked player's name again. You can unblock them in Settings."))
            }
    }

    private func report(_ p: OtherPlayer, _ reason: ReportReason) {
        Task {
            do {
                try await Cloud.shared.report(p, reason)
                notice = L("Bildirimin gönderildi, inceleyeceğiz", "Report sent. We'll review it")
            } catch { notice = L("Gönderilemedi. İnternetini kontrol et.", "Couldn't send. Check your internet connection.") }
        }
    }

    private func block(_ p: OtherPlayer) {
        notice = SaveStore.shared.block(p) ? L("Oyuncu engellendi", "Player blocked") : L("Engel listen dolu", "Your block list is full")
    }
}

extension View {
    /// Asks what to do about `target`: report, block or nothing.
    func playerActions(_ target: Binding<OtherPlayer?>, notice: Binding<String?>) -> some View {
        modifier(PlayerActions(target: target, notice: notice))
    }
}

/// Everyone the player has blocked, with a way back.
struct BlockedView: View {
    var close: () -> Void
    @State private var store = SaveStore.shared

    var body: some View {
        Dialog(close: close) {
            VStack(spacing: 8.u) {
                ZStack {
                    Text(L("ENGELLENENLER", "BLOCKED PLAYERS")).font(.nova(20, .black)).foregroundStyle(Color.gold)
                    HStack { Spacer(); ChipButton(icon: "xmark", label: L("Kapat", "Close"), action: close) }
                }
                Group {
                    if store.blocked.isEmpty { Text(L("Kimseyi engellemedin", "You haven't blocked anyone")).font(.nova(16)).foregroundStyle(.white) }
                    else {
                        ScrollView {
                            VStack(spacing: 6.u) {
                                ForEach(store.blocked.sorted { ($0.value, $0.key) < ($1.value, $1.key) }, id: \.key) { id, name in
                                    HStack {
                                        Text(name).font(.nova(15)).foregroundStyle(.white).lineLimit(1)
                                        Spacer()
                                        NovaButton(title: L("Engeli kaldır", "Unblock"), height: 34, width: 130) { store.unblock(id) }
                                    }
                                    .padding(.horizontal, 12.u).frame(height: 46.u).background(Color.ink.opacity(0.6), in: .rect(cornerRadius: 10.u))
                                }
                            }
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: 430.u, height: 270.u)
        }
    }
}
