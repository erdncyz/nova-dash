import Foundation
import NovaCore
import simd

/// Which surface a part gets.
public enum Finish: Int, CaseIterable, Sendable { case fur, skin, gloss, metal, cloth }

public struct Joint: Sendable { public var name: String, parent: Int, at: V3 }
public struct Eye: Sendable {
    public var at: V3, radius: Float
    /// Outward turn, radians (sign follows the side).
    public var yaw: Float
    public var iris: Int, slit: Bool, lid: Int, lidOpen: Float
}

/// Blueprint of one animal: skeleton, smooth solids per finish, colours and eyes.
/// Animals look along +x, y is up, feet at y = 0; about 1.1 units tall.
final class Sculpt {
    var joints: [Joint] = []
    var solids: [Finish: Solid] = [:]
    var extra: [(Finish, MeshData)] = []
    var eyes: [Eye] = []
    /// Colour of a surface point: position, normal, part tag.
    var paint: [Finish: (V3, V3, Int) -> V3] = [:]
    var headTop = V3(0, 1, 0)

    @discardableResult
    func joint(_ name: String, _ parent: String?, _ x: Float, _ y: Float, _ z: Float = 0) -> Int {
        joints.append(Joint(name: name, parent: parent.map(bone) ?? -1, at: V3(x, y, z)))
        return joints.count - 1
    }
    func bone(_ n: String) -> Int {
        guard let i = joints.firstIndex(where: { $0.name == n }) else { fatalError("no bone \(n)") }
        return i
    }
    func at(_ n: String) -> V3 { joints[bone(n)].at }

    func add(_ f: Finish, _ p: Prim) { solids[f, default: Solid()].prims.append(p) }
    func cone(_ f: Finish = .fur, _ b: String, _ p: V3, _ q: V3, _ r1: Float, _ r2: Float, blend: Float = 0.05, tag: Int = 0, cut: Bool = false) {
        add(f, Prim(shape: .cone(a: p, b: q, ra: r1, rb: r2), bone: bone(b), blend: blend, tag: tag, cut: cut))
    }
    /// Cone squeezed along its own local z after turning.
    func blade(_ f: Finish = .fur, _ b: String, _ base: V3, _ tip: V3, _ r1: Float, _ r2: Float, flat: Float, facing: V3, blend: Float = 0.03, tag: Int = 0, cut: Bool = false) {
        let y = normalize(tip - base), z = normalize(facing - y * dot(facing, y)), x = cross(y, z)
        let rot = simd_quatf(simd_float3x3(x, y, z))
        add(f, Prim(shape: .cone(a: .init(0, 0, 0), b: V3(0, length(tip - base), 0), ra: r1, rb: r2), center: base, rot: rot, scale: V3(1, 1, flat), bone: bone(b), blend: blend, tag: tag, cut: cut))
    }
    func ball(_ f: Finish = .fur, _ b: String, _ c: V3, _ r: V3, blend: Float = 0.05, tag: Int = 0, rot: simd_quatf = .init(ix: 0, iy: 0, iz: 0, r: 1), cut: Bool = false) {
        add(f, Prim(shape: .ellipsoid(r: r), center: c, rot: rot, bone: bone(b), blend: blend, tag: tag, cut: cut))
    }
    func ring(_ f: Finish, _ b: String, _ c: V3, _ R: Float, _ r: Float, axis: V3, squash: Float = 1, tag: Int = 0) {
        add(f, Prim(shape: .torus(R: R, r: r), center: c, rot: simd_quatf(from: V3(0, 1, 0), to: normalize(axis)), scale: V3(1, squash, 1), bone: bone(b), blend: 0, tag: tag))
    }
    func box(_ f: Finish, _ b: String, _ c: V3, _ half: V3, round: Float, rot: simd_quatf = .init(ix: 0, iy: 0, iz: 0, r: 1), tag: Int = 0, blend: Float = 0) {
        add(f, Prim(shape: .box(half: half, round: round), center: c, rot: rot, bone: bone(b), blend: blend, tag: tag))
    }
    /// Runs once per side: z sign and bone suffix.
    func both(_ body: (Float, String) -> Void) { body(1, "L"); body(-1, "R") }

    /// A line drawn on the fur, e.g. a mouth.
    func line(_ b: String, _ pts: [V3], _ r: Float, _ color: Int, lift: Float = 0.001) {
        let fur = solids[.fur]!
        var fine: [V3] = []
        for i in 0..<pts.count - 1 { for k in 0..<5 { fine.append(fur.snap(simd_mix(pts[i], pts[i + 1], V3(repeating: Float(k) / 5)), lift: lift)) } }
        fine.append(fur.snap(pts.last!, lift: lift))
        let n = Float(fine.count - 1)
        extra.append((.gloss, Mesher.tube(fine, fine.indices.map { r * (0.35 + 0.65 * sin(.pi * (0.12 + 0.76 * Float($0) / n))) }, bone: bone(b), color: rgb(color))))
    }
    func whiskers(_ c: V3, _ color: Int, length L: Float = 0.24, spread: Float = 0.05) {
        both { s, _ in
            for i in 0..<3 {
                let k = Float(i) - 1, a = V3(c.x, c.y + k * 0.022, c.z * s), dir = normalize(V3(-0.12, k * 0.28 + 0.05, s))
                let pts = (0...6).map { t -> V3 in let u = Float(t) / 6; return a + dir * L * u + V3(-0.03, -spread, 0) * u * u }
                extra.append((.gloss, Mesher.tube(pts, (0...6).map { 0.0042 * (1 - Float($0) / 7) + 0.0008 }, bone: bone("head"), color: rgb(color), sides: 5)))
            }
        }
    }

    /// Bakes everything into one mesh per finish.
    func bake(cell: Float) -> [Finish: MeshData] {
        var out: [Finish: MeshData] = [:]
        for (f, s) in solids {
            let p = paint[f] ?? { _, _, _ in V3(0.8, 0.8, 0.8) }
            out[f] = Mesher.mesh(s, cell: f == .fur ? cell : cell * 0.75, paint: p)
        }
        for (f, m) in extra { out[f, default: MeshData()].append(m) }
        return out
    }
}
