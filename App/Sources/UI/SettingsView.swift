import NovaCore
import SwiftUI

struct SettingsView: View {
    @Environment(Router.self) private var router
    @State private var store = SaveStore.shared
    @State private var cloud = Cloud.shared
    @State private var asking = false
    @State private var showBlocked = false
    @State private var busy = false
    @State private var notice: String?

    var body: some View {
        ZStack {
            SpaceBackground()
            VStack(spacing: 14.u) {
                ScreenHeader(title: L("AYARLAR", "SETTINGS"), back: { router.go(.menu) }) { EmptyView() }
                HStack(alignment: .top, spacing: 16.u) {
                    VStack(spacing: 0) {
                        toggle(L("Ses efektleri", "Sound effects"), "speaker.wave.2.fill", $store.data.sound)
                        Divider().overlay(Color.line)
                        toggle(L("Müzik", "Music"), "music.note", $store.data.music)
                        Divider().overlay(Color.line)
                        toggle(L("Titreşim", "Vibration"), "iphone.radiowaves.left.and.right", $store.data.haptics)
                    }
                    .padding(.horizontal, 18.u).padding(.vertical, 6.u).panel()

                    VStack(alignment: .leading, spacing: 10.u) {
                        Label(cloud.connected ? L("Buluta bağlı", "Connected to the cloud") : L("Çevrimdışı", "Offline"), systemImage: cloud.connected ? "checkmark.icloud.fill" : "icloud.slash.fill")
                            .font(.nova(16, .black)).foregroundStyle(cloud.connected ? Color.leaf : .dim)
                        Text(L("İlerlemen bu cihazda ve anonim bir hesapla bulutta saklanır. Adın ve en iyi süren sıralamada diğer oyunculara görünür.", "Your progress is kept on this device and in the cloud with an anonymous account. Other players can see your name and best times on the leaderboard."))
                            .font(.nova(12.5, .semibold)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                        NovaButton(title: busy ? L("Siliniyor…", "Deleting…") : L("Tüm verilerimi sil", "Delete all my data"), icon: "trash.fill", color: Color(hex: 0xff7a8a), height: 40) { asking = true }
                            .disabled(busy)
                        Link(destination: URL(string: "https://erdncyz.github.io/nova-dash/" + L("privacy.html", "privacy-en.html"))!) {
                            Label(L("Gizlilik politikası", "Privacy policy"), systemImage: "hand.raised.fill").font(.nova(13, .black)).foregroundStyle(Color.cyan).frame(minHeight: 32.u)
                        }
                        Button { Sound.shared.play(.click); showBlocked = true } label: {
                            Label(L("Engellenen oyuncular", "Blocked players"), systemImage: "person.fill.xmark").font(.nova(13, .black)).foregroundStyle(Color.cyan).frame(minHeight: 32.u)
                        }
                    }
                    .padding(18.u).frame(maxWidth: .infinity, alignment: .leading).panel()
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 12.u).padding(.horizontal, 4.u)
        }
        .overlay { if showBlocked { BlockedView { showBlocked = false } } }
        .notice($notice)
        .onChange(of: store.data.music) { Sound.shared.refreshMusic() }
        .alert(L("Tüm verilerin silinsin mi?", "Delete all your data?"), isPresented: $asking) {
            Button(L("Vazgeç", "Cancel"), role: .cancel) {}
            Button(L("Sil", "Delete"), role: .destructive, action: erase)
        } message: { Text(L("Karakterlerin, yıldız tozun, rekorların ve sıralamadaki sürelerin kalıcı olarak silinir. Geri alınamaz.", "Your characters, stardust, records and leaderboard times will be permanently deleted. This can't be undone.")) }
    }

    private func toggle(_ t: String, _ icon: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            Label { Text(t) } icon: { Image(systemName: icon).foregroundStyle(Color.cyan).frame(width: 26.u) }.font(.nova(16)).foregroundStyle(.white)
        }
        .tint(.cyan).frame(height: 54.u)
    }

    private func erase() {
        busy = true
        Task {
            do {
                try await Cloud.shared.deleteEverything()
                store.reset()
                router.go(.menu)
            } catch { notice = L("Silinemedi. İnternetini kontrol edip tekrar dene.", "Couldn't delete your data. Check your connection and try again.") }
            busy = false
        }
    }
}
