import SwiftUI

struct SettingsView: View {
    @Environment(Router.self) private var router
    @State private var store = SaveStore.shared
    @State private var cloud = Cloud.shared
    @State private var asking = false
    @State private var busy = false
    @State private var notice: String?

    var body: some View {
        ZStack {
            SpaceBackground()
            VStack(spacing: 14.u) {
                ScreenHeader(title: "AYARLAR", back: { router.go(.menu) }) { EmptyView() }
                HStack(alignment: .top, spacing: 16.u) {
                    VStack(spacing: 0) {
                        toggle("Ses efektleri", "speaker.wave.2.fill", $store.data.sound)
                        Divider().overlay(Color.line)
                        toggle("Müzik", "music.note", $store.data.music)
                        Divider().overlay(Color.line)
                        toggle("Titreşim", "iphone.radiowaves.left.and.right", $store.data.haptics)
                    }
                    .padding(.horizontal, 18.u).padding(.vertical, 6.u).panel()

                    VStack(alignment: .leading, spacing: 10.u) {
                        Label(cloud.connected ? "Buluta bağlı" : "Çevrimdışı", systemImage: cloud.connected ? "checkmark.icloud.fill" : "icloud.slash.fill")
                            .font(.nova(16, .black)).foregroundStyle(cloud.connected ? Color.leaf : .dim)
                        Text("İlerlemen bu cihazda ve anonim bir hesapla bulutta saklanır. Adın ve en iyi süren sıralamada diğer oyunculara görünür.")
                            .font(.nova(12.5, .semibold)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                        NovaButton(title: busy ? "Siliniyor…" : "Tüm verilerimi sil", icon: "trash.fill", color: Color(hex: 0xff7a8a), height: 40) { asking = true }
                            .disabled(busy)
                        Link(destination: URL(string: "https://erdncyz.github.io/nova-dash/privacy.html")!) {
                            Label("Gizlilik politikası", systemImage: "hand.raised.fill").font(.nova(13, .black)).foregroundStyle(Color.cyan).frame(minHeight: 32.u)
                        }
                    }
                    .padding(18.u).frame(maxWidth: .infinity, alignment: .leading).panel()
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 12.u).padding(.horizontal, 4.u)
        }
        .notice($notice)
        .onChange(of: store.data.music) { Sound.shared.refreshMusic() }
        .alert("Tüm verilerin silinsin mi?", isPresented: $asking) {
            Button("Vazgeç", role: .cancel) {}
            Button("Sil", role: .destructive, action: erase)
        } message: { Text("Karakterlerin, yıldız tozun, rekorların ve sıralamadaki sürelerin kalıcı olarak silinir. Geri alınamaz.") }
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
            } catch { notice = "Silinemedi. İnternetini kontrol edip tekrar dene." }
            busy = false
        }
    }
}
