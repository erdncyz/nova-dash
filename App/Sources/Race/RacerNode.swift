import Nova3D
import NovaArt
import NovaCore
import SceneKit
import UIKit

/// One racer in the scene: animated 3D animal, name tag, status effects and trails.
@MainActor
final class RacerNode: SCNNode {
    private static let size: Float = 1.32
    private static let rainbow = [0xff5b6e, 0xffb347, 0xffe066, 0x58d68d, 0x4ef0ff, 0x8f7bff]

    private let racer: Racer, lane: Double
    private let turner = SCNNode(), stretcher = SCNNode(), animal: AnimalNode
    private let shadow = SCNNode(geometry: SCNPlane(width: 1.25, height: 0.62))
    private let ice: SCNNode, bubble: SCNNode, aura: SCNNode
    private var tag: SCNNode, shownName: String
    private let trail: SCNParticleSystem, rainbowTrail: SCNParticleSystem?
    private var facing: Float, squash = 0.0, squashV = 0.0
    /// Drawn position in world points.
    private(set) var spot = CGPoint.zero

    init(racer: Racer, char: CharDef, me: Bool, equipped: Set<String>) {
        self.racer = racer; shownName = racer.name
        lane = me ? 0.12 : -0.18 - 0.2 * Double(racer.id % 5)
        animal = AnimalNode(char, low: true)
        facing = racer.dir > 0 ? 0 : .pi
        ice = SCNNode(geometry: SCNBox(width: 1.25, height: 1.45, length: 1.05, chamferRadius: 0.16))
        bubble = SCNNode(geometry: SCNSphere(radius: 1)); aura = SCNNode(geometry: SCNSphere(radius: 1))
        tag = Self.makeTag(racer.name, me)
        trail = Self.trailSystem(mix(char.color, 0x4ef0ff, 0.45), size: 0.5, life: 0.4)
        rainbowTrail = me && equipped.contains("trail") ? Self.trailSystem(0xffffff, size: 0.27, life: 0.6) : nil
        super.init()

        if me { animal.setHelmet(equipped.contains("helmet")) }
        animal.simdScale = .init(repeating: Self.size); animal.lookAt = -0.32
        stretcher.addChildNode(animal); turner.addChildNode(stretcher); addChildNode(turner)

        let sm = SCNMaterial(); sm.lightingModel = .constant; sm.diffuse.contents = UIImage(cgImage: IconArt.soft()); sm.multiply.contents = UIColor.black; sm.writesToDepthBuffer = false; sm.transparency = 0.5
        shadow.geometry!.materials = [sm]; shadow.simdEulerAngles.x = -.pi / 2; shadow.simdPosition.y = 0.05; shadow.castsShadow = false; shadow.renderingOrder = 1
        addChildNode(shadow)

        ice.geometry!.materials = [Self.shell(0x9fe8ff, alpha: 0.4, rim: 1)]; ice.simdPosition.y = 0.72
        bubble.geometry!.materials = [Self.shell(0x6ae8ff, alpha: 0.1, rim: 1.4)]; bubble.simdPosition.y = 0.68
        aura.geometry!.materials = [Self.shell(0xffa030, alpha: 0.12, rim: 1.4)]; aura.simdPosition.y = 0.66; aura.simdScale = .init(1.05, 0.85, 0.85)
        for n in [ice, bubble, aura] { n.castsShadow = false; n.isHidden = true; n.renderingOrder = 12; addChildNode(n) }
        addChildNode(tag)

        if me, equipped.contains("neon") {
            let l = SCNNode(); l.light = SCNLight(); l.light!.type = .omni; l.light!.color = UIColor(hex: 0x4ef0ff); l.light!.intensity = 60; l.light!.attenuationEndDistance = 3.5; l.simdPosition = .init(0, 1.1, 1.6)
            addChildNode(l)
            let g = SCNNode(geometry: SCNPlane(width: 3, height: 3)), m = SCNMaterial(); m.lightingModel = .constant; m.diffuse.contents = UIImage(cgImage: GlowPicture.image(0x4ef0ff)); m.blendMode = .add; m.writesToDepthBuffer = false
            g.geometry!.materials = [m]; g.simdPosition = .init(0, 0.7, -0.7); g.castsShadow = false; g.opacity = 0.85
            g.runAction(.repeatForever(.sequence([.fadeOpacity(to: 0.5, duration: 0.6), .fadeOpacity(to: 0.85, duration: 0.6)])))
            addChildNode(g)
        }
        for t in [trail, rainbowTrail].compactMap({ $0 }) { let n = SCNNode(); n.simdPosition = .init(0, 0.55, -0.15); n.addParticleSystem(t); addChildNode(n) }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// See-through shell that is brighter at its rim.
    static func shell(_ c: Int, alpha: Double, rim: Double) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant; m.diffuse.contents = UIColor(hex: c); m.writesToDepthBuffer = false; m.blendMode = .alpha
        m.shaderModifiers = [.fragment: """
        #pragma arguments
        float base;
        float rim;
        float fade;
        #pragma transparent
        #pragma body
        float3 n = normalize(_surface.normal);
        float f = pow(1.0 - saturate(dot(n, normalize(_surface.view))), 2.2);
        float shine = pow(saturate(dot(n, normalize(float3(-0.45, 0.7, 0.6)))), 26.0);
        float a = saturate(base + f * rim * 0.55 + shine * 0.7) * fade;
        _output.color = float4(mix(_surface.diffuse.rgb, float3(1.0), saturate(f * 0.45 + shine)) * a, a);
        """]
        m.setValue(NSNumber(value: Float(alpha)), forKey: "base"); m.setValue(NSNumber(value: Float(rim)), forKey: "rim"); m.setValue(NSNumber(value: Float(1)), forKey: "fade")
        return m
    }
    private static func trailSystem(_ c: Int, size: Double, life: Double) -> SCNParticleSystem {
        let p = SCNParticleSystem()
        p.birthRate = 0; p.particleLifeSpan = life; p.particleSize = size; p.particleVelocity = 0.3; p.particleVelocityVariation = 0.3; p.spreadingAngle = 180
        p.emitterShape = SCNBox(width: 0.1, height: 0.5, length: 0.2, chamferRadius: 0); p.birthLocation = .volume
        p.particleImage = UIImage(cgImage: IconArt.soft()); p.particleColor = UIColor(hex: c).withAlphaComponent(0.8); p.blendMode = .additive; p.isLightingEnabled = false
        let s = CAKeyframeAnimation(); s.values = [size, 0.02]; s.duration = 1
        let o = CAKeyframeAnimation(); o.values = [0.8, 0]; o.duration = 1
        p.propertyControllers = [.size: SCNParticlePropertyController(animation: s), .opacity: SCNParticlePropertyController(animation: o)]
        return p
    }
    private static func makeTag(_ name: String, _ me: Bool) -> SCNNode {
        let n = NameTag.node(me ? "\(name) ▼" : name, height: me ? 0.42 : 0.31, color: me ? 0x4ef0ff : 0xffffff)
        n.opacity = me ? 1 : 0.9; n.simdPosition = .init(0, me ? 1.95 : 1.8, 0.2)
        return n
    }

    func stretch(_ v: Double) { squashV = v }
    func blinkIn() { runAction(.sequence([.repeat(.sequence([.fadeOpacity(to: 0.25, duration: 0.09), .fadeOpacity(to: 1, duration: 0.09)]), count: 4), .fadeOpacity(to: 1, duration: 0)])) }

    func update(x: Double, y: Double, dt: Double, time t: Double) {
        let r = racer
        spot = CGPoint(x: x, y: y)
        simdPosition = scenePos(x, y, lane)
        if r.name != shownName { shownName = r.name; tag.removeFromParentNode(); tag = Self.makeTag(r.name, false); addChildNode(tag) } // a bot took over
        if isHidden != (r.dead > 0) { isHidden = r.dead > 0 }
        let speed = abs(r.vx), frozen = r.freeze > 0

        var m = Motion(.idle)
        if frozen { m.state = .frozen }
        else if r.stun > 0 { m.state = .dizzy }
        else if r.grounded { if speed > 20 { m = Motion(.run, speed: speed / Phys.runSpeed) } else if r.finished { m.state = .cheer } }
        else if r.onWall { m.state = .wall }
        else { m = Motion(r.inWater ? .swim : .air, rise: -r.vy / 620) }
        if !frozen || dt == 0 { animal.update(m, dt: dt) }

        // turn through the side that faces the camera
        let goal: Float = r.dir > 0 ? 0 : -.pi
        if facing > 0 { facing = -facing }
        facing += (goal - facing) * Float(1 - exp(-dt * 16))
        // always a little towards the viewer
        let side = cos(facing), show: Float = m.state == .cheer ? 0.9 : m.state == .wall ? 0.15 : 0.4
        turner.simdEulerAngles.y = facing - side * show
        animal.lookAt = -side * 0.0 - 0.3

        squashV += (-squash * 520 - squashV * 26) * dt
        squash += squashV * dt
        let s = Float(max(-0.35, min(0.35, squash)))
        stretcher.simdScale = .init(1 - s * 0.6, 1 + s, 1 - s * 0.6)

        shadow.isHidden = !r.grounded
        ice.isHidden = !frozen
        bubble.isHidden = r.shield <= 0
        if r.shield > 0 { bubble.opacity = !r.remote && r.shield < 1.5 ? (sin(t * 20) > 0 ? 1 : 0.3) : 1; bubble.simdScale = .init(repeating: 1.08 + 0.04 * Float(sin(t * 5))) }
        aura.isHidden = r.comet <= 0
        if r.isPlayer { tag.simdPosition.y = 1.95 + 0.06 * Float(sin(t * 4)) }

        let alive = r.dead <= 0
        trail.birthRate = alive && (r.comet > 0 || r.boost > 0 || r.gliding || r.isDashing) ? (r.comet > 0 ? 120 : 55) : 0
        if let rb = rainbowTrail {
            rb.birthRate = alive && speed > 40 ? 70 : 0
            rb.particleColor = UIColor(hex: Self.rainbow[Int(t * 20) % Self.rainbow.count])
        }
    }
}

/// Text on a small plane that always faces the camera.
@MainActor
enum NameTag {
    static func node(_ s: String, height: Double, color: Int) -> SCNNode {
        let size = 44.0, base = UIFont.systemFont(ofSize: size, weight: .black)
        let font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        let text = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: UIColor(hex: color)])
        let edge = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: UIColor(hex: 0x14102e), .strokeColor: UIColor(hex: 0x14102e), .strokeWidth: -22])
        let box = text.size(), full = CGSize(width: ceil(box.width) + 24, height: ceil(box.height) + 16)
        let f = UIGraphicsImageRendererFormat(); f.scale = 2
        let img = UIGraphicsImageRenderer(size: full, format: f).image { _ in edge.draw(at: CGPoint(x: 12, y: 9)); text.draw(at: CGPoint(x: 12, y: 8)) }
        let m = SCNMaterial(); m.lightingModel = .constant; m.diffuse.contents = img; m.diffuse.mipFilter = .linear; m.blendMode = .alpha; m.writesToDepthBuffer = false; m.readsFromDepthBuffer = false
        let p = SCNPlane(width: height * full.width / full.height * 1.35, height: height * 1.35); p.materials = [m]
        let n = SCNNode(geometry: p); n.castsShadow = false; n.renderingOrder = 50
        return n
    }
}
