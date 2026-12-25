import CoreGraphics
import Foundation
import NovaArt
import NovaCore
import SceneKit
import simd

/// Obstacles, pick-ups and signs.
public enum CourseProps {
    static let dot = GlowPicture.dot(), soft = GlowPicture.soft(), spark = GlowPicture.spark()

    // MARK: Hazards

    /// Pointy things for worlds whose hazard is not a liquid. Stands on y = 0, one tile wide.
    static func hazard(_ d: LevelDef) -> SCNGeometry? {
        switch d.world {
        case .pyramid:
            return Props.cached("spikes") {
                let base = Clay.one { $0.box(V3(0, 0.06, 0), V3(0.5, 0.07, 0.5), round: 0.03) }
                let steel = Clay.one { c in for i in 0..<4 { for j in 0..<2 { let x = -0.36 + Float(i) * 0.24, z = -0.2 + Float(j) * 0.4; c.rod(V3(x, 0.1, z), V3(x, 0.86, z), 0.085, 0.004, blend: 0) } } }
                return Props.build(cell: 0.026, [(base, Materials.painted(rough: 0.7), { _, _, _ in rgb(0x4a3018) }), (steel, Materials.painted(rough: 0.25, metal: 0.85), { p, _, _ in blend(rgb(0x9a8a78), rgb(0xffffff), step(0.2, 0.8, p.y)) })])
            }
        case .sea:
            return Props.cached("urchin") {
                let s = Clay.one { c in
                    c.ball(V3(0, 0.36, 0), V3(0.24, 0.22, 0.24))
                    for i in 0..<34 { let y = 1 - (Float(i) + 0.5) / 34 * 1.55, r = sqrt(max(0, 1 - y * y)), a = Float(i) * 2.4; let d = V3(cos(a) * r, y, sin(a) * r); c.rod(V3(0, 0.36, 0) + d * 0.2, V3(0, 0.36, 0) + d * 0.5, 0.032, 0.003, blend: 0.02) }
                }
                return Props.build(cell: 0.021, [(s, Materials.painted(rough: 0.3, rim: 0.8), { p, _, _ in blend(rgb(0x4a1468), rgb(0xff5fe0), step(0.24, 0.46, length(p - V3(0, 0.36, 0)))) })])
            }
        case .metro:
            return Props.cached("rail") {
                let bed = Clay.one { c in for x in [-0.25, 0.25] as [Float] { c.box(V3(x, 0.08, 0), V3(0.09, 0.08, 0.5), round: 0.02) } }
                let rail = Clay.one { c in for z in [-0.25, 0.25] as [Float] { c.box(V3(0, 0.26, z), V3(0.5, 0.045, 0.05), round: 0.015); c.box(V3(0, 0.36, z), V3(0.5, 0.03, 0.085), round: 0.015, blend: 0.01) } }
                let bolt = Clay.one { c in for z in [-0.25, 0.25] as [Float] { var p = V3(-0.42, 0.52, z); for i in 1...6 { let q = V3(-0.42 + Float(i) * 0.14, 0.52 + (i % 2 == 0 ? 0.0 : 0.17), z + (i % 3 == 0 ? 0.05 : -0.03)); c.rod(p, q, 0.016, 0.016, blend: 0); p = q } } }
                let m = Materials.pbr(PColor(rgb: 0xe0a8ff), rough: 0.4)
                m.shaderModifiers = [.geometry: "float j = floor(scn_frame.time * 18.0); _geometry.position.y += 0.07 * sin(_geometry.position.x * 23.0 + j * 2.7); _geometry.position.z += 0.05 * sin(_geometry.position.x * 17.0 + j * 4.1);",
                                     .surface: "_surface.emission.rgb = float3(0.75, 0.4, 1.0) * (1.4 + 1.2 * sin(floor(scn_frame.time * 18.0) * 3.3));"]
                return Props.build(cell: 0.022, [(bed, Materials.painted(), { _, _, _ in rgb(0x5a4634) }), (rail, Materials.painted(rough: 0.25, metal: 0.9), { _, _, _ in rgb(0xb8c0d4) }), (bolt, m, { _, _, _ in rgb(0xffffff) })])
            }
        case .forest: // thorns above the swamp
            return Props.cached("thorns") {
                let s = Clay.one { c in
                    for i in 0..<3 { let a = Float(i) * 2.1, o = V3(cos(a) * 0.25, 0.45, sin(a) * 0.22); var p = o
                        for k in 1...5 { let t = Float(k) / 5, q = o + V3(0.32 * sin(t * 3 + a), 0.62 * sin(t * .pi * 0.8), 0.15 * cos(t * 4 + a)); c.rod(p, q, 0.045 * (1.15 - t * 0.6), 0.04 * (1.1 - t * 0.65), blend: 0.015); let d = normalize(V3(cos(Float(k) * 2.2), 0.6, sin(Float(k) * 2.2))); c.rod(q, q + d * 0.13, 0.03, 0.003, blend: 0.012, tag: 1); p = q } }
                }
                return Props.build(cell: 0.02, [(s, Materials.painted(rough: 0.55), { p, _, t in t == 1 ? rgb(0xf4e8b0) : blend(rgb(0x3a5a1c), rgb(0x7ab82e), step(0.4, 1.1, p.y)) })])
            }
        default: return nil
        }
    }
    static func haze(_ c: Int) -> SCNMaterial {
        let m = Materials.flat(c, 1, add: true)
        m.shaderModifiers = [.surface: "_surface.diffuse.rgb *= pow(_surface.diffuseTexcoord.y, 2.2) * (0.75 + 0.25 * sin(scn_frame.time * 2.2)) * 0.8;"]
        return m
    }
    /// Column of light, brighter at the bottom, with bands moving up.
    static func beam(_ c: Int, power: Double) -> SCNMaterial {
        let m = Materials.flat(c, 1, add: true)
        m.shaderModifiers = [.surface: "#pragma arguments\nfloat power;\n#pragma body\nfloat2 t = _surface.diffuseTexcoord; float edge = pow(abs(t.x * 2.0 - 1.0), 3.0); _surface.diffuse.rgb *= power * (0.3 + 0.5 * edge + 0.25 * pow(0.5 + 0.5 * sin(t.y * 40.0 + scn_frame.time * 5.0), 4.0));"]
        m.setValue(NSNumber(value: Float(power)), forKey: "power")
        return m
    }
    static func waterMaterial(_ c: Int, size: SIMD2<Float>, open: Bool) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant; m.diffuse.contents = PColor(rgb: c); m.writesToDepthBuffer = false; m.isDoubleSided = true; m.blendMode = .alpha
        m.shaderModifiers = [.fragment: """
        #pragma arguments
        float dimX;
        float dimY;
        float open;
        #pragma transparent
        #pragma body
        float2 p = _surface.diffuseTexcoord * float2(dimX, dimY);
        float t = scn_frame.time;
        float wave = open * (0.13 + 0.05 * sin(p.x * 1.5 + t * 1.9) + 0.035 * sin(p.x * 3.2 - t * 1.3));
        float d = p.y - wave;
        float foam = open * (1.0 - smoothstep(0.03, 0.12, d));
        float shine = open * (1.0 - smoothstep(0.0, 1.5, d)) * 0.2;
        float2 q = p * 1.1;
        for (int i = 0; i < 3; i++) { q += float2(sin(q.y * 1.4 + t * 0.7), cos(q.x * 1.3 - t * 0.6)) * 0.4; }
        float caustic = pow(1.0 - abs(sin(q.x + q.y)), 5.0) * 0.22 * (1.0 - smoothstep(0.0, 9.0, d));
        float rays = pow(max(0.0, sin(p.x * 0.9 + p.y * 0.55 + sin(t * 0.4) * 1.5)), 6.0) * 0.09;
        float a = clamp(0.26 + 0.14 * min(1.0, p.y / 10.0) + shine + rays + caustic * 0.6 + foam * 0.55, 0.0, 0.92) * smoothstep(-0.02, 0.02, d);
        float3 c = mix(_surface.diffuse.rgb, float3(0.85, 0.99, 1.0), clamp(foam * 0.9 + shine + rays * 2.0 + caustic * 1.6, 0.0, 1.0));
        _output.color = float4(c * a, a);
        """]
        m.setValue(NSNumber(value: size.x), forKey: "dimX"); m.setValue(NSNumber(value: size.y), forKey: "dimY")
        m.setValue(NSNumber(value: Float(open ? 1 : 0)), forKey: "open")
        return m
    }

    // MARK: Springs

    static func spring(_ d: LevelDef) -> SCNGeometry {
        let c = d.theme.bounce
        return Props.cached("spring\(d.world.rawValue)") {
            switch d.world {
            case .forest:
                let cap = Clay.one { $0.ball(V3(0, -0.18, 0), V3(0.62, 0.24, 0.72)) }
                return Props.build(cell: 0.028, [(cap, Materials.painted(rough: 0.25), { p, _, _ in spots(p * 4.2, 6).d < 0.25 ? rgb(0xfff8ee) : rgb(0xf0384a) })])
            default:
                let jelly = Clay.one { q in q.box(V3(0, -0.12, 0), V3(0.5, 0.16, 0.66), round: 0.13); for x in [-0.25, 0.25] as [Float] { q.ball(V3(x, 0.02, 0.1), V3(0.2, 0.06, 0.3), blend: 0.05) } }
                let m = Materials.painted(rough: 0.1, rim: 0.8); m.emission.contents = PColor(rgb: c); m.emission.intensity = 0.35
                m.shaderModifiers?[.geometry] = "_geometry.position.y += 0.03 * sin(scn_frame.time * 5.0 + _geometry.position.x * 6.0) * step(-0.05, _geometry.position.y);"
                return Props.build(cell: 0.03, [(jelly, m, { p, _, _ in blend(rgb(c) * 0.75, blend(rgb(c), rgb(0xffffff), 0.3), step(-0.25, 0.08, p.y)) })])
            }
        }
    }

    // MARK: Signs

    static func chevron(_ c: Int, power: Double, speed: Double, delay: Double = 0) -> SCNGeometry {
        let shape = Props.cached("chevron") {
            Props.build(cell: 0.022, [(Clay.one { q in for s in [-1, 1] as [Float] { q.rod(V3(-0.15, 0.24 * s, 0), V3(0.13, 0, 0), 0.075, 0.075, blend: 0.01) } }, Materials.plain(0xffffff), { _, _, _ in V3(1, 1, 1) })])
        }
        let key = String(format: "%.1f", delay.truncatingRemainder(dividingBy: 2 * .pi))
        return Props.cached("chevron\(c)\(power)\(speed)\(key)") { let g = shape.copy() as! SCNGeometry; g.materials = [Materials.pulsing(c, power: power, speed: speed, delay: delay)]; return g }
    }
    public static func text(_ s: String, size: Double, color: Int) -> SCNNode {
        let t = SCNText(string: s, extrusionDepth: 1.6)
        #if os(macOS)
        let base = NSFont.systemFont(ofSize: 10, weight: .black)
        t.font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 10) } ?? base
        #else
        let base = UIFont.systemFont(ofSize: 10, weight: .black)
        t.font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 10) } ?? base
        #endif
        t.flatness = 0.25; t.chamferRadius = 0.25
        t.materials = [{ let m = Materials.flat(color); m.writesToDepthBuffer = true; return m }()]
        let n = SCNNode(geometry: t), b = t.boundingBox, k = Float(size) / 10
        n.simdScale = V3(repeating: k); n.castsShadow = false
        n.simdPosition = V3(-Float(b.max.x + b.min.x) / 2 * k, -Float(b.max.y + b.min.y) / 2 * k, 0)
        return n
    }

    static func startGate(_ h: Float) -> SCNNode {
        let root = SCNNode()
        let posts = Clay.one { c in for z in [-1.25, 0.3] as [Float] { c.rod(V3(0, 0, z), V3(0, h, z), 0.085, 0.085, blend: 0); c.ball(V3(0, 0.08, z), V3(0.2, 0.12, 0.2), blend: 0.03); c.ball(V3(0, h + 0.06, z), V3(repeating: 0.14), blend: 0.01, tag: 1) } }
        let p = SCNNode(geometry: Props.build(cell: 0.035, [(posts, Materials.painted(rough: 0.3), { p, _, t in t == 1 ? rgb(0xffd23a) : sin(p.y * 9) > 0 ? rgb(0xf4f6ff) : rgb(0xff3d68) })]))
        root.addChildNode(p)
        let banner = SCNNode(geometry: SCNBox(width: 0.1, height: 0.62, length: 1.55, chamferRadius: 0.03))
        banner.geometry!.materials = [check(6, 3)]; banner.simdPosition = V3(0, h - 0.34, -0.47)
        root.addChildNode(banner)
        let floor = SCNNode(geometry: SCNBox(width: 0.8, height: 0.03, length: 2.1, chamferRadius: 0)); floor.geometry!.materials = [check(3, 8)]; floor.simdPosition = V3(0, 0.01, -0.45)
        root.addChildNode(floor)
        let front = SCNNode(geometry: SCNPlane(width: 1.5, height: 0.5)); front.geometry!.materials = [check(6, 2)]; front.simdPosition = V3(0, h - 0.34, 0.36); front.simdEulerAngles.y = 0
        root.addChildNode(front)
        return root
    }
    private static func check(_ a: Int, _ b: Int) -> SCNMaterial {
        let m = Materials.pbr(EyePicture.checker(a, b), rough: 0.45); m.diffuse.magnificationFilter = .nearest; m.isDoubleSided = true
        return m
    }
    static func flag() -> SCNNode {
        let root = SCNNode()
        let pole = Clay.one { $0.rod(V3(0, 0, 0), V3(0, 3.6, 0), 0.06, 0.05, blend: 0); $0.ball(V3(0, 3.68, 0), V3(repeating: 0.13), blend: 0, tag: 1); $0.ball(V3(0, 0.06, 0), V3(0.3, 0.12, 0.3), blend: 0.03, tag: 1) }
        root.addChildNode(SCNNode(geometry: Props.build(cell: 0.03, [(pole, Materials.painted(rough: 0.25, metal: 0.6), { _, _, t in rgb(t == 1 ? 0xffd23a : 0xe8ecf8) })])))
        let cloth = SCNPlane(width: 1.9, height: 1.15); cloth.widthSegmentCount = 24; cloth.heightSegmentCount = 6
        let m = check(8, 5)
        m.shaderModifiers = [.geometry: "float k = (0.95 - _geometry.position.x) / 1.9; _geometry.position.z += k * 0.24 * sin(_geometry.position.x * 4.5 + scn_frame.time * 5.0); _geometry.position.y += k * 0.07 * sin(_geometry.position.x * 3.0 + scn_frame.time * 4.0); _geometry.normal = normalize(float3(-k * 0.9 * cos(_geometry.position.x * 4.5 + scn_frame.time * 5.0), 0.0, 1.0));"]
        cloth.materials = [m]
        let c = SCNNode(geometry: cloth); c.simdPosition = V3(-0.99, 2.95, 0)
        root.addChildNode(c)
        return root
    }

    // MARK: Item box

    static func itemBox() -> SCNNode {
        let g = Props.cached("itembox") {
            let glass = Clay.one { $0.box(V3(0, 0, 0), V3(0.36, 0.36, 0.36), round: 0.1) }
            let frame = Clay.one { c in
                let k: Float = 0.33
                for a in [-k, k] { for b in [-k, k] { c.rod(V3(a, b, -k), V3(a, b, k), 0.055, 0.055, blend: 0); c.rod(V3(a, -k, b), V3(a, k, b), 0.055, 0.055, blend: 0); c.rod(V3(-k, a, b), V3(k, a, b), 0.055, 0.055, blend: 0) } }
            }
            var mark = Clay()
            for s in [-1, 1] as [Float] {
                let q = simd_quatf(angle: s > 0 ? 0 : .pi, axis: V3(0, 1, 0)); var last: V3?
                for i in 0...9 { let a = Float(i) / 9, t = (1.05 - a * 1.5) * .pi, p = q.act(V3(cos(t) * 0.115, 0.085 + sin(t) * 0.105, 0.375)); if let l = last { mark.rod(l, p, 0.034, 0.034, blend: 0.004) }; last = p }
                mark.rod(last!, q.act(V3(0, -0.085, 0.375)), 0.034, 0.034, blend: 0.004); mark.ball(q.act(V3(0, -0.19, 0.375)), V3(repeating: 0.043), blend: 0)
            }
            let m = Materials.painted(rough: 0.08, rim: 1.2); m.emission.contents = PColor(rgb: 0x7a4bff); m.emission.intensity = 0.35
            let y = Materials.painted(rough: 0.2, metal: 0.5); y.emission.contents = PColor(rgb: 0xffc030); y.emission.intensity = 0.4
            let w = Materials.plain(0xffffff, glow: 0.9)
            return Props.build(cell: 0.02, [(glass, m, { p, _, _ in blend(rgb(0x5a2be0), rgb(0x28c8ff), step(-0.4, 0.4, p.y + p.x * 0.4)) }), (frame, y, { _, _, _ in rgb(0xffcf4a) }), (mark.solid, w, { _, _, _ in V3(1, 1, 1) })])
        }
        let n = SCNNode(geometry: g); n.simdScale = V3(repeating: 1.12)
        let holder = SCNNode(); holder.addChildNode(n)
        return holder
    }

    // MARK: Moving obstacles

    static func mover(_ m: Mover, _ d: LevelDef) -> SCNNode {
        let n = SCNNode(), c = SCNNode()
        if m.kind == .train { c.geometry = d.world == .core ? cart(Float(m.w), Float(m.h)) : train(Float(m.w), Float(m.h)) } else { c.geometry = ball(d.world); c.simdScale = V3(Float(m.w), Float(m.h), Float(m.w)) }
        n.addChildNode(c)
        return n
    }
    /// Unit-diameter rolling obstacle.
    private static func ball(_ w: WorldKey) -> SCNGeometry {
        Props.cached("ball\(w.rawValue)") {
            let R: Float = 0.5
            func sphere(_ m: SCNMaterial, _ extra: (inout Clay) -> Void = { _ in }, cell: Float = 0.022, _ p: @escaping (V3, V3, Int) -> V3) -> SCNGeometry { Props.build(cell: cell, [(Clay.one { $0.ball(V3(0, 0, 0), V3(repeating: R)); extra(&$0) }, m, p)]) }
            func dir(_ i: Int, _ n: Int) -> V3 { let y = 1 - (Float(i) + 0.5) / Float(n) * 2, r = sqrt(max(0, 1 - y * y)), a = Float(i) * 2.39996; return V3(cos(a) * r, y, sin(a) * r) }
            switch w {
            case .candy: return sphere(Materials.painted(rough: 0.12)) { p, _, _ in sin(atan2(p.y, p.x) * 5 + length(V2(p.x, p.y)) * 9) > 0 ? rgb(0xff3d78) : rgb(0xffffff) }
            case .forest:
                let s = Clay.one { c in c.rod(V3(0, 0, -0.32), V3(0, 0, 0.32), 0.42, 0.42, blend: 0); c.box(V3(0, 0, 1.38), V3(1, 1, 1), round: 0.02, blend: 0.03, cut: true); c.box(V3(0, 0, -1.38), V3(1, 1, 1), round: 0.02, blend: 0.03, cut: true); for i in 0..<9 { let a = Float(i) / 9 * 2 * Float.pi, x = cos(a) * Float(0.43), y = sin(a) * Float(0.43); c.rod(V3(x, y, -0.3), V3(x, y, 0.3), 0.06, 0.06, blend: 0.03) }; c.rod(V3(0.3, 0.2, 0), V3(0.5, 0.36, 0.05), 0.07, 0.05) }
                return Props.build(cell: 0.022, [(s, Materials.painted(), { p, n, _ in abs(n.z) > 0.8 ? (sin(length(V2(p.x, p.y)) * 58) > 0.2 ? rgb(0xd9a868) : rgb(0xb07a40)) : rgb(0x6a4428) * (0.75 + 0.5 * noise(V3(p.x * 14, p.y * 14, p.z * 4))) })])
            case .ice: return sphere(Materials.painted(rough: 0.8, rim: 0.7), { c in for i in 0..<22 { c.ball(dir(i, 22) * 0.4, V3(repeating: 0.11), blend: 0.06) } }) { p, n, _ in blend(rgb(0xb8dcf4), rgb(0xffffff), noise(p * 9) * 0.6 + 0.5) }
            case .pyramid: return sphere(Materials.painted(rough: 0.95), { c in for i in 0..<14 { c.ball(dir(i, 14) * 0.56, V3(repeating: 0.13), blend: 0.05, cut: true) } }) { p, _, _ in rgb(0xb0844e) * (0.62 + 0.6 * noise(p * 8)) }
            case .sea: // pufferfish
                let body = Clay.one { c in c.ball(V3(0, 0, 0), V3(0.41, 0.39, 0.4)); for i in 0..<40 { let d = dir(i, 40); c.rod(d * 0.36, d * 0.5, 0.035, 0.004, blend: 0.02, tag: 1) }; for s in [-1, 1] as [Float] { c.ball(V3(-0.02, 0.02, 0.42 * s), V3(0.12, 0.09, 0.03), blend: 0.02, tag: 2) }; c.ball(V3(-0.47, 0, 0), V3(0.1, 0.15, 0.03), blend: 0.03, tag: 2) }
                let eyes = Clay.one { c in for s in [-1, 1] as [Float] { c.ball(V3(0.26, 0.15, 0.27 * s), V3(repeating: 0.1), blend: 0) } }
                func skin(_ p: V3, _ n: V3, _ t: Int) -> V3 {
                    if t == 1 { return rgb(0xfff0b0) }
                    if t == 2 { return rgb(0xff9a3a) }
                    if p.y < -0.08 { return rgb(0xfff6e0) }
                    return spots(p * 7, 3).d < 0.24 ? rgb(0xb8681c) : rgb(0xffc040)
                }
                func pupil(_ p: V3, _ n: V3, _ t: Int) -> V3 {
                    let s: Float = p.z > 0 ? 1 : -1
                    let eye = V3(0.26, 0.15, 0.27 * s), look = normalize(V3(0.8, 0.1, 0.75 * s))
                    return simd_dot(normalize(p - eye), look) > 0.8 ? rgb(0x14141c) : rgb(0xffffff)
                }
                return Props.build(cell: 0.018, [(body, Materials.painted(rough: 0.35, rim: 0.6), skin), (eyes, Materials.painted(rough: 0.08, rim: 0), pupil)])
            case .golf: return sphere(Materials.painted(rough: 0.22), { c in for i in 0..<120 { c.ball(dir(i, 120) * 0.535, V3(repeating: 0.055), blend: 0.008, cut: true) } }, cell: 0.017) { _, _, _ in rgb(0xffffff) }
            case .volcano, .core:
                let m = Materials.painted(rough: 0.85); m.shaderModifiers = [.surface: "float3 v = _surface.diffuse.rgb; float hot = step(0.75, v.r) * step(v.b, 0.2); _surface.emission.rgb = v * hot * (1.5 + 0.5 * sin(scn_frame.time * 4.0));"]
                return sphere(m, { c in for i in 0..<16 { c.ball(dir(i, 16) * 0.4, V3(repeating: 0.13), blend: 0.02) } }) { p, _, _ in let q = SurfaceArt.cells(p.x * 4 + p.z * 2 + 9, p.y * 4 + p.z * 1.4 + 9, 64, 5); return q.edge < 0.1 ? rgb(0xff8a20) * 1.1 : rgb(0x4a2a26) * (0.7 + 0.5 * noise(p * 12)) }
            default: // patrol drone
                let hull = Clay.one { c in c.ball(V3(0, 0, 0), V3(0.4, 0.34, 0.4)); c.ring(V3(0, -0.02, 0), 0.43, 0.06, axis: V3(0, 1, 0), blend: 0.02, tag: 1); for s in [-1, 1] as [Float] { c.rod(V3(0, 0.25, 0.12 * s), V3(-0.06, 0.48, 0.18 * s), 0.02, 0.014, tag: 1); c.ball(V3(-0.06, 0.48, 0.18 * s), V3(repeating: 0.035), blend: 0, tag: 1) }; c.ball(V3(0.1, 0.05, 0.38), V3(0.2, 0.2, 0.09), blend: 0.01, cut: true) }
                let eye = Clay.one { $0.ball(V3(0.1, 0.05, 0.27), V3(0.17, 0.17, 0.09)) }
                let m = Materials.pbr(PColor.white, rough: 0.1); m.emission.contents = PColor(rgb: 0xff2f5a); m.emission.intensity = 1.6
                return Props.build(cell: 0.017, [(hull, Materials.painted(rough: 0.25, metal: 0.6), { _, _, t in rgb(t == 1 ? 0xffb347 : 0x8a9cc8) }), (eye, m, { p, _, _ in length(V2(p.x - 0.1, p.y - 0.05)) < 0.06 ? rgb(0xffffff) : rgb(0xff4060) })])
            }
        }
    }
    private static func train(_ w: Float, _ h: Float) -> SCNGeometry {
        Props.cached("train\(w)x\(h)") {
            let a = w / 2, b = h / 2
            let shell = Clay.one { c in c.box(V3(-0.1, 0.05, -0.3), V3(a - 0.12, b - 0.08, 0.72), round: 0.16); c.box(V3(a - 0.35, -0.05, -0.3), V3(0.35, b - 0.2, 0.66), round: 0.2, blend: 0.12)
                let n = max(2, Int(w / 1.05)); for i in 0..<n { c.box(V3(-a + 0.55 + Float(i) * (w - 1.3) / Float(max(1, n - 1)), 0.2, 0.42), V3(0.33, b * 0.33, 0.07), round: 0.05, blend: 0.01, cut: true) } }
            let glass = Clay.one { c in let n = max(2, Int(w / 1.05)); for i in 0..<n { c.box(V3(-a + 0.55 + Float(i) * (w - 1.3) / Float(max(1, n - 1)), 0.2, 0.36), V3(0.33, b * 0.33, 0.03), round: 0.03) } }
            let lamps = Clay.one { c in for z in [-0.75, 0.12] as [Float] { c.ball(V3(a - 0.02, -b * 0.4, z), V3(0.06, 0.12, 0.12), blend: 0) } }
            let gear = Clay.one { c in var x = -a + 0.5; while x < a - 0.3 { c.rod(V3(x, -b + 0.16, 0.25), V3(x, -b + 0.16, 0.38), 0.17, 0.17, blend: 0); x += 0.75 } }
            let lit = Materials.pbr(PColor.white, rough: 0.1); lit.emission.contents = PColor(rgb: 0xfff0b8); lit.emission.intensity = 1.1
            let hot = Materials.pbr(PColor.white, rough: 0.2); hot.emission.contents = PColor(rgb: 0xfff6d8); hot.emission.intensity = 3
            return Props.build(cell: 0.035, [(shell, Materials.painted(rough: 0.22, metal: 0.35, rim: 0.5), { p, _, _ in p.y < -b * 0.35 ? rgb(0x2a3048) : abs(p.y + b * 0.2) < 0.06 ? rgb(0xffe066) : rgb(0xe23a50) }), (glass, lit, { _, _, _ in rgb(0xfff0c0) }), (lamps, hot, { _, _, _ in rgb(0xffffff) }), (gear, Materials.painted(rough: 0.35, metal: 0.8), { _, _, _ in rgb(0x7a8298) })])
        }
    }
    private static func cart(_ w: Float, _ h: Float) -> SCNGeometry {
        Props.cached("cart\(w)x\(h)") {
            let a = w / 2, b = h / 2
            let tub = Clay.one { c in c.box(V3(0, 0, -0.1), V3(a - 0.06, b - 0.24, 0.52), round: 0.08); c.box(V3(0, b * 0.75, -0.1), V3(a - 0.17, b * 0.75, 0.42), round: 0.05, blend: 0.02, cut: true); for x in stride(from: -a + 0.2, through: a - 0.2, by: 0.55) { c.box(V3(x, -0.02, 0.43), V3(0.05, b - 0.26, 0.03), round: 0.015, blend: 0.01, tag: 1) } }
            let wheels = Clay.one { c in for x in [-a + 0.42, a - 0.42] { c.rod(V3(x, -b + 0.2, 0.28), V3(x, -b + 0.2, 0.42), 0.2, 0.2, blend: 0) } }
            let m = Materials.pbr(PColor.white, rough: 0.15); m.emission.contents = PColor(rgb: 0xc58bff); m.emission.intensity = 0.7
            let gems = Clay.one { c in var i = 0; var x = -a + 0.35; while x < a - 0.25 { c.rod(V3(x, 0, -0.1), V3(x + 0.1 * Float(i % 3 - 1), b * 0.55 + 0.32 * hash(SIMD3(i, 1, 1)), -0.1 + 0.15 * Float(i % 2)), 0.17, 0.05, blend: 0.0); x += 0.27; i += 1 } }
            return Props.build(cell: 0.032, [(tub, Materials.painted(rough: 0.55, metal: 0.4), { p, _, t in t == 1 ? rgb(0xc8a060) : rgb(0x8a5a3c) * (0.75 + 0.45 * noise(p * 6)) }), (wheels, Materials.painted(rough: 0.35, metal: 0.8), { _, _, _ in rgb(0x6a6478) }), (gems, m, { _, n, _ in blend(rgb(0x9a5cff), rgb(0xf0d8ff), 0.5 + n.y * 0.5) })])
        }
    }

    // MARK: Particles

    static func rising(_ c: Int, rate: Double, size: Double, speed: Double, life: Double, add: Bool, bubble: Bool = false) -> SCNParticleSystem {
        let p = SCNParticleSystem()
        p.birthRate = rate; p.particleLifeSpan = life; p.particleLifeSpanVariation = life * 0.3; p.warmupDuration = life
        p.particleSize = size; p.particleSizeVariation = size * 0.5; p.particleVelocity = speed; p.particleVelocityVariation = speed * 0.5
        p.birthDirection = .constant; p.emittingDirection = SCNVector3(0, 1, 0); p.spreadingAngle = 14; p.birthLocation = .volume
        p.particleImage = bubble ? IconArt.bubble() : dot; p.particleColor = PColor(rgb: c, bubble ? 0.7 : 0.9)
        p.blendMode = add ? .additive : .alpha; p.isLightingEnabled = false; p.isAffectedByGravity = false
        let fade = CAKeyframeAnimation(); fade.values = [0, 1, 0.8, 0]; fade.keyTimes = [0, 0.15, 0.6, 1]; fade.duration = 1
        p.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade)]
        return p
    }
    /// One-off puff or spark shower.
    public static func burst(_ c: Int, count: Int, dust: Bool) -> SCNParticleSystem {
        let p = SCNParticleSystem()
        p.loops = false; p.emissionDuration = 0.02; p.birthRate = Double(count) * 50; p.particleLifeSpan = dust ? 0.5 : 0.65; p.particleLifeSpanVariation = 0.2
        p.particleSize = dust ? 0.16 : 0.2; p.particleSizeVariation = 0.08; p.particleVelocity = dust ? 1.8 : 5.5; p.particleVelocityVariation = dust ? 1.6 : 4
        p.birthDirection = .random; p.spreadingAngle = 180; p.emitterShape = SCNSphere(radius: 0.1)
        p.acceleration = SCNVector3(0, dust ? 0.8 : -7, 0); p.dampingFactor = dust ? 2 : 0.6
        p.particleImage = dust ? soft : spark; p.particleColor = PColor(rgb: c, dust ? 0.4 : 1); p.blendMode = dust ? .alpha : .additive; p.isLightingEnabled = false
        let s = CAKeyframeAnimation(); s.values = dust ? [0.6, 1.6] : [1, 0]; s.duration = 1
        let o = CAKeyframeAnimation(); o.values = [dust ? 0.4 : 1, 0]; o.duration = 1
        p.propertyControllers = [.size: SCNParticlePropertyController(animation: { s.values = (dust ? [0.22, 0.62] : [0.26, 0.02]); return s }()), .opacity: SCNParticlePropertyController(animation: o)]
        return p
    }
}
