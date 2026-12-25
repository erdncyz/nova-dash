import Foundation
import NovaCore
import SceneKit
import simd

/// Vertices with texture coordinates, for course geometry.
struct Slab {
    var pos: [V3] = [], nrm: [V3] = [], col: [V3] = [], uv: [SIMD2<Float>] = [], idx: [UInt32] = []
    var isEmpty: Bool { idx.isEmpty }

    @discardableResult
    mutating func add(_ p: V3, _ n: V3, _ c: V3, _ t: SIMD2<Float>) -> UInt32 { pos.append(p); nrm.append(n); col.append(c); uv.append(t); return UInt32(pos.count - 1) }
    mutating func quad(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32) { idx += [a, b, c, a, c, d] }

    func geometry(_ m: SCNMaterial) -> SCNGeometry {
        let g = SCNGeometry(sources: [ModelFile.source(pos, .vertex, 3), ModelFile.source(nrm, .normal, 3), ModelFile.source(col.map(linear), .color, 3), ModelFile.source(uv, .texcoord, 2)], elements: [ModelFile.element(idx)])
        g.materials = [m]
        return g
    }
}

/// Builds the solid parts of a course. One unit is one tile, y points up, racers run at z = 0.
struct Ground {
    static let front: Float = 0.62, back: Float = -2.3, bevel: Float = 0.17
    let def: LevelDef
    private var L: Level { def.level }
    private var th: Theme { def.theme }
    private var w: WorldKey { def.world }

    private func solid(_ x: Int, _ y: Int) -> Bool { L.tile(x, y).isSolid }
    private var lumpy: Float { switch w { case .station, .metro, .candy: 0; case .pyramid: 0.02; default: 0.07 } }

    /// Distance from a point (tile units, y down) to the nearest open tile, looking up to `reach` tiles away.
    private func depth(_ x: Float, _ y: Float, reach: Int = 1) -> Float {
        let tx = Int(x.rounded(.down)), ty = Int(y.rounded(.down))
        var best = Float(reach)
        for j in -reach...reach { for i in -reach...reach where !solid(tx + i, ty + j) {
            let cx = Float(tx + i), cy = Float(ty + j)
            let dx = max(cx - x, 0, x - cx - 1), dy = max(cy - y, 0, y - cy - 1)
            best = min(best, hypot(dx, dy))
        } }
        return best
    }
    private func surface(_ x: Float, _ y: Float) -> Float {
        // relief fades out one tile inside, where the plain quads begin
        let R = Self.bevel, far = depth(x, y), d = min(far, R), e = R - d
        let round = (max(0, R * R - e * e)).squareRoot() - R
        return Self.front + round + (lumpy > 0 ? (noise(V3(x * 1.1, y * 1.1, 3)) - 0.5) * lumpy * 2 * min(1, d / R) * step(1, 0.6, far) : 0)
    }

    /// Rock, brick, chocolate…: the body of the course between two columns.
    func body(_ xs: Range<Int>, rows: Range<Int>) -> Slab {
        var s = Slab()
        let k: Float = w == .metro ? 1.35 : w == .station ? 1.15 : 1, light = rgb(th.tileFace) * k, deep = rgb(th.tileDeep) * k, side = rgb(th.side), fine: [Float] = [0, 0.045, 0.11, 0.17, 0.5, 0.83, 0.89, 0.955, 1]
        func tint(_ x: Float, _ y: Float) -> V3 { blend(light, deep, step(0.35, 2.0, depth(x, y, reach: 2)) * 0.62) * 1.5 }
        for ty in rows { for tx in xs where L.tile(tx, ty).isSolid {
            var near = false
            for j in -1...1 { for i in -1...1 where !solid(tx + i, ty + j) { near = true } }
            let g = near ? fine : [0, 1], n = g.count, X = Float(tx), Y = Float(ty)
            let o = UInt32(s.pos.count)
            for v in g { for u in g {
                // stay inside this tile when looking up neighbours
                let x = X + u, y = Y + v, sx = X + min(max(u, 0.0005), 0.9995), sy = Y + min(max(v, 0.0005), 0.9995), e: Float = 0.012
                let z = surface(sx, sy)
                var nx = surface(sx - e, sy) - surface(sx + e, sy), ny = surface(sx, sy + e) - surface(sx, sy - e)
                if near { let k = depth(sx, sy); if k < 0.004 { nx *= 3; ny *= 3 } }
                s.add(V3(x, -y, z), normalize(V3(nx, ny, 2 * e)), tint(sx, sy), SIMD2(x, y) / SurfaceArt.span)
            } }
            for v in 0..<n - 1 { for u in 0..<n - 1 {
                let a = o + UInt32(v * n + u), b = a + 1, c = a + UInt32(n), d = c + 1
                s.idx += [a, c, d, a, d, b]
            } }
            // walls towards the back
            func wall(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ nn: V3, _ dark: Float) {
                let zs: [Float] = [Self.front - Self.bevel, -0.2, -1.2, Self.back]
                let o = UInt32(s.pos.count)
                for (i, z) in zs.enumerated() { for p in [a, b] {
                    let c = side * (1.15 - 0.2 * Float(i)) * dark
                    s.add(V3(p.x, -p.y, z), nn, c, abs(nn.x) > 0.5 ? SIMD2(z, p.y) / SurfaceArt.span : SIMD2(p.x, z) / SurfaceArt.span)
                } }
                for i in 0..<UInt32(zs.count - 1) { s.quad(o + i * 2, o + i * 2 + 2, o + i * 2 + 3, o + i * 2 + 1) }
            }
            if !solid(tx, ty - 1) { wall(SIMD2(X + 1, Y), SIMD2(X, Y), V3(0, 1, 0), 1) }
            if !solid(tx, ty + 1) { wall(SIMD2(X, Y + 1), SIMD2(X + 1, Y + 1), V3(0, -1, 0), 0.8) }
            if !solid(tx - 1, ty) { wall(SIMD2(X, Y), SIMD2(X, Y + 1), V3(-1, 0, 0), 0.95) }
            if !solid(tx + 1, ty) { wall(SIMD2(X + 1, Y + 1), SIMD2(X + 1, Y), V3(1, 0, 0), 0.95) }
        } }
        return s
    }

    // MARK: Caps

    /// How far the covering hangs over the front edge at x, and how thick it is.
    private func drip(_ x: Float, slow: Bool) -> Float {
        let n = noise(V3(x * 2.3, 7, 1)), f = noise(V3(x * 7, 3, 9))
        if slow { return 0.24 + 0.34 * step(0.45, 0.8, n) }
        switch w {
        case .candy: let k = sin(x * 5.1 + 3 * n); return 0.2 + 0.36 * max(0, k) * n + 0.05 * f
        case .ice: return 0.16 + 0.26 * n + 0.05 * f
        case .forest: return 0.17 + 0.2 * abs((x * 3.7 + n).truncatingRemainder(dividingBy: 1) - 0.5) * 2 * (0.4 + n)
        case .golf: return 0.17 + 0.09 * abs((x * 5.2).truncatingRemainder(dividingBy: 1) - 0.5) * 2
        case .sea: return 0.15 + 0.16 * n
        case .volcano, .core, .space: return 0.1 + 0.1 * n
        case .station, .metro, .pyramid: return 0.13
        }
    }

    /// The covering of every walkable stretch: grass, icing, snow, metal plates. `slow` picks caramel, sand or mud.
    func caps(_ xs: Range<Int>, rows: Range<Int>, slow: Bool) -> Slab {
        var s = Slab()
        let hard = w == .station || w == .metro || w == .pyramid, puff: Float = hard ? 0.03 : 0.07
        let base = rgb(slow ? th.slow : capColor)
        func covered(_ x: Int, _ y: Int) -> Bool { let t = L.tile(x, y); return (slow ? t == .slow : t == .solid) && !solid(x, y - 1) && L.tile(x, y - 1) != .lava }
        for ty in rows {
            var tx = xs.lowerBound
            while tx < xs.upperBound {
                guard covered(tx, ty) else { tx += 1; continue }
                let x0 = tx
                while tx < xs.upperBound, covered(tx, ty) { tx += 1 }
                let openL = !solid(x0 - 1, ty) , openR = !solid(tx, ty)
                // cross-sections along x; the last ones fold over an open end
                var cuts: [(x: Float, fold: Float, nx: Float)] = []
                if openL { cuts += [(Float(x0) - 0.055, 1, -1), (Float(x0) - 0.045, 0.45, -0.9), (Float(x0) - 0.01, 0.1, -0.4)] }
                let n = (tx - x0) * 9
                for i in 0...n { cuts.append((Float(x0) + Float(i) / 9, 0, 0)) }
                if openR { cuts += [(Float(tx) + 0.01, 0.1, 0.4), (Float(tx) + 0.045, 0.45, 0.9), (Float(tx) + 0.055, 1, 1)] }
                let Y = -Float(ty), o = UInt32(s.pos.count)
                let F = Self.front
                for c in cuts {
                    let hang = drip(c.x, slow: slow), f = c.fold
                    // z, y, normal z, normal y, brightness
                    let prof: [(Float, Float, Float, Float, Float)] = [
                        (Self.back, 0, 0, 1, 0.8), (-0.9, 0, 0, 1, 0.95), (F - 0.16, 0, 0, 1, 1.04), (F - 0.05, -0.012, 0.35, 0.94, 1.12), (F + 0.025, -0.05, 0.85, 0.5, 1.14),
                        (F + puff, -0.11, 1, 0.05, 1.04), (F + puff * 0.95, -hang * 0.75, 1, -0.05, 0.98), (F + puff * 0.55, -hang * 0.94, 0.75, -0.65, 0.88), (F - 0.03, -hang, 0.1, -1, 0.7),
                    ]
                    for p in prof {
                        let y = p.1 + (-hang - p.1) * f, n = normalize(V3(c.nx * 1.4, p.3 * (1 - f * 0.9), p.2 + 0.001))
                        let shade = p.4 * (0.95 + 0.1 * noise(V3(c.x * 1.7, 0, p.0 * 1.7)))
                        s.add(V3(c.x, Y + y + 0.03, p.0 - (f > 0 ? f * 0.03 : 0)), n, base * shade, SIMD2(c.x, p.0 < F ? p.0 : F - p.1) / SurfaceArt.span)
                    }
                }
                let m = 9
                for i in 0..<cuts.count - 1 { for j in 0..<m - 1 {
                    let a = o + UInt32(i * m + j)
                    s.quad(a, a + 1, a + 1 + UInt32(m), a + UInt32(m))
                } }
            }
        }
        return s
    }
    private var capColor: Int {
        switch w {
        case .station: 0x6f86b4
        case .metro: 0x9aa3c0
        case .pyramid: 0xe0b468
        case .ice: 0xf4fbff
        case .candy: 0xffb0da
        case .forest: 0x5fd04e
        case .golf: 0x74dc4c
        case .sea: 0xf0cf96
        case .volcano: 0x9a7468
        case .core: 0x9a78a8
        case .space: 0xaab4d6
        }
    }
    /// Thin glowing line along the front edge of man-made floors.
    func neon(_ xs: Range<Int>, rows: Range<Int>) -> Slab {
        var s = Slab()
        for ty in rows { for tx in xs where L.tile(tx, ty) == .solid && !solid(tx, ty - 1) && L.tile(tx, ty - 1) != .lava {
            let X = Float(tx), Y = -Float(ty) - 0.075, z = Self.front + 0.042, n = V3(0, 0, 1), c = rgb(th.edge)
            let a = s.add(V3(X, Y - 0.022, z), n, c, .zero), b = s.add(V3(X + 1, Y - 0.022, z), n, c, .zero), d = s.add(V3(X + 1, Y + 0.022, z), n, c, .zero), e = s.add(V3(X, Y + 0.022, z), n, c, .zero)
            s.quad(a, b, d, e)
        } }
        return s
    }

    // MARK: Liquids

    /// Pools of plasma, syrup, lava…: a wavy top and a glowing front.
    func liquid(_ xs: Range<Int>, rows: Range<Int>) -> Slab {
        var s = Slab()
        for ty in rows { for tx in xs where L.tile(tx, ty) == .lava {
            let top = L.tile(tx, ty - 1) != .lava, X = Float(tx), Y = -Float(ty), n = 6, F = Self.front - 0.1, o = UInt32(s.pos.count)
            for i in 0...n { for j in 0...1 { // front
                let x = X + Float(i) / Float(n), y = Y - Float(j)
                s.add(V3(x, y, F), V3(0, 0, 1), V3(top && j == 0 ? 1 : 0, 0, 0), SIMD2(x, top ? Float(j) : 1))
            } }
            for i in 0..<UInt32(n) { s.quad(o + i * 2, o + i * 2 + 1, o + i * 2 + 3, o + i * 2 + 2) }
            guard top else { continue }
            let q = UInt32(s.pos.count), m = 6
            for j in 0...m { for i in 0...n {
                let x = X + Float(i) / Float(n), z = F + (Self.back - F) * Float(j) / Float(m)
                s.add(V3(x, Y, z), V3(0, 1, 0), V3(1, 0, 0), SIMD2(x, -z))
            } }
            for j in 0..<m { for i in 0..<n {
                let a = q + UInt32(j * (n + 1) + i), w = UInt32(n + 1)
                s.quad(a, a + 1, a + w + 1, a + w)
            } }
        } }
        return s
    }
    static func liquidMaterial(_ def: LevelDef) -> SCNMaterial {
        let th = def.theme, m = SCNMaterial(), calm = def.world == .golf || def.world == .ice
        m.lightingModel = .physicallyBased
        m.roughness.contents = 0.12; m.metalness.contents = 0.0
        m.isDoubleSided = true
        m.shaderModifiers = [.geometry: """
        float2 w = _geometry.position.xz;
        float a = _geometry.color.r;
        _geometry.position.y += a * (-0.13 + 0.05 * sin(w.x * 3.1 + scn_frame.time * 2.1 + w.y) + 0.035 * sin(w.x * 5.7 - scn_frame.time * 1.6 + w.y * 2.3));
        if (_geometry.normal.y > 0.5) { _geometry.normal = normalize(float3(-0.17 * cos(w.x * 3.1 + scn_frame.time * 2.1 + w.y), 1.0, -0.15 * cos(w.x * 5.7 - scn_frame.time * 1.6 + w.y * 2.3))); }
        """, .surface: """
        #pragma arguments
        float3 deepColor;
        float3 hotColor;
        float glowPower;
        #pragma body
        float2 p = _surface.diffuseTexcoord * float2(1.6, 1.6);
        float t = scn_frame.time * 0.35;
        float v = 0.0;
        for (int i = 0; i < 3; i++) {
            float k = float(i);
            p += float2(sin(p.y * 1.9 + t * 1.3 + k), cos(p.x * 1.6 - t + k * 2.1)) * 0.45;
            v += abs(sin(p.x + p.y * 0.7 + k)) / 3.0;
        }
        float hot = pow(1.0 - v, 2.0) * 1.5 + _surface.diffuse.r * 0.18;
        float3 c = mix(deepColor, hotColor, saturate(hot));
        _surface.diffuse = float4(c, 1.0);
        _surface.emission.rgb = c * glowPower * (0.55 + hot);
        """]
        m.setValue(NSValue(scnVector3: SCNVector3(linear(rgb(th.hazard)))), forKey: "deepColor")
        m.setValue(NSValue(scnVector3: SCNVector3(linear(rgb(th.hazardTop)))), forKey: "hotColor")
        m.setValue(NSNumber(value: Float(calm ? 0.12 : 0.8)), forKey: "glowPower")
        return m
    }
}
