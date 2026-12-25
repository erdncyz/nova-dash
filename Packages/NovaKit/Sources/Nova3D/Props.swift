import Foundation
import NovaCore
import SceneKit
import simd

/// Small sculpted objects.
public enum Props {
    nonisolated(unsafe) private static var store: [String: SCNGeometry] = [:]
    private static let lock = NSLock()
    static func cached(_ key: String, _ make: () -> SCNGeometry) -> SCNGeometry {
        lock.lock(); defer { lock.unlock() }
        if let g = store[key] { return g }
        let g = make(); store[key] = g
        return g
    }
    /// Sculpts parts, each with its own material, into one geometry.
    static func build(cell: Float, _ parts: [(Solid, SCNMaterial, (V3, V3, Int) -> V3)]) -> SCNGeometry {
        var pos: [V3] = [], nrm: [V3] = [], col: [V3] = [], els: [SCNGeometryElement] = []
        for (s, _, paint) in parts {
            let m = Mesher.mesh(s, cell: cell, paint: paint), o = UInt32(pos.count)
            pos += m.pos; nrm += m.nrm; col += m.col.map(linear); els.append(ModelFile.element(m.idx.map { $0 + o }))
        }
        let g = SCNGeometry(sources: [ModelFile.source(pos, .vertex, 3), ModelFile.source(nrm, .normal, 3), ModelFile.source(col, .color, 3)], elements: els)
        g.materials = parts.map(\.1)
        return g
    }

    static func helmet() -> SCNGeometry {
        cached("helmet") {
            var dome = Solid(), star = Solid()
            dome.prims = [
                Prim(shape: .ellipsoid(r: V3(0.262, 0.235, 0.27)), bone: 0, blend: 0, tag: 0),
                Prim(shape: .box(half: V3(0.4, 0.2, 0.4), round: 0.01), center: V3(0, -0.2, 0), bone: 0, blend: 0.015, tag: 0, cut: true),
                Prim(shape: .torus(R: 0.262, r: 0.026), center: V3(0, 0.012, 0), scale: V3(1, 1.1, 1.03), bone: 0, blend: 0.012, tag: 1),
                Prim(shape: .cone(a: V3(-0.2, 0.14, 0), b: V3(0.2, 0.14, 0), ra: 0.018, rb: 0.018), bone: 0, blend: 0.05, tag: 1),
            ]
            for i in 0..<5 {
                let a = Float.pi / 2 + Float(i) * 2 * .pi / 5
                star.prims.append(Prim(shape: .cone(a: V3(0, 0, 0), b: V3(0, sin(a) * 0.1, cos(a) * 0.1), ra: 0.048, rb: 0.01), center: V3(0.04, 0.32, 0), scale: V3(0.55, 1, 1), bone: 0, blend: 0.02, tag: 0))
            }
            star.prims.append(Prim(shape: .cone(a: V3(0, 0.2, 0), b: V3(0.03, 0.27, 0), ra: 0.024, rb: 0.018), bone: 0, blend: 0.01, tag: 0))
            return build(cell: 0.012, [
                (dome, Materials.pbr(PColor.white, rough: 0.22, metal: 0.85), { _, _, t in rgb(t == 1 ? 0xfff0b8 : 0xffb92e) }),
                (star, { let m = Materials.pbr(PColor.white, rough: 0.25, metal: 0.4); m.emission.contents = PColor(rgb: 0xffd870); m.emission.intensity = 0.55; return m }(), { _, _, _ in rgb(0xfff2b0) }),
            ])
        }
    }
}
