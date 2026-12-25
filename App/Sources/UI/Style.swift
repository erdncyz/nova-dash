import Nova3D
import NovaArt
import NovaCore
import SceneKit
import SwiftUI

/// Layout unit. Screens are designed for 844 x 390 points and scale to the device.
@MainActor
enum UI {
    static var scale: CGFloat = 1
    static func fit(_ s: CGSize) { scale = max(0.8, min(s.height / 390, s.width / 760)) }
}
extension Int { @MainActor var u: CGFloat { CGFloat(self) * UI.scale } }
extension Double { @MainActor var u: CGFloat { CGFloat(self) * UI.scale } }

extension Color {
    init(hex: Int, _ a: Double = 1) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: a) }

    static let ink = Color(hex: 0x0b0f2e), night = Color(hex: 0x070a1f), panel = Color(hex: 0x151a3f), panelOn = Color(hex: 0x2a2160)
    static let line = Color(hex: 0x3a4380), soft = Color(hex: 0xc8ceff), dim = Color(hex: 0x9aa1cc)
    static let cyan = Color(hex: 0x4ef0ff), gold = Color(hex: 0xffe066), rose = Color(hex: 0xff6fd8), amber = Color(hex: 0xffb347), leaf = Color(hex: 0x58d68d)
}

extension Font {
    @MainActor static func nova(_ size: Double, _ w: Font.Weight = .heavy) -> Font { .system(size: size.u, weight: w, design: .rounded) }
}

/// Chunky arcade button with a darker lip that presses down.
struct NovaButtonStyle: ButtonStyle {
    var color: Color
    var height = 46.0
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed, lip = 4.u, shape = RoundedRectangle(cornerRadius: min(height * 0.36, 18).u, style: .continuous)
        configuration.label
            .foregroundStyle(Color(hex: 0x141033))
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 14.u)
            .frame(height: height.u - lip)
            .background {
                shape.fill(color).overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.45), .clear, .black.opacity(0.08)], startPoint: .top, endPoint: .bottom)))
            }
            .offset(y: down ? lip : 0)
            .background { shape.fill(color).overlay(shape.fill(.black.opacity(0.42))).offset(y: lip) }
            .padding(.bottom, lip)
            .saturation(enabled ? 1 : 0.1).opacity(enabled ? 1 : 0.55)
            .animation(.easeOut(duration: 0.08), value: down)
            .contentShape(Rectangle())
    }
}

struct NovaButton: View {
    var title: String
    var icon: String?
    var color = Color.cyan
    var height = 46.0
    var width: Double?
    var action: () -> Void

    var body: some View {
        Button {
            Sound.shared.play(.click); Haptics.tap(); action()
        } label: {
            HStack(spacing: 7.u) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.nova(height * 0.38, .black))
            .frame(maxWidth: width == nil ? nil : .infinity)
        }
        .buttonStyle(NovaButtonStyle(color: color, height: height))
        .frame(width: width.map { $0.u })
    }
}

/// Quiet translucent button for corners and secondary actions.
struct ChipButton: View {
    var title: String?
    var icon: String?
    var label: String?
    var action: () -> Void

    var body: some View {
        Button {
            Sound.shared.play(.click); Haptics.tap(); action()
        } label: {
            HStack(spacing: 6.u) {
                if let icon { Image(systemName: icon) }
                if let title { Text(title) }
            }
            .font(.nova(14)).foregroundStyle(.white)
            .padding(.horizontal, title == nil ? 0 : 14.u)
            .frame(width: title == nil ? 42.u : nil, height: 42.u)
            .background(.white.opacity(0.13), in: .capsule)
            .overlay(Capsule().strokeBorder(.white.opacity(0.16)))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label ?? title ?? "")
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.94 : 1).animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

struct DustBadge: View {
    var body: some View {
        let dust = SaveStore.shared.data.dust
        HStack(spacing: 6.u) {
            Image(systemName: "sparkle")
            Text("\(dust)").contentTransition(.numericText(value: Double(dust))).monospacedDigit()
        }
        .font(.nova(16, .black)).foregroundStyle(Color.gold)
        .padding(.horizontal, 14.u).frame(height: 42.u)
        .background(Color.ink.opacity(0.65), in: .capsule)
        .overlay(Capsule().strokeBorder(Color.gold.opacity(0.35)))
        .animation(.snappy, value: dust)
        .accessibilityElement(children: .ignore).accessibilityLabel(L("\(dust) yıldız tozu", "\(dust) stardust"))
    }
}

extension View {
    func panel(_ on: Bool = false, border: Color = .line, width: Double = 1.5, radius: Double = 18) -> some View {
        background(on ? Color.panelOn.opacity(0.95) : Color.panel.opacity(0.92), in: .rect(cornerRadius: radius.u, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius.u, style: .continuous).strokeBorder(border, lineWidth: width.u))
    }
    func glow(_ c: Color, _ r: Double = 10) -> some View { shadow(color: c.opacity(0.8), radius: r.u) }
}

/// Title row shared by the sub-screens.
struct ScreenHeader<Trailing: View>: View {
    var title: String
    var subtitle: String?
    var glow = Color.cyan
    var backTitle = L("Geri", "Back")
    var back: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            HStack {
                ChipButton(title: backTitle, icon: "chevron.left", action: back)
                Spacer()
                trailing
            }
            VStack(spacing: 1.u) {
                Text(title).font(.nova(25, .black)).foregroundStyle(.white).glow(glow).accessibilityAddTraits(.isHeader)
                if let subtitle { Text(subtitle).font(.nova(12, .bold)).foregroundStyle(Color(hex: 0xffd38a)).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .padding(.horizontal, 130.u)
        }
        .frame(height: 46.u)
    }
}

// MARK: Artwork

@MainActor
enum ArtCache {
    private static var chars: [String: UIImage] = [:]
    private static var icons: [ItemKind: UIImage] = [:]
    private static var levels: [Int: UIImage] = [:]
    static let logo = UIImage(cgImage: LogoArt.wordmark(scale: 1.5))

    /// Studio portrait of a character, baked from the 3D model.
    static func char(_ i: Int, helmet: Bool = false) -> UIImage {
        let key = Roster.at(i).id + (helmet ? "-h" : "")
        if let c = chars[key] { return c }
        let img = UIImage(contentsOfFile: Bundle.main.bundlePath + "/Portraits/\(key).heic") ?? UIImage()
        chars[key] = img
        return img
    }
    static func icon(_ k: ItemKind) -> UIImage {
        if let i = icons[k] { return i }
        let img = UIImage(cgImage: IconArt.item(k))
        icons[k] = img
        return img
    }
    static func level(_ i: Int) async -> UIImage {
        if let l = levels[i] { return l }
        let img = await Task.detached(priority: .userInitiated) { UIImage(contentsOfFile: Bundle.main.bundlePath + "/Previews/\(i).heic")?.preparingForDisplay() ?? UIImage() }.value
        levels[i] = img
        return img
    }
    static func map(_ i: Int) async -> UIImage {
        if let l = levels[1000 + i] { return l }
        let img = await Task.detached(priority: .userInitiated) { UIImage(cgImage: TileArt(Levels.all[i]).miniMap(width: 220, height: 40, scale: 3)) }.value
        levels[1000 + i] = img
        return img
    }
}

/// A character standing still. `height` is the height of the artwork; feet touch the bottom edge.
/// Large ones that are `alive` are real 3D models, the others are portraits.
struct CharacterView: View {
    var char: Int
    var height: Double
    var helmet = false
    var alive = false
    var cheers = false

    var body: some View {
        let size = height * 1.24
        Group {
            if alive { LiveCharacter(char: char, helmet: helmet, cheers: cheers) } else { Image(uiImage: ArtCache.char(char, helmet: helmet)).resizable().interpolation(.high) }
        }
        .frame(width: size.u, height: size.u)
        .offset(y: (size * Studio.feet).u)
        .frame(width: height.u, height: height.u, alignment: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// An animated 3D animal on a clear background.
private struct LiveCharacter: UIViewRepresentable {
    var char: Int, helmet: Bool, cheers: Bool

    @MainActor final class Host: SCNView {
        private var animal: AnimalNode?, shown: (Int, Bool)?, link: CADisplayLink?, clock = 0.0, last: CFTimeInterval?
        var cheers = false
        private let still = UIImageView()

        init() {
            super.init(frame: .zero, options: nil)
            backgroundColor = .clear; isOpaque = false; antialiasingMode = .multisampling4X; preferredFramesPerSecond = 60
            isUserInteractionEnabled = false
            let s = SCNScene(); Studio.stage(s); scene = s
            let cam = Studio.portraitCamera(); s.rootNode.addChildNode(cam); pointOfView = cam
            still.frame = bounds; still.autoresizingMask = [.flexibleWidth, .flexibleHeight]; addSubview(still)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        func show(_ i: Int, helmet: Bool) {
            guard shown == nil || shown! != (i, helmet) else { return }
            let same = shown?.0 == i
            shown = (i, helmet)
            if same, let animal { animal.setHelmet(helmet); return }
            // the portrait stands in while the model loads
            still.image = ArtCache.char(i, helmet: helmet); still.alpha = 1
            animal?.removeFromParentNode(); animal = nil
            let c = Roster.at(i)
            Task { [weak self] in
                await Task.detached(priority: .userInitiated) { AnimalNode.preload(c) }.value
                guard let self, let shown = self.shown, shown.0 == i else { return }
                let a = AnimalNode(c)
                a.setHelmet(shown.1); a.lookAt = -0.12
                for _ in 0..<40 { a.update(Motion(.idle), dt: 1 / 60) }
                a.simdEulerAngles.y = -0.75
                _ = await self.prepare([a])
                guard self.shown?.0 == i, let s = self.scene else { return }
                s.rootNode.addChildNode(a); self.animal = a; self.clock = 0
                UIView.animate(withDuration: 0.2, delay: 0.15) { self.still.alpha = 0 }
            }
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            link?.invalidate(); link = nil; last = nil
            guard window != nil else { return }
            let l = CADisplayLink(target: Proxy(self), selector: #selector(Proxy.tick)); l.preferredFrameRateRange = .init(minimum: 30, maximum: 60, preferred: 60)
            l.add(to: .main, forMode: .common); link = l
        }
        fileprivate func step(_ t: CFTimeInterval) {
            let dt = min(0.05, last.map { t - $0 } ?? 0)
            last = t; clock += dt
            guard let animal else { return }
            // looks around, and hops for joy now and then
            let hop = cheers ? true : clock.truncatingRemainder(dividingBy: 7) > 5.4
            animal.update(Motion(hop ? .cheer : .idle), dt: dt)
            animal.simdEulerAngles.y = -0.75 + 0.22 * Float(sin(clock * 0.6))
        }
        /// Keeps the display link from holding on to the view.
        final class Proxy: NSObject {
            weak var host: Host?
            init(_ h: Host) { host = h }
            @MainActor @objc func tick(_ l: CADisplayLink) { if let host { host.step(l.timestamp) } else { l.invalidate() } }
        }
    }

    func makeUIView(context: Context) -> Host { let v = Host(); v.cheers = cheers; v.show(char, helmet: helmet); return v }
    func updateUIView(_ v: Host, context: Context) { v.cheers = cheers; v.show(char, helmet: helmet) }
}

/// Slowly drifting stars and a planet behind every menu.
struct SpaceBackground: View {
    var planet = UnitPoint(x: 0.93, y: 0.85)
    var color = 0xc58bff
    @State private var drift = false
    private static let stars = [0, 1].map { UIImage(cgImage: Backdrop.stars($0)) }

    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color(hex: 0x070a1f), Color(hex: 0x1b1650), Color(hex: 0x3a1f66)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(hex: 0xff6fd8, 0.22), .clear], center: .init(x: 0.2, y: 0.9), startRadius: 0, endRadius: g.size.width * 0.5)
                RadialGradient(colors: [Color(hex: 0x4ef0ff, 0.16), .clear], center: .init(x: 0.75, y: 0.1), startRadius: 0, endRadius: g.size.width * 0.45)
                ForEach(Self.stars.indices, id: \.self) { i in
                    let w = g.size.height * Self.stars[i].size.width / Self.stars[i].size.height
                    HStack(spacing: 0) { ForEach(0..<3, id: \.self) { _ in Image(uiImage: Self.stars[i]).resizable().frame(width: w, height: g.size.height) } }
                        .offset(x: drift ? -w : 0)
                        .animation(.linear(duration: i == 0 ? 190 : 110).repeatForever(autoreverses: false), value: drift)
                        .frame(width: g.size.width, alignment: .leading)
                }
                let r = g.size.height * 0.52
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: mix(color, 0xffffff, 0.35)), Color(hex: color), Color(hex: shade(color, 0.35))], center: .init(x: 0.3, y: 0.25), startRadius: 0, endRadius: r))
                    .frame(width: r, height: r)
                    .shadow(color: Color(hex: color, 0.5), radius: 40)
                    .position(x: g.size.width * planet.x, y: g.size.height * planet.y)
            }
        }
        .ignoresSafeArea()
        .onAppear { drift = true }
        .accessibilityHidden(true)
    }
}

/// Short message at the bottom of a screen.
struct NoticeModifier: ViewModifier {
    @Binding var text: String?
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let text {
                Text(text).font(.nova(15, .black)).foregroundStyle(Color.gold)
                    .padding(.horizontal, 18.u).padding(.vertical, 10.u)
                    .background(Color.ink.opacity(0.95), in: .capsule).overlay(Capsule().strokeBorder(Color.gold.opacity(0.4)))
                    .padding(.bottom, 14.u)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: text) { try? await Task.sleep(for: .seconds(2.2)); if !Task.isCancelled { self.text = nil } }
            }
        }
        .animation(.snappy, value: text)
    }
}
extension View { func notice(_ t: Binding<String?>) -> some View { modifier(NoticeModifier(text: t)) } }
