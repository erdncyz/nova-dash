import Foundation
import NovaArt
import NovaCore
import SceneKit
import simd

/// Shorthand for sculpting props.
struct Clay {
    var solid = Solid()
    static func one(_ body: (inout Clay) -> Void) -> Solid { var c = Clay(); body(&c); return c.solid }
    mutating func rod(_ a: V3, _ b: V3, _ r1: Float, _ r2: Float, blend: Float = 0.04, tag: Int = 0, cut: Bool = false) {
        solid.prims.append(Prim(shape: .cone(a: a, b: b, ra: r1, rb: r2), bone: 0, blend: blend, tag: tag, cut: cut))
    }
    mutating func ball(_ c: V3, _ r: V3, blend: Float = 0.04, tag: Int = 0, rot: simd_quatf = .init(ix: 0, iy: 0, iz: 0, r: 1), cut: Bool = false) {
        solid.prims.append(Prim(shape: .ellipsoid(r: r), center: c, rot: rot, bone: 0, blend: blend, tag: tag, cut: cut))
    }
    mutating func box(_ c: V3, _ h: V3, round: Float, blend: Float = 0, tag: Int = 0, rot: simd_quatf = .init(ix: 0, iy: 0, iz: 0, r: 1), cut: Bool = false) {
        solid.prims.append(Prim(shape: .box(half: h, round: round), center: c, rot: rot, bone: 0, blend: blend, tag: tag, cut: cut))
    }
    mutating func ring(_ c: V3, _ R: Float, _ r: Float, axis: V3 = V3(0, 0, 1), blend: Float = 0, tag: Int = 0) {
        solid.prims.append(Prim(shape: .torus(R: R, r: r), center: c, rot: simd_quatf(from: V3(0, 1, 0), to: normalize(axis)), bone: 0, blend: blend, tag: tag))
    }
}

extension Materials {
    static func plain(_ c: Int, rough: Double = 0.6, metal: Double = 0, glow: Double = 0, soft: Bool = false) -> SCNMaterial {
        let m = pbr(PColor(rgb: c), rough: rough, metal: metal)
        if glow > 0 { m.emission.contents = PColor(rgb: c); m.emission.intensity = glow }
        return soft ? rimmed(m, amount: 0.35) : m
    }
    /// White base for vertex-coloured props.
    static func painted(rough: Double = 0.75, metal: Double = 0, rim: Double = 0.3) -> SCNMaterial { rimmed(pbr(PColor.white, rough: rough, metal: metal), amount: rim) }
    /// Ignores lights: glows, zones, tags.
    static func flat(_ c: Int, _ alpha: Double = 1, add: Bool = false) -> SCNMaterial {
        let m = SCNMaterial()
        // additive light is dimmed through its colour, SceneKit ignores transparency there
        m.lightingModel = .constant; m.diffuse.contents = PColor(rgb: add ? mix3(0, c, Float(alpha)) : c); m.transparency = add ? 1 : alpha
        m.blendMode = add ? .add : .alpha; m.writesToDepthBuffer = false; m.isDoubleSided = true
        return m
    }
    static func pulsing(_ c: Int, power: Double, speed: Double, delay: Double = 0) -> SCNMaterial {
        let m = plain(c, rough: 0.4)
        m.shaderModifiers = [.surface: """
        #pragma arguments
        float power;
        float speed;
        float shift;
        #pragma body
        _surface.emission.rgb = _surface.diffuse.rgb * power * (0.18 + 0.82 * pow(0.5 + 0.5 * sin(scn_frame.time * speed - shift), 2.0));
        """]
        m.setValue(NSNumber(value: Float(power)), forKey: "power"); m.setValue(NSNumber(value: Float(speed)), forKey: "speed"); m.setValue(NSNumber(value: Float(delay)), forKey: "shift")
        return m
    }
}

/// Mountains, hills and dunes: a displaced cone with vertex colours.
enum Relief {
    static func hill(radius: Float, height: Float, seed: Int, rough: Float, shape: (Float) -> Float, color: (Float, Float, V3) -> V3) -> SCNGeometry {
        let rings = 30, sides = 56
        var pos: [V3] = [], col: [V3] = [], uv: [SIMD2<Float>] = [], idx: [UInt32] = []
        for r in 0...rings { for s in 0...sides {
            let t = Float(r) / Float(rings), a = Float(s % sides) / Float(sides) * 2 * .pi
            let d = V3(cos(a), 0, sin(a)), q = V3(d.x * t * 3 + Float(seed) * 7, 0, d.z * t * 3)
            let n = noise(q) * 0.6 + noise(q * 2.7) * 0.28 + noise(q * 6) * 0.12 - 0.5
            let p = d * t * radius * (1 + n * 0.25 * rough) + V3(0, height * (shape(t) + n * rough * 0.5 * min(1, (1 - t) * 4) * min(1, 0.35 + t * 3)), 0)
            pos.append(p); uv.append(.zero); col.append(V3(t, n, 0))
            if r < rings, s < sides { let i = UInt32(r * (sides + 1) + s), w = UInt32(sides + 1); idx += [i, i + w + 1, i + w, i, i + 1, i + w + 1] }
        } }
        var nrm = [V3](repeating: V3(0, 0, 0), count: pos.count)
        for k in stride(from: 0, to: idx.count, by: 3) {
            let (a, b, c) = (Int(idx[k]), Int(idx[k + 1]), Int(idx[k + 2])), n = cross(pos[b] - pos[a], pos[c] - pos[a])
            nrm[a] += n; nrm[b] += n; nrm[c] += n
        }
        for r in 0...rings { let i = r * (sides + 1), j = i + sides, n = nrm[i] + nrm[j]; nrm[i] = n; nrm[j] = n }
        nrm = nrm.map { length($0) > 1e-6 ? normalize($0) : V3(0, 1, 0) }
        for i in pos.indices { col[i] = color(col[i].x, max(0, pos[i].y / height), nrm[i] + V3(0, col[i].y * 0.6, 0)) }
        let g = SCNGeometry(sources: [ModelFile.source(pos, .vertex, 3), ModelFile.source(nrm, .normal, 3), ModelFile.source(col.map(linear), .color, 3)], elements: [ModelFile.element(idx)])
        g.materials = [Materials.painted(rough: 0.9, rim: 0.15)]
        return g
    }
}

/// Mood of a world: light, haze and reflections.
struct Mood {
    var sky: Int, horizon: Int, ground: Int, sun: Int, sunPower: Double, env: Double, haze: Int, hazeNear: Double = 34, hazeFar: Double = 120, back: Int, backPower = 420.0
    static func of(_ w: WorldKey) -> Mood {
        switch w {
        case .space: Mood(sky: 0x5a6ab8, horizon: 0x8aa0f0, ground: 0x4a5078, sun: 0xffffff, sunPower: 980, env: 0.8, haze: 0x222b5a, back: 0x6a9cff)
        case .station: Mood(sky: 0x8ab4e8, horizon: 0x7a94d8, ground: 0x3a4468, sun: 0xeaf4ff, sunPower: 780, env: 0.95, haze: 0x1c2a4a, back: 0x4ef0ff)
        case .candy: Mood(sky: 0xffd9f0, horizon: 0xffb8dc, ground: 0xc07ab0, sun: 0xfff0dc, sunPower: 900, env: 0.95, haze: 0xe884b8, hazeFar: 105, back: 0xff9fe0)
        case .forest: Mood(sky: 0xc0ecd0, horizon: 0x9ed8a8, ground: 0x3e6040, sun: 0xfff0c0, sunPower: 980, env: 0.85, haze: 0x2f7050, hazeFar: 95, back: 0xc8ff9e)
        case .ice: Mood(sky: 0xd8f2ff, horizon: 0xa8dcf8, ground: 0x7ab0d0, sun: 0xfff6ea, sunPower: 860, env: 0.9, haze: 0x5a9cc0, hazeFar: 110, back: 0x8fdcff)
        case .pyramid: Mood(sky: 0xe8b878, horizon: 0xc88c50, ground: 0x6a4420, sun: 0xffdca0, sunPower: 820, env: 0.75, haze: 0x5a3a1c, back: 0xffb347, backPower: 260)
        case .sea: Mood(sky: 0x9ce8ff, horizon: 0x58b8dc, ground: 0x1c5070, sun: 0xd8fbff, sunPower: 880, env: 0.9, haze: 0x0c5878, hazeNear: 28, hazeFar: 78, back: 0x9fffe0)
        case .metro: Mood(sky: 0xe0e4f4, horizon: 0xa8b0cc, ground: 0x50566c, sun: 0xfff4dc, sunPower: 720, env: 0.85, haze: 0x2a2e3e, back: 0xffe9a0, backPower: 280)
        case .golf: Mood(sky: 0xd4e4ff, horizon: 0xffd8b0, ground: 0x70a058, sun: 0xffe2b0, sunPower: 1050, env: 0.9, haze: 0xd89a70, hazeFar: 130, back: 0xffd8b0)
        case .volcano: Mood(sky: 0xa86858, horizon: 0xe07048, ground: 0x7a3020, sun: 0xffd0a0, sunPower: 820, env: 0.75, haze: 0x5a1c10, hazeFar: 105, back: 0xff6a2a, backPower: 700)
        case .core: Mood(sky: 0xa880b8, horizon: 0xd07890, ground: 0x803848, sun: 0xffdcd0, sunPower: 740, env: 0.8, haze: 0x3a1828, back: 0xff6a9a, backPower: 600)
        }
    }
}

/// Everything behind the course. Outdoor worlds get layers of landscape, indoor ones a wall.
enum Scenery {
    /// `span` is the course width in tiles, `rows` its height. The node's origin is the course's top left corner.
    static func build(_ def: LevelDef) -> (fixed: SCNNode, floating: SCNNode) {
        let fixed = SCNNode(), floating = SCNNode(), W = Float(def.level.w), H = Float(def.level.h)
        if def.level.interior { wall(def, fixed, W, H) } else { landscape(def, floating, W) }
        return (fixed, floating)
    }

    private static func r(_ i: Int, _ k: Int, _ w: WorldKey) -> Float { hash(SIMD3(i, k, w.hashSeed)) }

    private static func put(_ g: SCNGeometry, _ to: SCNNode, _ p: V3, scale: Float = 1, turn: Float = 0, shadow: Bool = false) {
        let n = SCNNode(geometry: g)
        n.simdPosition = p; n.simdScale = V3(repeating: scale); n.simdOrientation = simd_quatf(angle: turn, axis: V3(0, 1, 0)); n.castsShadow = shadow
        to.addChildNode(n)
    }

    // MARK: Outdoors. y = 0 is the middle of the view.

    private static func landscape(_ def: LevelDef, _ root: SCNNode, _ W: Float) {
        let w = def.world
        /// Places things over the whole course at one distance.
        func row(z: Float, step: Float, y: Float, jitter: Float = 0.5, _ make: (Int, V3) -> Void) {
            let reach = 22 + -z * 0.62
            var i = 0, x = -reach
            while x < W + reach { make(i, V3(x + (r(i, 91, w) - 0.5) * step * jitter, y, z + (r(i, 92, w) - 0.5) * 4)); i += 1; x += step }
        }
        switch w {
        case .candy:
            let hills = [0xff9fd0, 0xffc0dc, 0xd8a0f0].enumerated().map { k, c in Props.cached("candyhill\(k)") { Relief.hill(radius: 13, height: 9, seed: k + 1, rough: 0.12, shape: { cos($0 * .pi / 2) }, color: { t, h, n in h > 0.8 + 0.02 * sin(n.x * 7) ? rgb(0xfffaf4) : blend(rgb(c), rgb(0xffffff), 0.12 * Float(Int(h * 9) % 2)) }) } }
            let pops = (0..<3).map(lollipop), cane = candyCane(), cloud = cloud(0xffe6f6), cup = cupcake()
            row(z: -62, step: 15, y: -17) { i, p in put(hills[i % 3], root, p, scale: 1.5 + r(i, 1, w)) }
            row(z: -30, step: 11, y: -13) { i, p in put(hills[(i + 1) % 3], root, p, scale: 0.75 + r(i, 2, w) * 0.5) }
            row(z: -22, step: 7.5, y: -9) { i, p in i % 4 == 3 ? put(cup, root, p + V3(0, 2.5, 0), scale: 3.4, turn: r(i, 5, w)) : i % 2 == 0 ? put(pops[i / 2 % 3], root, p, scale: 6 + 3 * r(i, 3, w), turn: (r(i, 4, w) - 0.5)) : put(cane, root, p, scale: 5.5 + 3 * r(i, 3, w), turn: (r(i, 4, w) - 0.5) * 1.6) }
            row(z: -44, step: 13, y: 9) { i, p in put(cloud, root, p + V3(0, r(i, 6, w) * 8, 0), scale: 3 + 2 * r(i, 7, w)) }
        case .forest:
            let pines = (0..<2).map { pine($0, snow: false) }, oaks = (0..<3).map(oak), shroom = mushroom(), back = Props.cached("foresthill") { Relief.hill(radius: 14, height: 8, seed: 5, rough: 0.35, shape: { cos($0 * .pi / 2) }, color: { _, h, n in blend(rgb(0x2a6a42), rgb(0x5aa860), h + n.y * 0.2) }) }
            row(z: -66, step: 13, y: -19) { i, p in put(back, root, p, scale: 1.4 + r(i, 1, w)) }
            row(z: -44, step: 4.2, y: -13) { i, p in put(pines[i % 2], root, p, scale: 11 + 6 * r(i, 2, w), turn: r(i, 3, w) * 6) }
            row(z: -20, step: 8, y: -10.5) { i, p in put(oaks[i % 3], root, p, scale: 9 + 4 * r(i, 4, w), turn: r(i, 5, w) * 6) }
            row(z: -14, step: 13, y: -8) { i, p in put(shroom, root, p, scale: 3 + 2 * r(i, 6, w), turn: r(i, 7, w) * 6) }
        case .ice:
            let peaks = (0..<3).map { k in Props.cached("peak\(k)") { Relief.hill(radius: 10, height: 14, seed: k + 11, rough: 0.75, shape: { pow(1 - $0, 1.15) }, color: { _, h, n in blend(rgb(0x5a90b8), rgb(0xf6fdff), step(0.35, 0.62, h * 0.5 + n.y * 0.62)) }) } }
            let trees = (0..<2).map { pine($0, snow: true) }, shard = crystals(0x9fe4ff, seed: 3, glow: 0.12)
            row(z: -74, step: 13, y: -20) { i, p in put(peaks[i % 3], root, p, scale: 1.8 + r(i, 1, w) * 0.9, turn: r(i, 2, w) * 6) }
            row(z: -38, step: 12, y: -16) { i, p in put(peaks[(i + 1) % 3], root, p, scale: 0.8 + r(i, 3, w) * 0.5, turn: r(i, 4, w) * 6) }
            row(z: -23, step: 5, y: -10) { i, p in i % 4 == 0 ? put(shard, root, p, scale: 4 + 2 * r(i, 6, w), turn: r(i, 7, w) * 6) : put(trees[i % 2], root, p, scale: 5.5 + 4 * r(i, 5, w), turn: r(i, 7, w) * 6) }
        case .sea:
            let rock = Props.cached("searock") { Relief.hill(radius: 9, height: 9, seed: 21, rough: 0.9, shape: { cos($0 * .pi / 2) }, color: { _, h, n in blend(rgb(0x1c5a78), rgb(0x4aa0a8), h * 0.6 + n.y * 0.3) }) }
            let corals = [0xff7a6a, 0xff5fc8, 0xffc24a].enumerated().map { coral($0, $1) }, weed = kelp(), fan = [0xb46aff, 0xff8a4a].enumerated().map { brain($0, $1) }
            row(z: -40, step: 10, y: -15) { i, p in put(rock, root, p, scale: 1.1 + r(i, 1, w) * 0.9, turn: r(i, 2, w) * 6) }
            row(z: -27, step: 8.5, y: -12, jitter: 1) { i, p in put(weed, root, p, scale: 8 + 7 * r(i, 3, w), turn: r(i, 4, w) * 6) }
            row(z: -15, step: 4.6, y: -8.6) { i, p in i % 3 == 2 ? put(fan[i / 3 % 2], root, p, scale: 2.4 + 1.5 * r(i, 5, w)) : put(corals[i % 3], root, p, scale: 4 + 2.6 * r(i, 5, w), turn: r(i, 6, w) * 6) }
        case .golf:
            let hill = [0x6cc04a, 0x58a848].enumerated().map { k, c in Props.cached("golfhill\(k)") { Relief.hill(radius: 15, height: 6.5, seed: k + 31, rough: 0.15, shape: { 0.5 + 0.5 * cos($0 * .pi) }, color: { t, h, n in rgb(c) * (0.85 + 0.25 * h + 0.09 * (sin(n.x * 14) > 0 ? 1 : -1)) }) } }
            let oaks = (0..<3).map(oak), flag = golfFlag(), cl = cloud(0xfff4ea)
            row(z: -70, step: 14, y: -17) { i, p in put(hill[i % 2], root, p, scale: 1.7 + r(i, 1, w) * 0.8) }
            row(z: -34, step: 15, y: -13) { i, p in put(hill[(i + 1) % 2], root, p, scale: 0.9 + r(i, 2, w) * 0.4); if i % 2 == 0 { put(flag, root, p + V3(0, 6 * (0.9 + r(i, 2, w) * 0.4), 0), scale: 5) } }
            row(z: -24, step: 9, y: -10.5) { i, p in put(oaks[i % 3], root, p, scale: 6 + 3 * r(i, 3, w), turn: r(i, 4, w) * 6) }
            row(z: -58, step: 15, y: 11) { i, p in put(cl, root, p + V3(0, r(i, 6, w) * 9, 0), scale: 3.4 + 2 * r(i, 7, w)) }
        case .volcano:
            let cones = (0..<2).map { k in Props.cached("volcano\(k)") { Relief.hill(radius: 13, height: 15, seed: k + 41, rough: 0.5, shape: { t in t < 0.13 ? 0.80 - (0.13 - t) * 0.8 : pow(1 - (t - 0.13) / 0.87, 1.7) * 0.82 }, color: { t, h, n in t < 0.12 ? rgb(0xffb040) * 1.6 : blend(blend(rgb(0x4a221c), rgb(0x7a3a2a), n.y * 0.6), rgb(0xff6a24) * 1.5, step(0.70, 0.85, h + n.x * 0.12)) }) } }
            let spire = Props.cached("spire") { Relief.hill(radius: 3, height: 9, seed: 55, rough: 1, shape: { pow(1 - $0, 1.4) }, color: { _, h, n in blend(rgb(0x8a3018), rgb(0x3a1c1a), step(0, 0.3, h)) * (0.8 + 0.4 * n.y) }) }
            row(z: -66, step: 26, y: -18) { i, p in put(cones[i % 2], root, p, scale: 1.7 + r(i, 1, w) * 0.7, turn: r(i, 2, w) * 6) }
            row(z: -28, step: 6, y: -12) { i, p in put(spire, root, p, scale: 0.8 + r(i, 3, w) * 0.8, turn: r(i, 4, w) * 6) }
        default:
            let rock = Props.cached("moonhill") { Relief.hill(radius: 14, height: 5, seed: 61, rough: 0.6, shape: { cos($0 * .pi / 2) }, color: { _, h, n in blend(rgb(0x5a6498), rgb(0xb4bee4), h * 0.5 + n.y * 0.4) }) }
            row(z: -60, step: 13, y: -15) { i, p in put(rock, root, p, scale: 1.3 + r(i, 1, w), turn: r(i, 2, w) * 6) }
            row(z: -26, step: 12, y: -11) { i, p in put(rock, root, p, scale: 0.5 + r(i, 3, w) * 0.4, turn: r(i, 4, w) * 6) }
        }
    }

    // MARK: Indoors

    private static func wall(_ def: LevelDef, _ root: SCNNode, _ W: Float, _ H: Float) {
        let w = def.world, th = def.theme, z: Float = -3.1
        // relief wall in the world's own material, darker than the course
        var s = Slab()
        let c = blend(rgb(th.tileFace), rgb(th.skyBottom), 0.45) * (w == .metro ? 1.35 : w == .pyramid ? 0.85 : 0.95)
        let a = V3(-12, 12, z), b = V3(W + 12, -H - 12, z)
        let ids = [(a.x, b.y), (b.x, b.y), (b.x, a.y), (a.x, a.y)].map { s.add(V3($0.0, $0.1, z), V3(0, 0, 1), c, SIMD2($0.0, -$0.1) / (SurfaceArt.span * 1.7)) }
        s.quad(ids[0], ids[1], ids[2], ids[3])
        let back = SCNNode(geometry: s.geometry(SurfaceArt.material(w, cap: false, glow: th.neb1, glowPower: 0.5)))
        back.castsShadow = false
        root.addChildNode(back)

        func open(_ x: Float, _ y: Float) -> Bool { let l = def.level; return l.tile(Int(x), Int(-y)) == .empty && l.tile(Int(x) - 1, Int(-y)) == .empty && l.tile(Int(x) + 1, Int(-y)) == .empty }
        let cols = Int(W / 7), rows = Int(H / 6) + 1
        for j in 0..<rows { for i in 0..<cols {
            let k = i + j * 31, x = (Float(i) + 0.5) * 7 + (r(k, 1, w) - 0.5) * 1.5, y = -(Float(j) + 0.45) * 6
            guard open(x, y) else { continue }
            switch w {
            case .station:
                if k % 3 != 1 { put(porthole(), root, V3(x, y, z + 0.05), scale: 1.5) } else { put(pipes(), root, V3(x, y, z + 0.15), scale: 1) }
            case .pyramid:
                if k % 3 == 0 { put(torch(), root, V3(x, y, z + 0.35)); glow(root, V3(x, y + 0.75, z + 0.5), 0xffa040, 4.6, 0.55) } else { put(glyph(k % 4), root, V3(x, y, z + 0.02), scale: 1.25) }
            case .metro:
                if k % 3 == 0 { put(poster(k / 3 % 4), root, V3(x, y, z + 0.05), scale: 1.2) } else if k % 3 == 1 { put(lamp(), root, V3(x, y + 1.4, z + 0.3)); glow(root, V3(x, y + 1.2, z + 0.4), 0xfff0c0, 5, 0.35) }
            default:
                let col = [0xc58bff, 0x4ef0ff, 0xff5a8a][k % 3]
                put(crystals(col, seed: k % 3, glow: 0.7), root, V3(x, y - 1, z + 0.1), scale: 1.2 + r(k, 3, w) * 0.9, turn: r(k, 4, w) * 6); glow(root, V3(x, y - 0.4, z + 0.3), col, 5, 0.4)
            }
        } }
    }
    static func glow(_ root: SCNNode, _ p: V3, _ c: Int, _ size: Float, _ a: Double) {
        let g = Props.cached("glow\(c)\(size)") {
            let g = SCNPlane(width: CGFloat(size), height: CGFloat(size)), m = Materials.flat(c, 1, add: true)
            m.diffuse.contents = GlowPicture.image(c)
            g.materials = [m]
            return g
        }
        let n = SCNNode(geometry: g); n.simdPosition = p; n.opacity = CGFloat(a); n.castsShadow = false; n.renderingOrder = 2
        root.addChildNode(n)
    }

    // MARK: Models

    private static func lollipop(_ k: Int) -> SCNGeometry {
        Props.cached("pop\(k)") {
            let c = [0xff4f8a, 0x38d890, 0xffc22a][k]
            let stick = Clay.one { $0.rod(V3(0, 0, 0), V3(0, 0.75, 0), 0.022, 0.022) }
            let head = Clay.one { $0.ball(V3(0, 0.95, 0), V3(0.26, 0.26, 0.085)); $0.ring(V3(0, 0.95, 0), 0.235, 0.04, blend: 0.03) }
            return Props.build(cell: 0.022, [(stick, Materials.painted(rough: 0.4), { _, _, _ in rgb(0xfff6fa) }), (head, Materials.painted(rough: 0.12), { p, _, _ in
                let d = V2(p.x, p.y - 0.95), a = atan2(d.y, d.x), q = sin(a * 3 + length(d) * 22); return q > 0 ? rgb(c) : rgb(0xfff4f8)
            })])
        }
    }
    private static func candyCane() -> SCNGeometry {
        Props.cached("cane") {
            let s = Clay.one { c in
                c.rod(V3(0, 0, 0), V3(0, 0.85, 0), 0.055, 0.055, blend: 0)
                for i in 0..<10 { let a = Float(i) / 10 * .pi, b = Float(i + 1) / 10 * .pi; c.rod(V3(0.17 - 0.17 * cos(a), 0.85 + 0.17 * sin(a), 0), V3(0.17 - 0.17 * cos(b), 0.85 + 0.17 * sin(b), 0), 0.055, 0.055, blend: 0.005) }
            }
            return Props.build(cell: 0.018, [(s, Materials.painted(rough: 0.15), { p, _, _ in
                let t = p.y < 0.85 ? p.y : 0.85 + 0.17 * atan2(p.y - 0.85, 0.17 - p.x); return sin(t * 38 + atan2(p.z, p.x) * (p.y < 0.85 ? 1 : 0)) > 0.1 ? rgb(0xff3d68) : rgb(0xffffff)
            })])
        }
    }
    private static func cupcake() -> SCNGeometry {
        Props.cached("cup") {
            let cup = Clay.one { $0.rod(V3(0, 0.1, 0), V3(0, 0.42, 0), 0.3, 0.4) ; $0.box(V3(0, -0.25, 0), V3(1, 0.25, 1), round: 0, tag: 0, cut: true) }
            let cream = Clay.one { c in for i in 0..<4 { let t = Float(i); c.ring(V3(0, 0.6 + t * 0.17, 0), 0.3 - t * 0.085, 0.135 - t * 0.014, axis: V3(0.08, 1, 0), blend: 0.03) }; c.rod(V3(0, 0.6, 0), V3(0, 1.22, 0), 0.25, 0.05, blend: 0.05) }
            let cherry = Clay.one { $0.ball(V3(0, 1.36, 0), V3(0.12, 0.115, 0.12)) }
            return Props.build(cell: 0.03, [(cup, Materials.painted(), { p, _, _ in sin(atan2(p.z, p.x) * 18) > 0 ? rgb(0x9a5ae0) : rgb(0xc08af5) }), (cream, Materials.painted(rough: 0.3), { p, _, _ in let s = spots(p * 7, 4); return s.d < 0.2 ? rgb([0x4ef0a0, 0xffd34a, 0xff4f8a][Int(s.r * 2.99)]) : rgb(0xffeef8) }), (cherry, Materials.painted(rough: 0.1), { _, _, _ in rgb(0xe8203c) })])
        }
    }
    private static func cloud(_ c: Int) -> SCNGeometry {
        Props.cached("cloud\(c)") {
            let s = Clay.one { k in for (x, y, r) in [(-0.8, 0, 0.42), (-0.3, 0.18, 0.58), (0.35, 0.12, 0.5), (0.85, -0.02, 0.36), (0, -0.12, 0.5)] as [(Float, Float, Float)] { k.ball(V3(x, y, 0), V3(r, r * 0.8, r * 0.8), blend: 0.12) } }
            return Props.build(cell: 0.06, [(s, Materials.painted(rough: 1, rim: 0.5), { _, n, _ in rgb(c) * (0.9 + 0.1 * n.y) })])
        }
    }
    private static func pine(_ k: Int, snow: Bool) -> SCNGeometry {
        Props.cached("pine\(k)\(snow)") {
            let trunk = Clay.one { $0.rod(V3(0, 0, 0), V3(0, 0.35, 0), 0.04, 0.03) }
            let green = Clay.one { c in
                for i in 0..<4 {
                    let t = Float(i) / 4, y = 0.22 + t * 0.62, R = 0.27 - t * 0.17
                    c.rod(V3(0, y + 0.3, 0), V3(0, y + 0.02, 0), 0.01, R * 0.62, blend: 0.01)
                    for j in 0..<9 { let a = Float(j) / 9 * 2 * .pi + t * 3 + Float(k); c.rod(V3(cos(a) * R * 0.45, y + 0.07, sin(a) * R * 0.45), V3(cos(a) * R * 1.08, y - 0.055, sin(a) * R * 1.08), 0.07 * (1 - t * 0.4), 0.014, blend: 0.05) }
                }
            }
            return Props.build(cell: 0.024, [(trunk, Materials.painted(), { _, _, _ in rgb(0x5a3a24) }), (green, Materials.painted(), { p, n, _ in
                let g = blend(rgb(snow ? 0x2f7a78 : k == 0 ? 0x1f7a46 : 0x2c8c4a), rgb(snow ? 0x5aa8a0 : 0x7cd060), step(0.1, 0.32, length(V2(p.x, p.z)))) * (0.75 + 0.3 * n.y); return snow ? blend(g, rgb(0xf8feff), step(0.25, 0.6, n.y)) : g
            })])
        }
    }
    private static func oak(_ k: Int) -> SCNGeometry {
        Props.cached("oak\(k)") {
            let trunk = Clay.one { c in c.rod(V3(0, 0, 0), V3(0.02, 0.55, 0), 0.075, 0.045); c.rod(V3(0.01, 0.35, 0), V3(-0.18, 0.62, 0.04), 0.035, 0.02); c.rod(V3(0.01, 0.4, 0), V3(0.2, 0.66, -0.03), 0.035, 0.02); for j in 0..<4 { let a = Float(j) * 1.57 + 0.4; c.rod(V3(0, 0.08, 0), V3(cos(a) * 0.15, 0, sin(a) * 0.15), 0.04, 0.015, blend: 0.05) } }
            let crown = Clay.one { c in for i in 0..<13 { let a = Float(i) * 2.4 + Float(k), t = Float(i) / 13, r = 0.29 * sqrt(1 - t * t * 0.8); c.ball(V3(cos(a) * r, 0.68 + t * 0.32, sin(a) * r * 0.8), V3(repeating: 0.17 + 0.05 * hash(SIMD3(i, k, 1))), blend: 0.035) }; c.ball(V3(0, 0.78, 0), V3(0.26, 0.24, 0.24)) }
            let col = [0x3aa04a, 0x57b544, 0x2f9058][k]
            return Props.build(cell: 0.026, [(trunk, Materials.painted(), { p, _, _ in rgb(0x6a452c) * (0.8 + 0.4 * noise(p * V3(30, 5, 30))) }), (crown, Materials.painted(), { p, n, _ in blend(rgb(col) * 0.62, blend(rgb(col), rgb(0xd8f27a), 0.4), step(-0.7, 0.9, n.y) * 0.75 + noise(p * 22) * 0.25) })])
        }
    }
    static func mushroom() -> SCNGeometry {
        Props.cached("shroom") {
            let stem = Clay.one { $0.rod(V3(0, 0, 0), V3(0.03, 0.62, 0), 0.13, 0.09); $0.ring(V3(0.02, 0.5, 0), 0.1, 0.03, axis: V3(0, 1, 0), blend: 0.03) }
            let cap = Clay.one { $0.ball(V3(0.03, 0.62, 0), V3(0.44, 0.33, 0.44)); $0.box(V3(0, 0.2, 0), V3(1, 0.4, 1), round: 0.01, blend: 0.04, cut: true) }
            return Props.build(cell: 0.025, [(stem, Materials.painted(), { _, n, _ in rgb(0xf4e6cc) * (0.8 + 0.2 * n.y) }), (cap, Materials.painted(rough: 0.35), { p, n, _ in if n.y < -0.4 { return rgb(0xf0d8b8) }; return spots(p * 5.5, 6).d < 0.27 ? rgb(0xfff8ee) : rgb(0xe8343c) })])
        }
    }
    static func crystals(_ c: Int, seed: Int, glow: Double) -> SCNGeometry {
        Props.cached("crystal\(c)\(seed)") {
            var s = Slab()
            for i in 0..<7 {
                let f = Float(i), a = f * 2.4 + Float(seed), lean = V3(cos(a) * 0.35, 1, sin(a) * 0.35) * (i == 0 ? V3(0.2, 1, 0.2) : V3(1, 1, 1)), h: Float = i == 0 ? 1 : 0.4 + 0.45 * hash(SIMD3(i, seed, 2)), rad: Float = i == 0 ? 0.15 : 0.09 + 0.03 * hash(SIMD3(i, seed, 5))
                let q = simd_quatf(from: V3(0, 1, 0), to: normalize(lean)), o = V3(cos(a) * 0.16, 0, sin(a) * 0.16) * (i == 0 ? 0 : 1)
                for k in 0..<6 {
                    let a0 = Float(k) / 6 * 2 * .pi, a1 = Float(k + 1) / 6 * 2 * .pi
                    func P(_ a: Float, _ y: Float, _ r: Float) -> V3 { o + q.act(V3(cos(a) * r, y, sin(a) * r)) }
                    let (b0, b1, t0, t1, tip) = (P(a0, -0.1, rad * 0.8), P(a1, -0.1, rad * 0.8), P(a0, h * 0.72, rad), P(a1, h * 0.72, rad), P(a0, h, 0))
                    let n1 = normalize(cross(t0 - b0, b1 - b0)), n2 = normalize(cross(tip - t0, t1 - t0)), v = 0.75 + 0.35 * hash(SIMD3(i, k, 8))
                    let x = [s.add(b0, n1, rgb(c) * v * 0.6, .zero), s.add(t0, n1, rgb(c) * v, .zero), s.add(t1, n1, rgb(c) * v, .zero), s.add(b1, n1, rgb(c) * v * 0.6, .zero)]
                    s.quad(x[0], x[1], x[2], x[3])
                    let y = [s.add(t0, n2, blend(rgb(c), rgb(0xffffff), 0.35) * v, .zero), s.add(tip, n2, rgb(0xffffff), .zero), s.add(t1, n2, blend(rgb(c), rgb(0xffffff), 0.35) * v, .zero)]
                    s.idx += [y[0], y[1], y[2]]
                }
            }
            let m = Materials.pbr(PColor.white, rough: 0.12)
            m.emission.contents = PColor(rgb: c); m.emission.intensity = glow
            return s.geometry(m)
        }
    }
    private static func coral(_ k: Int, _ c: Int) -> SCNGeometry {
        Props.cached("coral\(k)") {
            let s = Clay.one { q in
                func grow(_ p: V3, _ d: V3, _ r: Float, _ len: Float, _ depth: Int, _ id: Int) {
                    let e = p + d * len
                    q.rod(p, e, r, r * 0.8, blend: 0.03)
                    guard depth > 0 else { q.ball(e, V3(repeating: r * 1.15), blend: 0.02); return }
                    for j in 0..<(depth == 3 ? 3 : 2) { let a = Float(j) * 2.2 + Float(id) * 1.3 + Float(k); grow(e, normalize(d + V3(cos(a), 0.25, sin(a) * 0.7) * 0.75), r * 0.76, len * 0.78, depth - 1, id * 3 + j) }
                }
                grow(V3(0, -0.1, 0), V3(0, 1, 0), 0.08, 0.32, 3, k + 1)
            }
            return Props.build(cell: 0.022, [(s, Materials.painted(rough: 0.55, rim: 0.7), { p, n, _ in blend(rgb(c) * 0.7, blend(rgb(c), rgb(0xffffff), 0.4), step(0.1, 1.1, p.y + noise(p * 40) * 0.2)) })])
        }
    }
    private static func brain(_ k: Int, _ c: Int) -> SCNGeometry {
        Props.cached("brain\(k)") {
            let s = Clay.one { q in for i in 0..<5 { let a = Float(i) * 1.26; q.rod(V3(0, 0, 0), V3(cos(a) * 0.35, 0.55 + 0.3 * hash(SIMD3(i, k, 1)), sin(a) * 0.3), 0.1, 0.17, blend: 0.05) }; for i in 0..<5 { let a = Float(i) * 1.26; q.ball(V3(cos(a) * 0.37, 0.72 + 0.3 * hash(SIMD3(i, k, 1)), sin(a) * 0.32), V3(0.1, 0.16, 0.1), blend: 0.02, cut: true) } }
            return Props.build(cell: 0.03, [(s, Materials.painted(rough: 0.6, rim: 0.6), { p, n, _ in blend(rgb(c) * 0.6, rgb(c) * 1.15, step(0, 0.8, p.y)) * (0.9 + 0.2 * noise(p * 30)) })])
        }
    }
    private static func kelp() -> SCNGeometry {
        Props.cached("kelp") {
            let g = Props.build(cell: 0.02, [(Clay.one { q in
                for i in 0..<3 { let x = Float(i - 1) * 0.14, h: Float = 0.75 + 0.2 * Float((i * 2) % 3); var p = V3(x, 0, Float(i % 2) * 0.1)
                    for k in 1...8 { let t = Float(k) / 8, n = V3(x + 0.05 * sin(t * 7 + Float(i)), t * h, p.z); q.rod(p, n, 0.018, 0.016, blend: 0.01); let sd: Float = k % 2 == 0 ? 1 : -1; q.ball(n + V3(0.055 * sd, 0.03, 0), V3(0.065, 0.026, 0.012), blend: 0.01, rot: simd_quatf(angle: 0.6 * sd, axis: V3(0, 0, 1))); p = n } }
            }, Materials.painted(rim: 0.6), { p, _, _ in blend(rgb(0x1c7a5a), rgb(0x8ae06a), p.y) })])
            g.materials.forEach { $0.shaderModifiers?[.geometry] = "_geometry.position.x += 0.07 * _geometry.position.y * _geometry.position.y * sin(scn_frame.time * 1.1 + _geometry.position.y * 3.0);" }
            return g
        }
    }
    private static func golfFlag() -> SCNGeometry {
        Props.cached("golfflag") {
            let pole = Clay.one { $0.rod(V3(0, -0.1, 0), V3(0, 1, 0), 0.015, 0.015) }, cloth = Clay.one { $0.box(V3(0.2, 0.86, 0), V3(0.19, 0.12, 0.012), round: 0.01) }
            return Props.build(cell: 0.014, [(pole, Materials.painted(rough: 0.3), { _, _, _ in rgb(0xffffff) }), (cloth, Materials.painted(), { _, _, _ in rgb(0xff4f6e) })])
        }
    }
    private static func porthole() -> SCNGeometry {
        Props.cached("porthole") {
            let frame = Clay.one { c in c.ring(V3(0, 0, 0), 0.92, 0.13); for i in 0..<8 { let a = Float(i) / 8 * 2 * .pi; c.ball(V3(cos(a) * 0.92, sin(a) * 0.92, 0.12), V3(0.055, 0.055, 0.04), blend: 0.01, tag: 1) } }
            let g = Props.build(cell: 0.035, [(frame, Materials.painted(rough: 0.35, metal: 0.7), { _, _, t in rgb(t == 1 ? 0xdfe8ff : 0x7f93c0) })])
            // the view outside
            var s = Slab(); let m = s.add(V3(0, 0, 0.01), V3(0, 0, 1), V3(1, 1, 1), SIMD2(0.5, 0.5))
            for i in 0...40 { let a = Float(i) / 40 * 2 * .pi; s.add(V3(cos(a) * 0.92, sin(a) * 0.92, 0.01), V3(0, 0, 1), V3(1, 1, 1), SIMD2(0.5 + cos(a) * 0.5, 0.5 - sin(a) * 0.5)); if i > 0 { s.idx += [m, UInt32(i), UInt32(i + 1)] } }
            return merge(g, s, { let m = Materials.pbr(PColor.black, rough: 0.05); m.emission.contents = GlowPicture.space(); m.emission.intensity = 1.1; return m }())
        }
    }
    private static func merge(_ g: SCNGeometry, _ s: Slab, _ m: SCNMaterial) -> SCNGeometry {
        // a flattened copy keeps both in one draw node
        let n = SCNNode(); n.addChildNode(SCNNode(geometry: g)); n.addChildNode(SCNNode(geometry: s.geometry(m)))
        return n.flattenedClone().geometry ?? g
    }
    private static func pipes() -> SCNGeometry {
        Props.cached("pipes") {
            Props.build(cell: 0.04, [(Clay.one { c in for (i, x) in [-0.5, 0, 0.5].enumerated() { let X = Float(x); c.rod(V3(X, -3, 0), V3(X, 3, 0), 0.13, 0.13, blend: 0, tag: i); for y in [-2, 0, 2] as [Float] { c.rod(V3(X, y - 0.07, 0), V3(X, y + 0.07, 0), 0.18, 0.18, blend: 0.01, tag: 3) } } }, Materials.painted(rough: 0.35, metal: 0.55), { _, _, t in rgb([0x5a78b0, 0xd07a4a, 0x4a9ab0, 0xb8c4e0][t]) })])
        }
    }
    private static func torch() -> SCNGeometry {
        Props.cached("torch") {
            let holder = Clay.one { $0.rod(V3(0, -0.55, -0.1), V3(0, 0.25, 0.05), 0.05, 0.1); $0.ring(V3(0, 0.25, 0.05), 0.11, 0.035, axis: V3(0, 1, 0.2), blend: 0.01, tag: 1); $0.box(V3(0, -0.4, -0.25), V3(0.14, 0.2, 0.1), round: 0.03, blend: 0.02, tag: 1) }
            let fire = Clay.one { $0.ball(V3(0, 0.42, 0.06), V3(0.13, 0.17, 0.13)); $0.rod(V3(0, 0.45, 0.06), V3(0.02, 0.85, 0.06), 0.1, 0.01, blend: 0.05) }
            let m = Materials.pbr(PColor.white, rough: 1); m.emission.contents = PColor(rgb: 0xff9a30); m.emission.intensity = 2.2
            m.shaderModifiers = [.geometry: "float k = max(0.0, _geometry.position.y - 0.4); _geometry.position.x += k * 0.28 * sin(scn_frame.time * 9.0 + _geometry.position.y * 9.0); _geometry.position.y += k * 0.2 * sin(scn_frame.time * 13.0);"]
            return Props.build(cell: 0.022, [(holder, Materials.painted(rough: 0.4, metal: 0.4), { _, _, t in rgb(t == 1 ? 0xe0a840 : 0x5a3a1c) }), (fire, m, { p, _, _ in blend(rgb(0xffe890), rgb(0xff6a20), step(0.4, 0.8, p.y)) })])
        }
    }
    private static func glyph(_ k: Int) -> SCNGeometry {
        Props.cached("glyph\(k)") {
            let s = Clay.one { c in
                c.box(V3(0, 0, 0), V3(0.95, 1.25, 0.07), round: 0.05, tag: 0)
                let z: Float = 0.1
                switch k {
                case 0: c.ring(V3(0, 0.35, z), 0.27, 0.07, blend: 0.01, tag: 1); c.rod(V3(0, 0.08, z), V3(0, -0.75, z), 0.075, 0.075, blend: 0.01, tag: 1); c.rod(V3(-0.4, -0.08, z), V3(0.4, -0.08, z), 0.075, 0.075, blend: 0.01, tag: 1) // ankh
                case 1: c.ball(V3(0, 0, z), V3(0.55, 0.26, 0.07), tag: 1); c.ball(V3(0, 0, z + 0.05), V3(0.17, 0.17, 0.06), blend: 0.005, tag: 2); c.rod(V3(-0.1, -0.22, z), V3(-0.18, -0.7, z), 0.06, 0.03, tag: 1); c.rod(V3(-0.62, 0.42, z), V3(0.62, 0.42, z), 0.06, 0.04, tag: 1) // eye
                case 2: for i in 0..<5 { let t = Float(i); c.box(V3(0, -0.7 + t * 0.26, z - 0.02), V3(0.72 - t * 0.14, 0.12, 0.05), round: 0.02, blend: 0.005, tag: 1) }; c.ball(V3(0, 0.82, z), V3(0.2, 0.2, 0.05), tag: 2) // pyramid and sun
                default: c.ball(V3(0, -0.1, z), V3(0.36, 0.5, 0.1), tag: 1); c.ball(V3(0, 0.48, z), V3(0.24, 0.18, 0.09), tag: 1); for i in -1...1 { for sd in [-1, 1] as [Float] { c.rod(V3(sd * 0.3, -0.1 + Float(i) * 0.25, z), V3(sd * 0.68, -0.05 + Float(i) * 0.38, z), 0.045, 0.03, tag: 1) } }; c.ball(V3(0, 0.88, z), V3(0.16, 0.16, 0.06), tag: 2) // scarab
                }
            }
            return Props.build(cell: 0.035, [(s, Materials.painted(rough: 0.6, metal: 0.15), { p, _, t in t == 0 ? rgb(0x9a6c3a) * (0.85 + 0.25 * noise(p * 9)) : rgb(t == 1 ? 0xe8b850 : 0x38c0c8) })])
        }
    }
    private static func poster(_ k: Int) -> SCNGeometry {
        Props.cached("poster\(k)") {
            let frame = Props.build(cell: 0.04, [(Clay.one { $0.box(V3(0, 0, 0), V3(1.35, 0.95, 0.07), round: 0.05); $0.box(V3(0, 0, 0.1), V3(1.22, 0.82, 0.08), round: 0.01, cut: true) }, Materials.painted(rough: 0.3, metal: 0.8), { _, _, _ in rgb(0xc8cfe0) })])
            var s = Slab(); let corners: [SIMD4<Float>] = [SIMD4(-1.24, -0.84, 0, 1), SIMD4(1.24, -0.84, 1, 1), SIMD4(1.24, 0.84, 1, 0), SIMD4(-1.24, 0.84, 0, 0)]
            let q: [UInt32] = corners.map { c in s.add(V3(c.x, c.y, 0.03), V3(0, 0, 1), V3(1, 1, 1), SIMD2(c.z, c.w)) }
            s.quad(q[0], q[1], q[2], q[3])
            let m = Materials.pbr(PColor.white, rough: 0.25); m.diffuse.contents = GlowPicture.poster(k); m.emission.contents = GlowPicture.poster(k); m.emission.intensity = 0.45
            return merge(frame, s, m)
        }
    }
    private static func lamp() -> SCNGeometry {
        Props.cached("lamp") {
            let m = Materials.pbr(PColor.white, rough: 0.5); m.emission.contents = PColor(rgb: 0xfff0c8); m.emission.intensity = 1.8
            return Props.build(cell: 0.03, [(Clay.one { $0.box(V3(0, 0.12, 0), V3(1.1, 0.07, 0.14), round: 0.03) }, Materials.painted(rough: 0.3, metal: 0.7), { _, _, _ in rgb(0x8a92ac) }), (Clay.one { $0.rod(V3(-0.95, 0, 0), V3(0.95, 0, 0), 0.06, 0.06) }, m, { _, _, _ in rgb(0xffffff) })])
        }
    }
}
extension WorldKey { var hashSeed: Int { WorldKey.allCases.firstIndex(of: self)! + 1 } }
