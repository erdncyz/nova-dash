import Foundation
import simd

public typealias V3 = SIMD3<Float>

/// One building block of a sculpted model: a smooth solid that belongs to a bone.
struct Prim {
    enum Shape {
        /// Capsule with two different radii.
        case cone(a: V3, b: V3, ra: Float, rb: Float)
        case ellipsoid(r: V3)
        case torus(R: Float, r: Float)
        case box(half: V3, round: Float)
    }
    var shape: Shape
    /// Local frame (cones use it only for flattening around their first point).
    var center = V3.zero, rot = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), scale = V3(1, 1, 1)
    var bone: Int
    /// Width of the soft blend with everything before it.
    var blend: Float
    var tag: Int
    var cut = false

    func distance(_ p: V3) -> Float {
        let q = rot.inverse.act(p - center) / scale, k = min(scale.x, min(scale.y, scale.z))
        switch shape {
        case let .cone(a, b, ra, rb): return Prim.cone(q, a, b, ra, rb) * k
        case let .ellipsoid(r):
            let k0 = length(q / r), k1 = length(q / (r * r))
            return k1 < 1e-6 ? -min(r.x, min(r.y, r.z)) * k : k0 * (k0 - 1) / k1 * k
        case let .torus(R, r): return (length(SIMD2(length(SIMD2(q.x, q.z)) - R, q.y)) - r) * k
        case let .box(h, round):
            let d = abs(q) - h + round
            return (length(max(d, V3(0, 0, 0))) + min(max(d.x, max(d.y, d.z)), 0) - round) * k
        }
    }

    private static func cone(_ p: V3, _ a: V3, _ b: V3, _ r1: Float, _ r2: Float) -> Float {
        let ba = b - a, l2 = dot(ba, ba)
        if l2 < 1e-9 { return length(p - a) - max(r1, r2) }
        let rr = r1 - r2, a2 = l2 - rr * rr, il2 = 1 / l2
        if a2 <= 0 { return min(length(p - a) - r1, length(p - b) - r2) }
        let pa = p - a, y = dot(pa, ba), z = y - l2, xv = pa * l2 - ba * y, x2 = dot(xv, xv)
        let y2 = y * y * l2, z2 = z * z * l2, k = (rr > 0 ? 1 : rr < 0 ? -1 : 0) * rr * rr * x2
        if (z > 0 ? 1 : z < 0 ? -1 : 0) * a2 * z2 > k { return (x2 + z2).squareRoot() * il2 - r2 }
        if (y > 0 ? 1 : y < 0 ? -1 : 0) * a2 * y2 < k { return (x2 + y2).squareRoot() * il2 - r1 }
        return ((x2 * a2 * il2).squareRoot() + y * rr) * il2 - r1
    }
}

/// A group of blocks melted into one surface.
struct Solid {
    var prims: [Prim] = []

    func distance(_ p: V3) -> Float {
        var d: Float = 1e3
        for q in prims {
            let e = q.distance(p)
            if q.cut { d = -Solid.smin(-d, e, q.blend) } else { d = Solid.smin(d, e, q.blend) }
        }
        return d
    }
    private static func smin(_ a: Float, _ b: Float, _ k: Float) -> Float {
        if k <= 0 { return min(a, b) }
        let h = max(k - abs(a - b), 0) / k
        return min(a, b) - h * h * h * k / 6
    }
    func gradient(_ p: V3, _ e: Float = 0.002) -> V3 {
        // tetrahedron differences
        let a = V3(1, -1, -1), b = V3(-1, -1, 1), c = V3(-1, 1, -1), d = V3(1, 1, 1)
        let g = a * distance(p + a * e) + b * distance(p + b * e) + c * distance(p + c * e) + d * distance(p + d * e)
        return length(g) > 1e-9 ? normalize(g) : V3(0, 1, 0)
    }
    /// Moves a point onto the surface.
    func snap(_ p: V3, lift: Float = 0) -> V3 {
        var q = p
        for _ in 0..<10 { q -= gradient(q) * (distance(q) - lift) }
        return q
    }
    var bounds: (V3, V3) {
        var lo = V3(repeating: 9), hi = V3(repeating: -9)
        for q in prims where !q.cut {
            func grow(_ c: V3, _ r: Float) { lo = min(lo, c - r); hi = max(hi, c + r) }
            let m = q.scale.max()
            switch q.shape {
            case let .cone(a, b, ra, rb): grow(q.center + q.rot.act(a * q.scale), ra * m); grow(q.center + q.rot.act(b * q.scale), rb * m)
            case let .ellipsoid(r): grow(q.center, r.max() * m)
            case let .torus(R, r): grow(q.center, (R + r) * m)
            case let .box(h, _): grow(q.center, length(h) * m)
            }
        }
        return (lo - 0.03, hi + 0.03)
    }
}

/// Raw triangles with colours and bone weights.
struct MeshData {
    var pos: [V3] = [], nrm: [V3] = [], col: [V3] = []
    var bones: [SIMD4<UInt8>] = [], weights: [SIMD4<Float>] = []
    var idx: [UInt32] = []

    mutating func append(_ m: MeshData) {
        let o = UInt32(pos.count)
        pos += m.pos; nrm += m.nrm; col += m.col; bones += m.bones; weights += m.weights
        idx += m.idx.map { $0 + o }
    }
}

enum Mesher {
    /// Turns a solid into an even, smooth mesh (surface nets, then snapped onto the exact surface).
    static func mesh(_ s: Solid, cell h: Float, paint: (V3, V3, Int) -> V3) -> MeshData {
        var out = MeshData()
        guard !s.prims.isEmpty else { return out }
        let (lo, hi) = s.bounds
        let n = SIMD3<Int>(Int(((hi.x - lo.x) / h).rounded(.up)) + 1, Int(((hi.y - lo.y) / h).rounded(.up)) + 1, Int(((hi.z - lo.z) / h).rounded(.up)) + 1)
        func id(_ x: Int, _ y: Int, _ z: Int) -> Int { (z * n.y + y) * n.x + x }
        var f = [Float](repeating: 0, count: n.x * n.y * n.z)
        f.withUnsafeMutableBufferPointer { buf in
            nonisolated(unsafe) let b = buf
            DispatchQueue.concurrentPerform(iterations: n.z) { z in
                for y in 0..<n.y { for x in 0..<n.x { b[id(x, y, z)] = s.distance(lo + V3(Float(x), Float(y), Float(z)) * h) } }
            }
        }
        var vert = [Int32](repeating: -1, count: f.count)
        for z in 0..<n.z - 1 { for y in 0..<n.y - 1 { for x in 0..<n.x - 1 {
            var mask = 0, sum = V3.zero, cnt: Float = 0
            var v = [Float](repeating: 0, count: 8)
            for i in 0..<8 { v[i] = f[id(x + (i & 1), y + (i >> 1 & 1), z + (i >> 2))]; if v[i] < 0 { mask |= 1 << i } }
            if mask == 0 || mask == 255 { continue }
            for i in 0..<8 { for b in [1, 2, 4] where i & b == 0 {
                let j = i | b
                if (v[i] < 0) == (v[j] < 0) { continue }
                let t = v[i] / (v[i] - v[j])
                var p = V3(Float(i & 1), Float(i >> 1 & 1), Float(i >> 2))
                p[b == 1 ? 0 : b == 2 ? 1 : 2] = t
                sum += p; cnt += 1
            } }
            vert[id(x, y, z)] = Int32(out.pos.count)
            out.pos.append(lo + (V3(Float(x), Float(y), Float(z)) + sum / cnt) * h)
        } } }
        // one quad per grid edge that crosses the surface
        for z in 1..<n.z - 1 { for y in 1..<n.y - 1 { for x in 1..<n.x - 1 {
            let a = f[id(x, y, z)] < 0
            for axis in 0..<3 {
                let b = f[id(x + (axis == 0 ? 1 : 0), y + (axis == 1 ? 1 : 0), z + (axis == 2 ? 1 : 0))] < 0
                if a == b { continue }
                let q: [Int32]
                switch axis {
                case 0: q = [vert[id(x, y - 1, z - 1)], vert[id(x, y, z - 1)], vert[id(x, y, z)], vert[id(x, y - 1, z)]]
                case 1: q = [vert[id(x - 1, y, z - 1)], vert[id(x - 1, y, z)], vert[id(x, y, z)], vert[id(x, y, z - 1)]]
                default: q = [vert[id(x - 1, y - 1, z)], vert[id(x, y - 1, z)], vert[id(x, y, z)], vert[id(x - 1, y, z)]]
                }
                guard !q.contains(-1) else { continue }
                let u = q.map { UInt32($0) }
                out.idx += a ? [u[0], u[1], u[2], u[0], u[2], u[3]] : [u[0], u[2], u[1], u[0], u[3], u[2]]
            }
        } } }
        let count = out.pos.count
        out.nrm = .init(repeating: .zero, count: count); out.col = out.nrm
        out.bones = .init(repeating: .zero, count: count); out.weights = .init(repeating: .zero, count: count)
        let base = out.pos
        var P = base, N = out.nrm, C = out.col, B = out.bones, W = out.weights
        P.withUnsafeMutableBufferPointer { pp in N.withUnsafeMutableBufferPointer { nn in C.withUnsafeMutableBufferPointer { cc in B.withUnsafeMutableBufferPointer { bb in W.withUnsafeMutableBufferPointer { ww in
            nonisolated(unsafe) let (p, n, c, b, w, fn) = (pp, nn, cc, bb, ww, paint)
            DispatchQueue.concurrentPerform(iterations: (count + 255) / 256) { k in
                for i in k * 256..<min(count, k * 256 + 256) {
                    var q = base[i]
                    for _ in 0..<2 { let d = s.distance(q); q -= s.gradient(q) * max(-h, min(h, d)) }
                    p[i] = q; n[i] = s.gradient(q, 0.004)
                    let (bi, bw, tag) = skin(s, q)
                    b[i] = bi; w[i] = bw; c[i] = fn(q, n[i], tag)
                }
            }
        } } } } }
        out.pos = P; out.nrm = N; out.col = C; out.bones = B; out.weights = W
        return out
    }

    /// Bone weights from the distance to each bone's blocks, plus the tag of the closest block.
    static func skin(_ s: Solid, _ p: V3) -> (SIMD4<UInt8>, SIMD4<Float>, Int) {
        var best: [Int: Float] = [:], near = Float.infinity, tag = 0
        for q in s.prims where !q.cut {
            let d = q.distance(p)
            if d < near { near = d; tag = q.tag }
            if d < best[q.bone] ?? .infinity { best[q.bone] = d }
        }
        let top = best.map { ($0.key, exp(-($0.value - near) / 0.022)) }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }.prefix(4)
        let sum = top.reduce(0) { $0 + $1.1 }
        var b = SIMD4<UInt8>(), w = SIMD4<Float>()
        for (i, t) in top.enumerated() { b[i] = UInt8(t.0); w[i] = t.1 / sum }
        return (b, w, tag)
    }

    /// Thin tube through points: whiskers, mouths, tongues.
    static func tube(_ pts: [V3], _ r: [Float], bone: Int, color: V3, sides: Int = 6) -> MeshData {
        var m = MeshData()
        for i in pts.indices {
            let d = normalize(pts[min(i + 1, pts.count - 1)] - pts[max(i - 1, 0)])
            let u = normalize(cross(d, abs(d.y) < 0.9 ? V3(0, 1, 0) : V3(1, 0, 0))), v = cross(d, u)
            for s in 0..<sides {
                let a = Float(s) / Float(sides) * 2 * .pi, n = u * cos(a) + v * sin(a)
                m.pos.append(pts[i] + n * r[i]); m.nrm.append(n); m.col.append(color)
                m.bones.append(.init(UInt8(bone), 0, 0, 0)); m.weights.append(.init(1, 0, 0, 0))
                if i > 0 {
                    let a0 = UInt32((i - 1) * sides + s), a1 = UInt32((i - 1) * sides + (s + 1) % sides), n = UInt32(sides)
                    m.idx += [a0, a1, a1 + n, a0, a1 + n, a0 + n]
                }
            }
        }
        return m
    }
}

// MARK: Colour and noise

public func rgb(_ hex: Int) -> V3 { V3(Float(hex >> 16 & 255), Float(hex >> 8 & 255), Float(hex & 255)) / 255 }
func blend(_ a: V3, _ b: V3, _ t: Float) -> V3 { a + (b - a) * min(1, max(0, t)) }
func step(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
func hash(_ p: SIMD3<Int>, _ k: Int = 0) -> Float {
    var h = UInt32(truncatingIfNeeded: p.x &* 374_761_393 &+ p.y &* 668_265_263 &+ p.z &* 1_274_126_177 &+ k &* 974_634_777)
    h = (h ^ (h >> 13)) &* 1_274_126_177
    return Float((h ^ (h >> 16)) & 0xffffff) / 16_777_215
}
/// Smooth value noise, 0...1.
func noise(_ p: V3) -> Float {
    let f = p.rounded(.down), i = SIMD3<Int>(Int(f.x), Int(f.y), Int(f.z)), t = p - f, u = t * t * (3 - 2 * t)
    var out: Float = 0
    for k in 0..<8 {
        let o = SIMD3<Int>(k & 1, k >> 1 & 1, k >> 2)
        out += hash(i &+ o) * (o.x == 1 ? u.x : 1 - u.x) * (o.y == 1 ? u.y : 1 - u.y) * (o.z == 1 ? u.z : 1 - u.z)
    }
    return out
}
/// Distance to the nearest random spot centre, and that spot's own random number.
func spots(_ p: V3, _ seed: Int = 0) -> (d: Float, r: Float) {
    let f = p.rounded(.down), i = SIMD3<Int>(Int(f.x), Int(f.y), Int(f.z))
    var best: Float = 9, rr: Float = 0
    for x in -1...1 { for y in -1...1 { for z in -1...1 {
        let c = i &+ SIMD3(x, y, z), o = V3(hash(c, seed + 1), hash(c, seed + 2), hash(c, seed + 3)) * 0.7 + 0.15
        let d = length(f + V3(Float(x), Float(y), Float(z)) + o - p)
        if d < best { best = d; rr = hash(c, seed + 4) }
    } } }
    return (best, rr)
}
