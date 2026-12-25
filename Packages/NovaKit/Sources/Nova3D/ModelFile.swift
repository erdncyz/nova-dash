import Foundation
import NovaCore
import SceneKit
import simd

#if os(macOS)
import AppKit
public typealias PColor = NSColor
typealias SCNFloat = CGFloat
#else
import UIKit
public typealias PColor = UIColor
typealias SCNFloat = Float
#endif

func linear(_ c: V3) -> V3 {
    func f(_ v: Float) -> Float { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    return V3(f(c.x), f(c.y), f(c.z))
}
extension PColor {
    convenience init(rgb c: Int, _ a: Double = 1) { self.init(red: Double(c >> 16 & 255) / 255, green: Double(c >> 8 & 255) / 255, blue: Double(c & 255) / 255, alpha: a) }
}

/// A baked model on disk: quantised vertices, one triangle list per finish, LZFSE compressed.
public enum ModelFile {
    static func encode(_ parts: [Finish: MeshData]) throws -> Data {
        var d = Data()
        func put<T>(_ v: T) { withUnsafeBytes(of: v) { d.append(contentsOf: $0) } }
        put(UInt32(parts.count))
        for f in Finish.allCases {
            guard let m = parts[f] else { continue }
            put(UInt32(f.rawValue)); put(UInt32(m.pos.count)); put(UInt32(m.idx.count))
            for i in m.pos.indices {
                for k in 0..<3 { put(Int16(max(-32767, min(32767, (m.pos[i][k] * 16384).rounded())))) }
                put(m.bones[i])
                put(SIMD4<UInt8>((m.weights[i] * 255).rounded(.toNearestOrAwayFromZero), rounding: .toNearestOrAwayFromZero))
                for k in 0..<3 { put(Int8(max(-127, min(127, (m.nrm[i][k] * 127).rounded())))) }
                for k in 0..<3 { put(UInt8(max(0, min(255, (m.col[i][k] * 255).rounded())))) }
            }
            for i in m.idx { put(i) }
        }
        return try (d as NSData).compressed(using: .lzfse) as Data
    }

    /// Vertex buffers plus one element per finish.
    static func decode(_ data: Data) throws -> (sources: [SCNGeometrySource], weights: SCNGeometrySource, bones: SCNGeometrySource, elements: [(Finish, SCNGeometryElement)]) {
        let d = try (data as NSData).decompressed(using: .lzfse) as Data
        var pos: [V3] = [], nrm: [V3] = [], col: [V3] = [], uv: [SIMD2<Float>] = [], bi: [SIMD4<UInt8>] = [], bw: [SIMD4<Float>] = []
        var elements: [(Finish, SCNGeometryElement)] = []
        let table = (0..<256).map { linear(V3(repeating: Float($0) / 255)).x }
        d.withUnsafeBytes { b in
            var o = 0
            func get<T>(_: T.Type) -> T { defer { o += MemoryLayout<T>.size }; return b.loadUnaligned(fromByteOffset: o, as: T.self) }
            for _ in 0..<get(UInt32.self) {
                let f = Finish(rawValue: Int(get(UInt32.self)))!, n = Int(get(UInt32.self)), m = Int(get(UInt32.self)), base = UInt32(pos.count)
                pos.reserveCapacity(pos.count + n)
                for _ in 0..<n {
                    let p = V3(Float(get(Int16.self)), Float(get(Int16.self)), Float(get(Int16.self))) / 16384
                    pos.append(p); uv.append(SIMD2(p.x + p.z * 0.6, p.y + p.z * 0.35))
                    bi.append(get(SIMD4<UInt8>.self))
                    let w = SIMD4<Float>(get(SIMD4<UInt8>.self)); bw.append(w / max(1, w.sum()))
                    nrm.append(normalize(V3(Float(get(Int8.self)), Float(get(Int8.self)), Float(get(Int8.self)))))
                    col.append(V3(table[Int(get(UInt8.self))], table[Int(get(UInt8.self))], table[Int(get(UInt8.self))]))
                }
                var idx = [UInt32](); idx.reserveCapacity(m)
                for _ in 0..<m { idx.append(get(UInt32.self) + base) }
                elements.append((f, element(idx)))
            }
        }
        return ([source(pos, .vertex, 3), source(nrm, .normal, 3), source(col, .color, 3), source(uv, .texcoord, 2)], source(bw, .boneWeights, 4),
                SCNGeometrySource(data: bi.withUnsafeBytes { Data($0) }, semantic: .boneIndices, vectorCount: bi.count, usesFloatComponents: false, componentsPerVector: 4, bytesPerComponent: 1, dataOffset: 0, dataStride: 4), elements)
    }

    static func source<T>(_ a: [T], _ s: SCNGeometrySource.Semantic, _ n: Int) -> SCNGeometrySource {
        SCNGeometrySource(data: a.withUnsafeBytes { Data($0) }, semantic: s, vectorCount: a.count, usesFloatComponents: true, componentsPerVector: n, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<T>.stride)
    }
    static func element(_ idx: [UInt32]) -> SCNGeometryElement {
        SCNGeometryElement(data: idx.withUnsafeBytes { Data($0) }, primitiveType: .triangles, primitiveCount: idx.count / 3, bytesPerIndex: 4)
    }
    static func geometry(_ m: MeshData, _ mat: SCNMaterial) -> SCNGeometry {
        let g = SCNGeometry(sources: [source(m.pos, .vertex, 3), source(m.nrm, .normal, 3), source(m.col.map(linear), .color, 3)], elements: [element(m.idx)])
        g.materials = [mat]
        return g
    }

    /// Sculpts and writes every animal, in full detail and in a light version for races. Developer tool only.
    public static func bakeAnimals(to dir: URL, only: [Int]? = nil) throws {
        for (sub, cell) in [("hi", Float(0.0105)), ("lo", 0.0165)] {
            let d = dir.appendingPathComponent(sub)
            try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
            for (i, c) in Roster.all.enumerated() where only?.contains(i) ?? true {
                try encode(Animals.sculpt(c).bake(cell: cell)).write(to: d.appendingPathComponent("\(c.id).nova"))
            }
        }
    }
}
