import CoreGraphics
import Foundation
import NovaCore
import SceneKit
import simd

/// World points (y down) to scene units (y up).
public func scenePos(_ x: Double, _ y: Double, _ z: Double = 0) -> V3 { V3(Float(x / TILE), Float(-y / TILE), Float(z)) }

/// The whole course as 3D objects.
public final class CourseNode: SCNNode {
    private let def: LevelDef
    private var L: Level { def.level }
    private var th: Theme { def.theme }
    private var movers: [SCNNode] = [], boxes: [SCNNode] = [], shown: [Bool] = []
    private var ambient: [(node: SCNNode, x0: Float, x1: Float, y0: Float, y1: Float)] = []

    public init(_ d: LevelDef, items: [(x: Double, y: Double)]) {
        def = d
        super.init()
        ground(); hazards(); springs(); zones(); water(); winds(); signs(); flags()
        for m in L.movers { let n = CourseProps.mover(m, d); addChildNode(n); movers.append(n) }
        for (i, b) in items.enumerated() {
            let n = SCNNode(); n.simdPosition = scenePos(b.x, b.y)
            let c = CourseProps.itemBox(); n.addChildNode(c)
            c.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 4.2 + Double(i % 3) * 0.4)))
            let up = SCNAction.moveBy(x: 0, y: 0.16, z: 0, duration: 0.9 + Double(i % 4) * 0.09); up.timingMode = .easeInEaseOut
            n.runAction(.repeatForever(.sequence([up, up.reversed()])))
            addChildNode(n); boxes.append(c); shown.append(true)
        }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    // MARK: Per frame

    public func update(time: Double, open: (Int) -> Bool) {
        for (m, n) in zip(L.movers, movers) {
            let q = m.frame(at: time)
            n.simdPosition = scenePos(q.x + q.w / 2, q.y + q.h / 2)
            if m.kind == .ball {
                if def.world == .station { n.simdEulerAngles.z = Float(-q.dir * 0.18) } else { n.childNodes[0].simdEulerAngles.z = Float(-q.x / (q.w / 2)) }
            } else { n.simdEulerAngles.y = q.dir < 0 ? .pi : 0 }
        }
        for i in boxes.indices where open(i) != shown[i] {
            shown[i].toggle()
            let b = boxes[i]
            b.removeAction(forKey: "show")
            b.runAction(shown[i] ? .sequence([.unhide(), .scale(to: 1.25, duration: 0.16), .scale(to: 1, duration: 0.12)]) : .sequence([.scale(to: 0.01, duration: 0.1), .hide()]), forKey: "show")
        }
    }
    /// Particle fields far from the camera rest.
    public func cull(x: Float, y: Float) {
        for a in ambient { let on = x > a.x0 - 22 && x < a.x1 + 22 && y > a.y0 - 14 && y < a.y1 + 14; if a.node.isHidden == on { a.node.isHidden = !on } }
    }

    // MARK: Ground

    private func ground() {
        let g = Ground(def: def), cw = 14, ch = 10
        let body = SurfaceArt.material(def.world, cap: false, glow: th.hazardTop), cap = SurfaceArt.material(def.world, cap: true, glow: th.edge)
        let slow = SurfaceArt.material(def.world == .candy ? .candy : .pyramid, cap: true, glow: th.edge), wet = Ground.liquidMaterial(def)
        let neon = Materials.pbr(PColor(rgb: th.edge), rough: 0.4); neon.emission.contents = PColor(rgb: th.edge); neon.emission.intensity = 1.5
        let spots = stride(from: 0, to: L.w, by: cw).flatMap { x in stride(from: 0, to: L.h, by: ch).map { (x, $0) } }
        let built = [[SCNNode]](unsafeUninitializedCapacity: spots.count) { b, n in
            nonisolated(unsafe) let p = b.baseAddress!
            DispatchQueue.concurrentPerform(iterations: spots.count) { i in
                let xs = spots[i].0..<min(L.w, spots[i].0 + cw), ys = spots[i].1..<min(L.h, spots[i].1 + ch)
                var out: [SCNNode] = []
                func put(_ s: Slab, _ m: SCNMaterial, shadow: Bool = false) { if !s.isEmpty { let n = SCNNode(geometry: s.geometry(m)); n.castsShadow = shadow; out.append(n) } }
                put(g.body(xs, rows: ys), body, shadow: true)
                put(g.caps(xs, rows: ys, slow: false), cap); put(g.caps(xs, rows: ys, slow: true), slow)
                if [.station, .metro].contains(def.world) { put(g.neon(xs, rows: ys), neon) }
                if ![.pyramid, .sea, .metro].contains(def.world) { put(g.liquid(xs, rows: ys), wet) }
                (p + i).initialize(to: out)
            }
            n = spots.count
        }
        for n in built.joined() { addChildNode(n) }
    }

    // MARK: Hazards

    private func hazards() {
        for y in 0..<L.h { var x = 0
            while x < L.w {
                guard L.tile(x, y) == .lava, L.tile(x, y - 1) != .lava else { x += 1; continue }
                let x0 = x
                while x < L.w, L.tile(x, y) == .lava { x += 1 }
                if let p = CourseProps.hazard(def) {
                    for t in x0..<x { for (k, z) in [Float(0.15), -0.9].enumerated() {
                        let n = SCNNode(geometry: p); n.simdPosition = V3(Float(t) + 0.5, -Float(y) - 1, z); n.simdScale = V3(repeating: 1 - 0.08 * Float(k)); n.simdEulerAngles.y = def.world == .metro ? 0 : Nova3D.hash(SIMD3(t, y, k)) * 6; n.castsShadow = false
                        addChildNode(n)
                    } }
                }
                // glowing haze and sparks
                let w = Float(x - x0), glow = SCNNode(geometry: SCNPlane(width: CGFloat(w), height: 1.1)), calm = [.golf, .ice, .pyramid].contains(def.world)
                glow.geometry!.materials = [CourseProps.haze(th.hazardTop)]
                glow.simdPosition = V3(Float(x0) + w / 2, -Float(y) + 0.42, 0.45); glow.opacity = calm ? 0.25 : 0.6; glow.castsShadow = false; glow.renderingOrder = 4
                addChildNode(glow)
                if def.world != .pyramid {
                    emit(CourseProps.rising(th.hazardTop, rate: Double(w) * 1.6, size: 0.07, speed: 1.6, life: 0.9, add: !calm), box: V3(w, 0.05, 1.2), at: V3(Float(x0) + w / 2, -Float(y) - 0.05, 0))
                }
            } }
    }

    private func springs() {
        for y in 0..<L.h { for x in 0..<L.w where L.tile(x, y) == .bounce {
            let n = SCNNode(geometry: CourseProps.spring(def)); n.simdPosition = V3(Float(x) + 0.5, -Float(y), 0); n.castsShadow = true
            addChildNode(n)
            let a = SCNNode(geometry: CourseProps.chevron(th.bounce, power: 1.5, speed: 6)); a.simdPosition = V3(Float(x) + 0.5, -Float(y) + 0.55, 0.1); a.simdEulerAngles.z = .pi / 2; a.simdScale = V3(repeating: 0.55); a.castsShadow = false
            let up = SCNAction.moveBy(x: 0, y: 0.3, z: 0, duration: 0.5); up.timingMode = .easeInEaseOut
            a.runAction(.repeatForever(.sequence([up, up.reversed()])))
            addChildNode(a)
        } }
    }

    // MARK: Zones

    private func emit(_ p: SCNParticleSystem, box: V3, at: V3) {
        let n = SCNNode(); n.simdPosition = at
        p.emitterShape = SCNBox(width: CGFloat(box.x), height: CGFloat(box.y), length: CGFloat(box.z), chamferRadius: 0)
        n.addParticleSystem(p)
        addChildNode(n)
        ambient.append((n, at.x - box.x / 2, at.x + box.x / 2, at.y - box.y / 2, at.y + box.y / 2))
    }
    private func panel(_ r: TRect, z: Float, _ m: SCNMaterial, order: Int = 1) -> SCNNode {
        let n = SCNNode(geometry: SCNPlane(width: r.w, height: r.h)); n.geometry!.materials = [m]
        n.simdPosition = V3(Float(r.x + r.w / 2), -Float(r.y + r.h / 2), z); n.castsShadow = false; n.renderingOrder = order
        addChildNode(n)
        return n
    }
    private func label(_ s: String, _ x: Double, _ y: Double, size: Double, color: Int, z: Float = -1.6) {
        let n = CourseProps.text(s, size: size, color: color); n.simdPosition += V3(Float(x), -Float(y), z); addChildNode(n)
    }

    private func zones() {
        for z in L.lowG {
            _ = panel(z, z: -2.0, Materials.flat(th.zone, 0.07, add: true))
            for x in [z.x, z.x + z.w] { let n = panel(TRect(x - 0.03, z.y, 0.06, z.h), z: 0, Materials.flat(th.zone, 0.8, add: true)); n.simdPosition.z = -0.6 }
            label(NovaCore.L("DÜŞÜK YERÇEKİMİ", "LOW GRAVITY"), z.x + z.w / 2, z.y + 1, size: 0.42, color: mix3(th.zone, 0xffffff, 0.55))
            let p = CourseProps.rising(th.zone, rate: min(26, z.w * 1.1), size: 0.09, speed: 0.7, life: 4, add: true)
            emit(p, box: V3(Float(z.w), Float(z.h), 2), at: V3(Float(z.x + z.w / 2), -Float(z.y + z.h / 2), -0.6))
        }
    }

    private func water() {
        for var r in L.water {
            r.h = min(r.h, Double(L.h) - r.y)
            let open = r.y > 1, m = CourseProps.waterMaterial(th.water, size: SIMD2(Float(r.w), Float(r.h)), open: open)
            _ = panel(r, z: Ground.front - 0.12, m, order: 20)
            if open {
                let top = SCNNode(geometry: SCNPlane(width: r.w, height: 2.8)); let t = Materials.pbr(PColor(rgb: mix3(th.water, 0xffffff, 0.35)), rough: 0.08)
                t.transparency = 0.55; t.isDoubleSided = true; t.writesToDepthBuffer = false; t.emission.contents = PColor(rgb: th.water); t.emission.intensity = 0.25
                top.geometry!.materials = [t]; top.simdPosition = V3(Float(r.x + r.w / 2), -Float(r.y) - 0.14, Ground.front - 0.12 - 1.4); top.simdEulerAngles.x = -.pi / 2; top.castsShadow = false; top.renderingOrder = 19
                addChildNode(top)
            }
            emit(CourseProps.rising(0xdffcff, rate: min(20, r.w * 0.5), size: 0.12, speed: 0.9, life: 3, add: false, bubble: true), box: V3(Float(r.w), Float(max(0.5, r.h - 3)), 1.6), at: V3(Float(r.x + r.w / 2), -Float(r.y + r.h / 2 + 1), -0.6))
        }
    }

    private func winds() {
        for w in L.winds {
            let r = w.r, mid = V3(Float(r.x + r.w / 2), -Float(r.y + r.h / 2), -0.3)
            if w.fy < 0 {
                let lift = r.h > 15, c = lift ? th.edge : 0xffffff
                _ = panel(r, z: -1.8, CourseProps.beam(c, power: lift ? 0.45 : 0.16))
                let life = lift ? 2.0 : 1.1, p = CourseProps.rising(c, rate: lift ? 26 : 16, size: lift ? 0.13 : 0.5, speed: r.h / life, life: life, add: true)
                if !lift { p.particleImage = CourseProps.soft; p.particleColor = PColor(rgb: c, 0.28) }
                p.spreadingAngle = 0
                emit(p, box: V3(Float(r.w) - 0.3, 0.1, 1), at: V3(mid.x, -Float(r.y + r.h), -0.4))
                let n = max(2, Int(r.h / 4))
                for i in 0..<n { let a = SCNNode(geometry: CourseProps.chevron(c, power: 1.4, speed: 7, delay: Double(i) * 0.9)); a.simdPosition = V3(mid.x, -Float(r.y + r.h) + 1.7 + Float(i) * Float(r.h) / Float(n), -1.4); a.simdEulerAngles.z = .pi / 2; a.castsShadow = false; addChildNode(a) }
            } else {
                let right = w.fx > 0, speed = abs(w.fx) * 3 / TILE, c = def.world == .forest ? 0xc8f59a : def.world == .sea ? 0xcffcff : 0xffffff
                let p = CourseProps.rising(c, rate: 22, size: 0.05, speed: speed, life: r.w / speed, add: true)
                p.spreadingAngle = 0; p.emittingDirection = SCNVector3(right ? 1 : -1, 0, 0); p.stretchFactor = 0.07; p.particleColor = PColor(rgb: c, 0.55); p.isLightingEnabled = false
                emit(p, box: V3(0.1, Float(r.h) - 0.4, 2.2), at: V3(Float(right ? r.x : r.x + r.w), mid.y, -0.5))
                ambient[ambient.count - 1].x0 = Float(r.x); ambient[ambient.count - 1].x1 = Float(r.x + r.w)
                let t = def.world == .sea ? NovaCore.L("AKINTI", "CURRENT") : NovaCore.L("RÜZGÂR", "WIND")
                label(right ? "\(t)  ▶" : "◀  \(t)", r.x + r.w / 2, r.y + 0.8, size: 0.42, color: c)
            }
        }
    }

    // MARK: Signs

    private func direction(_ tx: Double, _ ty: Double) -> Double {
        var best = Double.infinity, dir = 1.0
        for (i, a) in L.path.enumerated() {
            let b = L.path[(i + 1) % L.path.count]
            guard abs(a.y - b.y) <= 0.5 else { continue }
            let lo = min(a.x, b.x), hi = max(a.x, b.x), dx = tx < lo ? lo - tx : tx > hi ? tx - hi : 0
            if dx + abs(ty - a.y) < best { best = dx + abs(ty - a.y); dir = b.x >= a.x ? 1 : -1 }
        }
        return dir
    }
    private func arrow(_ p: V3, _ c: Int, angle: Float, scale: Float, power: Double, speed: Double, delay: Double, flat: Bool = false) {
        let n = SCNNode(geometry: CourseProps.chevron(c, power: power, speed: speed, delay: delay))
        n.simdPosition = p; n.simdScale = V3(repeating: scale); n.castsShadow = false
        n.simdOrientation = flat ? simd_quatf(angle: -.pi / 2, axis: V3(1, 0, 0)) * simd_quatf(angle: angle, axis: V3(0, 0, 1)) : simd_quatf(angle: angle, axis: V3(0, 0, 1))
        addChildNode(n)
    }

    private func signs() {
        for b in L.boosts {
            // a glowing strip with running chevrons
            let left = direction(b.x, b.y) < 0, y = -Float(b.y + 1), n = SCNNode(geometry: SCNBox(width: b.w - 0.1, height: 0.08, length: 1.5, chamferRadius: 0.04))
            n.geometry!.materials = [Materials.plain(0x3a2c10, rough: 0.35, metal: 0.6)]; n.simdPosition = V3(Float(b.x + b.w / 2), y + 0.03, -0.15)
            addChildNode(n)
            for i in 0..<Int(b.w * 1.5) {
                let x = Float(b.x) + (Float(i) + 0.5) / 1.5, k = Double(left ? Int(b.w * 1.5) - i : i)
                arrow(V3(x, y + 0.09, -0.1), 0xffd23a, angle: left ? .pi : 0, scale: 1.1, power: 2.2, speed: 10, delay: k * 0.9, flat: true)
                arrow(V3(x, y - 0.1, Ground.front + 0.12), 0xffd23a, angle: left ? .pi : 0, scale: 0.42, power: 2.2, speed: 10, delay: k * 0.9)
            }
        }
        for z in L.turns where !z.air && z.dir != 0 { for i in 0..<3 {
            let d = Double(z.dir)
            arrow(V3(Float(z.r.x + z.r.w / 2 + Double(i - 1) * 0.62 * d), -Float(z.r.y + z.r.h - 1.6), -1.5), 0xffffff, angle: d < 0 ? .pi : 0, scale: 0.9, power: 1.1, speed: 6, delay: Double(i) * 1.1)
        } }
        for (i, s) in L.shafts.enumerated() { arrow(V3(Float(s.x), -Float(s.y), -1.5), 0xffffff, angle: -.pi / 2, scale: 1, power: 1.1, speed: 6, delay: Double(i) * 1.1) }
    }

    private func flags() {
        var seen = Set<Double>()
        for (i, cp) in L.checkpoints.enumerated() {
            let x = Float(cp.r.x + 0.5), bottom = -Float(cp.r.y + cp.r.h), h = Float(cp.r.h)
            if i == 0 {
                let g = CourseProps.startGate(min(h - 0.4, 4.4)); g.simdPosition = V3(x, bottom, 0); addChildNode(g)
            } else if cp.turn {
                guard seen.insert(cp.r.x).inserted else { continue }
                let f = CourseProps.flag(); f.simdPosition = V3(x, bottom, -0.9); addChildNode(f)
                label(NovaCore.L("◀  DÖNÜŞ", "◀  TURN"), Double(x) - 1.6, Double(-bottom) - 1.1, size: 0.42, color: 0xffe066, z: -1.0)
            } else if seen.insert(cp.r.x).inserted {
                let p = panel(TRect(cp.r.x + 0.4, cp.r.y, 0.2, cp.r.h), z: -1.2, CourseProps.beam(th.edge, power: 0.35)); p.renderingOrder = 2
            }
        }
    }
}
func mix3(_ a: Int, _ b: Int, _ t: Float) -> Int { let v = blend(rgb(a), rgb(b), t) * 255; return Int(v.x) << 16 | Int(v.y) << 8 | Int(v.z) }
