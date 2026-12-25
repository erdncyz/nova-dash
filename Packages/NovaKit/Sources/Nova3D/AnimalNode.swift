import CoreGraphics
import Foundation
import NovaCore
import SceneKit
import simd

/// What an animal is doing; the rig turns it into a pose.
public struct Motion {
    public enum State { case idle, run, air, wall, swim, dizzy, frozen, cheer }
    public var state = State.idle
    /// Running speed relative to normal, and vertical speed (up positive) relative to a jump.
    public var speed = 0.0, rise = 0.0
    public init(_ state: State = .idle, speed: Double = 0, rise: Double = 0) { self.state = state; self.speed = speed; self.rise = rise }
}

/// A skinned 3D animal with procedural animation. Looks along +x, stands on y = 0, about 1.1 units tall.
public final class AnimalNode: SCNNode {
    private struct Shared { var geometry: SCNGeometry, weights: SCNGeometrySource, bones: SCNGeometrySource }
    nonisolated(unsafe) private static var cache: [String: Shared] = [:]
    private nonisolated static let lock = NSLock()
    /// Where the baked models are.
    nonisolated(unsafe) public static var folder: URL = Bundle.main.resourceURL!.appendingPathComponent("Models")

    public let char: CharDef
    private let body = SCNNode(), skin = SCNNode()
    private var bones: [SCNNode] = [], index: [String: Int] = [:]
    private var angle: [V3] = [], goal: [V3] = []
    private var lift: Float = 0, liftGoal: Float = 0
    private var phase: Float = 0, clock: Float = .random(in: 0...9), blinkIn: Float = 2, blink: Float = 0
    private var lids: [(node: SCNNode, open: Float)] = [], eyeMats: [SCNMaterial] = [], eyeArt: [CGImage] = []
    private var dizzy = false
    private var helmet: SCNNode?
    private let headTop: V3, headBone: SCNNode
    /// Turns the face towards the viewer (radians around y).
    public var lookAt: Float = 0
    public var blinks = true

    /// `low` picks the lighter model used in races.
    public init(_ c: CharDef, low: Bool = false) {
        char = c
        let plan = Animals.sculpt(c)
        for (i, j) in plan.joints.enumerated() {
            let n = SCNNode()
            n.name = j.name; n.simdPosition = j.parent < 0 ? j.at : j.at - plan.joints[j.parent].at
            bones.append(n); index[j.name] = i
            if j.parent >= 0 { bones[j.parent].addChildNode(n) }
        }
        angle = .init(repeating: .init(0, 0, 0), count: bones.count); goal = angle
        headTop = plan.headTop - plan.at("head"); headBone = bones[plan.bone("head")]
        super.init()
        addChildNode(body)
        body.addChildNode(bones[0])
        let sh = Self.shared(c, low)
        skin.geometry = sh.geometry
        let bind = plan.joints.map { NSValue(scnMatrix4: SCNMatrix4MakeTranslation(SCNFloat(-$0.at.x), SCNFloat(-$0.at.y), SCNFloat(-$0.at.z))) }
        let sk = SCNSkinner(baseGeometry: sh.geometry, bones: bones, boneInverseBindTransforms: bind, boneWeights: sh.weights, boneIndices: sh.bones)
        sk.skeleton = bones[0]
        skin.skinner = sk
        body.addChildNode(skin)
        for e in plan.eyes { addEye(e, plan.at("head")) }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private nonisolated static func shared(_ c: CharDef, _ low: Bool) -> Shared {
        let key = (low ? "lo/" : "hi/") + c.id
        lock.lock(); defer { lock.unlock() }
        if let s = cache[key] { return s }
        let m = try! ModelFile.decode(Data(contentsOf: folder.appendingPathComponent("\(key).nova")))
        let g = SCNGeometry(sources: m.sources, elements: m.elements.map(\.1))
        g.materials = m.elements.map { Materials.finish($0.0) }
        let s = Shared(geometry: g, weights: m.weights, bones: m.bones)
        cache[key] = s
        return s
    }
    /// Loads a model ahead of time; safe off the main thread.
    public nonisolated static func preload(_ c: CharDef, low: Bool = false) { _ = shared(c, low) }

    // MARK: Eyes and extras

    private func addEye(_ e: Eye, _ head: V3) {
        let holder = SCNNode()
        holder.simdPosition = e.at - head
        holder.simdOrientation = simd_quatf(angle: -e.yaw, axis: V3(0, 1, 0))
        holder.simdScale = V3(0.86, 1.08, 1) * e.radius
        let art = EyeArt.open(iris: e.iris, slit: e.slit), m = Materials.eye(art)
        let ball = SCNNode(geometry: EyeArt.dome); ball.geometry = ball.geometry!.copy() as? SCNGeometry
        ball.geometry!.materials = [m]
        let lid = SCNNode(geometry: EyeArt.lid.copy() as? SCNGeometry)
        lid.geometry!.materials = [Materials.lid(e.lid)]
        lid.simdScale = V3(repeating: 1.07)
        holder.addChildNode(ball); holder.addChildNode(lid)
        headBone.addChildNode(holder)
        lids.append((lid, e.lidOpen)); eyeMats.append(m); eyeArt.append(art)
    }

    /// The golden star helmet from the shop.
    public func setHelmet(_ on: Bool) {
        helmet?.removeFromParentNode(); helmet = nil
        guard on else { return }
        let n = SCNNode(geometry: Props.helmet())
        n.simdPosition = headTop + V3(0, -0.125, 0)
        n.simdOrientation = simd_quatf(angle: 0.08, axis: V3(0, 0, 1))
        let s: Float = char.family == .snake ? 0.72 : char.look == .greyhound ? 0.78 : char.family == .cat ? 1.02 : 0.95
        n.simdScale = V3(repeating: s)
        headBone.addChildNode(n); helmet = n
    }

    // MARK: Animation

    private func set(_ b: String, z: Float = 0, y: Float = 0, x: Float = 0) { if let i = index[b] { goal[i] = V3(x, y, z) } }

    public func update(_ m: Motion, dt: Double) {
        let d = Float(min(dt, 0.05))
        clock += d
        for i in goal.indices { goal[i] = .init(0, 0, 0) }
        liftGoal = 0
        phase += d * (char.family == .snake ? 11 : 15.5) * Float(max(0.35, min(1.5, m.speed)))
        switch char.family {
        case .cat, .dog: quad(m)
        case .monkey: biped(m)
        case .snake: snake(m)
        }
        // the face
        let turn = lookAt + (m.state == .idle ? 0.1 * sin(clock * 0.7) : 0)
        if let i = index["head"] { goal[i].y += turn }
        if m.state == .dizzy, let i = index["head"] { goal[i] += V3(0.3 * sin(clock * 8), 0, 0.2 * cos(clock * 8)) }

        let k = 1 - exp(-d * (m.state == .run ? 26 : 15))
        for i in bones.indices {
            angle[i] += (goal[i] - angle[i]) * k
            let a = angle[i]
            bones[i].simdOrientation = simd_quatf(angle: a.y, axis: V3(0, 1, 0)) * simd_quatf(angle: a.z, axis: V3(0, 0, 1)) * simd_quatf(angle: a.x, axis: V3(1, 0, 0))
        }
        lift += (liftGoal - lift) * k
        skinOffset(lift)

        // blinking
        blinkIn -= d
        if blinkIn < 0, blinks { blinkIn = .random(in: 1.6...4.8); blink = 1 }
        blink = max(0, blink - d * 6.5)
        let shut: Float = m.state == .cheer ? 0.12 : m.state == .dizzy ? 0.25 : sin(min(1, blink) * .pi)
        for l in lids {
            let open = m.state == .air ? min(1, l.open + 0.1) : l.open
            l.node.simdEulerAngles.z = -0.62 + (0.62 + 0.98) * open * (1 - shut)
        }
        if dizzy != (m.state == .dizzy) {
            dizzy.toggle()
            for (i, e) in eyeMats.enumerated() { e.diffuse.contents = dizzy ? EyeArt.spiral : eyeArt[i] }
        }
    }
    private func skinOffset(_ y: Float) { body.simdPosition.y = y }

    private func ears(_ z: Float, _ x: Float = 0) { set("earL", z: z, x: x); set("earR", z: z, x: -x) }
    private func tail(_ base: Float, _ curl: Float, wave: Float, speed: Float, side: Float = 0) {
        for i in 0..<5 { set("tail\(i)", z: (i == 0 ? base : curl) + wave * sin(clock * speed - Float(i) * 0.9), y: side * sin(clock * speed * 0.8 - Float(i) * 0.7)) }
    }

    private func quad(_ m: Motion) {
        let p = phase, short: Float = char.look == .dachshund ? 1.15 : 1, dog = char.family == .dog
        switch m.state {
        case .run:
            let a = Float(min(1.25, 0.55 + 0.5 * m.speed))
            func leg(_ n: String, _ ph: Float, _ amp: Float, _ off: Float, back: Bool) {
                let s = sin(ph), c = cos(ph)
                set(n, z: (amp * s + off) * a * short)
                set(String(n.dropLast()) + "Low" + String(n.last!), z: (back ? 0.75 * max(0, c) - 0.25 : -1.15 * max(0, c) + 0.1) * a)
            }
            leg("foreL", p, 0.95, 0.12, back: false); leg("foreR", p - 0.55, 0.95, 0.12, back: false)
            leg("hindL", p + 2.75, 0.9, -0.05, back: true); leg("hindR", p + 2.25, 0.9, -0.05, back: true)
            set("root", z: 0.085 * sin(p + 0.6) * a)
            set("hips", z: -0.16 * sin(p + 2.7) * a)
            set("chest", z: 0.1 * sin(p + 0.2) * a)
            set("head", z: -0.13 * sin(p + 0.5) * a)
            liftGoal = 0.045 * (1 + sin(2 * p * 0.5 + 1.2)) * a
            ears(0.32 + 0.16 * sin(p), 0.05 * sin(p))
            tail(0.4, dog ? 0.1 : 0.16, wave: 0.2, speed: 13)
        case .air, .swim:
            let up = Float(max(-1, min(1, m.rise)))
            let paddle: Float = m.state == .swim ? 0.5 * sin(clock * 11) : 0
            set("root", z: 0.3 * up)
            for (s, o) in [("L", Float(0)), ("R", 0.18)] {
                let q = s == "L" ? paddle : -paddle
                set("fore" + s, z: 0.95 - o + 0.2 * -up + q); set("foreLow" + s, z: -0.75 * max(0, up) - 0.15)
                set("hind" + s, z: -0.55 - 0.45 * up + o - q + (up < 0 ? 0.65 * -up : 0)); set("hindLow" + s, z: 0.35 * max(0, up))
            }
            set("head", z: -0.18 * up)
            ears(up > 0 ? 0.45 : -0.28, up > 0 ? 0 : 0.25)
            tail(up > 0 ? 0.55 : -0.45, up > 0 ? 0.12 : -0.18, wave: 0.12, speed: 8)
        case .wall:
            set("root", z: 1.02); liftGoal = 0.06
            for (s, o) in [("L", Float(0)), ("R", 0.35)] { set("fore" + s, z: 0.55 - o); set("foreLow" + s, z: -0.3); set("hind" + s, z: 0.15 + o); set("hindLow" + s, z: 0.2) }
            set("head", z: -0.5); ears(0.3); tail(0.5, -0.1, wave: 0.15, speed: 9)
        case .dizzy:
            set("root", x: 0.12 * sin(clock * 7))
            for s in ["L", "R"] { set("fore" + s, z: 0.35, x: s == "L" ? -0.3 : 0.3); set("hind" + s, z: -0.3, x: s == "L" ? -0.25 : 0.25) }
            liftGoal = -0.045; ears(-0.2, 0.4); tail(-0.3, -0.12, wave: 0.1, speed: 5)
        case .frozen: set("root", z: 0.06); set("foreL", z: 0.5); set("foreLowL", z: -0.5); ears(0.1)
        case .cheer:
            let hop = abs(sin(clock * 5.5))
            set("root", z: 0.62 + 0.1 * hop); liftGoal = 0.12 * hop + 0.05
            for (s, o) in [("L", Float(0)), ("R", 1.4)] { set("fore" + s, z: 0.75 + 0.35 * sin(clock * 11 + o)); set("foreLow" + s, z: 0.3); set("hind" + s, z: -0.55) ; set("hindLow" + s, z: 0.05) }
            set("head", z: -0.45); ears(0.1); tail(0.2, 0.12, wave: 0.25, speed: 11, side: 0.3)
        case .idle:
            let b = sin(clock * 2.3)
            set("chest", z: 0.015 * b); set("head", z: -0.02 * b + 0.02)
            liftGoal = 0
            ears(0.04 * sin(clock * 1.3) + (sin(clock * 0.9) > 0.96 ? 0.35 : 0))
            tail(0, 0, wave: dog ? 0.05 : 0.1, speed: dog ? 3 : 1.7, side: dog ? 0.32 * (sin(clock * 0.5) > -0.2 ? 1 : 0.2) : 0.12)
            if dog { for i in 0..<5 { if let t = index["tail\(i)"] { goal[t].y = 0.3 * sin(clock * 9 - Float(i) * 0.5) } } }
        }
    }

    private func biped(_ m: Motion) {
        let p = phase, big = char.look == .gorilla
        func arms(_ l: Float, _ r: Float, _ el: Float, _ er: Float, out: Float = 0) {
            set("foreL", z: l, x: -out); set("foreR", z: r, x: out); set("foreLowL", z: el); set("foreLowR", z: er)
        }
        switch m.state {
        case .run:
            let a = Float(min(1.25, 0.55 + 0.5 * m.speed)), s = sin(p), c = cos(p)
            set("root", z: big ? -0.42 : -0.26, y: 0.12 * s); set("chest", z: -0.06, y: -0.26 * s); set("head", z: big ? 0.4 : 0.24, y: 0.12 * s)
            set("hindL", z: (1.0 * s + 0.35) * a); set("hindLowL", z: (-1.25 * max(0, c) - 0.12) * a)
            set("hindR", z: (-1.0 * s + 0.35) * a); set("hindLowR", z: (-1.25 * max(0, -c) - 0.12) * a)
            arms(-1.05 * s * a, 1.05 * s * a, 1.05, 1.05, out: 0.12)
            liftGoal = 0.05 * abs(c) * a
            tail(0.25, 0.08, wave: 0.18, speed: 11)
        case .air, .swim:
            let up = Float(max(-1, min(1, m.rise))), sw: Float = m.state == .swim ? 0.6 * sin(clock * 10) : 0
            set("root", z: -0.12 + 0.1 * up)
            set("hindL", z: 1.1 * max(0, up) + 0.45 + sw); set("hindLowL", z: -1.2 * max(0, up) - 0.2)
            set("hindR", z: -0.35 * up - sw); set("hindLowR", z: -0.6)
            arms(up > 0 ? 2.5 : 1.9, up > 0 ? -0.6 : 2.2, 0.3, 0.4, out: up > 0 ? 0.15 : 0.6)
            set("head", z: 0.12 * up); tail(up > 0 ? 0.4 : -0.3, 0.1, wave: 0.15, speed: 8)
        case .wall:
            set("root", z: 0.12); arms(2.4, 1.7, 0.35, 0.5); set("hindL", z: 1.15); set("hindLowL", z: -0.9); set("hindR", z: 0.5); set("hindLowR", z: -0.7); tail(0.3, 0.1, wave: 0.1, speed: 8)
        case .dizzy: set("root", z: -0.05, x: 0.16 * sin(clock * 7)); arms(0.3, 0.3, 0.2, 0.2, out: 0.5); liftGoal = -0.02
        case .frozen: arms(1.2, -0.7, 0.8, 0.8); set("hindL", z: 0.6); set("hindLowL", z: -0.7)
        case .cheer:
            let hop = abs(sin(clock * 5.5)); liftGoal = 0.13 * hop
            arms(2.75 + 0.2 * sin(clock * 11), 2.75 - 0.2 * sin(clock * 11), 0.25, 0.25, out: 0.35)
            if big { arms(1.15 + 0.35 * sin(clock * 16), 1.15 - 0.35 * sin(clock * 16), 1.75, 1.75, out: -0.2) }
            set("hindL", z: 0.25 * hop, x: -0.1); set("hindR", z: 0.25 * hop, x: 0.1); tail(0.1, 0.1, wave: 0.25, speed: 10)
        case .idle:
            let b = sin(clock * 2.2)
            set("chest", z: 0.015 * b); arms(0.06 + 0.03 * b, 0.06 - 0.03 * b, 0.12, 0.12, out: 0.03 * b); set("head", z: -0.015 * b)
            tail(0, 0.02, wave: 0.09, speed: 1.8, side: 0.15)
        }
    }

    private func snake(_ m: Motion) {
        let moving = m.state == .run, air = m.state == .air || m.state == .swim, up = Float(max(-1, min(1, m.rise)))
        let amp: Float = moving ? 0.5 : m.state == .swim ? 0.45 : air ? 0.2 : m.state == .frozen ? 0 : 0.3
        let t = moving ? phase : m.state == .cheer ? clock * 6 : air ? clock * 9 : m.state == .idle ? 1.2 + 0.25 * sin(clock * 1.2) : 0
        for i in 0..<9 { // the tail follows a travelling wave
            let k = Float(9 - i)
            set("s\(i)", z: air ? 0.09 * up : 0, y: amp * cos(t - k * 0.85))
        }
        set("s9", y: moving ? 0.12 * sin(phase) : 0)
        if air { set("root", z: 0.28 * up) }
        if m.state == .wall { set("root", z: 1.05); liftGoal = 0.12 }
        let sway = moving ? 0.08 * sin(phase) : 0.05 * sin(clock * 1.9)
        set("s10", z: moving ? -0.22 : 0.04 * sin(clock * 1.9)); set("s11", z: moving ? -0.1 : 0, x: sway); set("s12", z: moving ? 0.02 : 0, x: sway); set("s13", z: moving ? 0.12 : 0, x: -sway)
        set("head", z: (moving ? 0.16 : 0.03 * sin(clock * 1.9)) - 0.2 * (air ? up : 0))
        if m.state == .cheer { set("s10", z: 0.12 * sin(clock * 9)); set("s12", z: -0.18 * sin(clock * 9)); set("head", z: 0.2 * sin(clock * 9)); liftGoal = 0.05 * abs(sin(clock * 9)) }
        if m.state == .dizzy { set("s11", x: 0.25 * sin(clock * 7)); set("s13", x: 0.25 * cos(clock * 7)) }
        if char.look == .rattle { set("s0", z: 0.5 + 0.12 * sin(clock * 40)) }
    }
}
