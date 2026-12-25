import CoreGraphics
import Foundation
import NovaArt
import SceneKit
import simd

enum Materials {
    /// Soft light that wraps around the silhouette, tinted by the surface itself.
    static let rim = """
    #pragma arguments
    float rimPower;
    float rimAmount;
    #pragma body
    float facing = saturate(dot(normalize(_surface.normal), normalize(_surface.view)));
    float rim = pow(1.0 - facing, rimPower) * rimAmount;
    float up = 0.55 + 0.45 * normalize((scn_frame.inverseViewTransform * float4(_surface.normal, 0.0)).xyz).y;
    _surface.emission.rgb += (_surface.diffuse.rgb * 0.75 + float3(0.10, 0.12, 0.18)) * rim * up;
    """

    static func pbr(_ c: Any, rough: Double, metal: Double = 0) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = c; m.roughness.contents = rough; m.metalness.contents = metal
        return m
    }
    static func rimmed(_ m: SCNMaterial, power: Double = 2.6, amount: Double = 0.55) -> SCNMaterial {
        m.shaderModifiers = [.surface: rim]
        m.setValue(NSNumber(value: Float(power)), forKey: "rimPower"); m.setValue(NSNumber(value: Float(amount)), forKey: "rimAmount")
        return m
    }
    static func finish(_ f: Finish) -> SCNMaterial {
        switch f {
        case .fur: return rimmed(pbr(PColor.white, rough: 0.82))
        case .skin: return rimmed(pbr(PColor.white, rough: 0.5), amount: 0.35)
        case .gloss: return pbr(PColor.white, rough: 0.18)
        case .metal: return pbr(PColor.white, rough: 0.25, metal: 1)
        case .cloth: return rimmed(pbr(PColor.white, rough: 0.68), amount: 0.4)
        }
    }
    static func eye(_ art: CGImage) -> SCNMaterial {
        let m = pbr(art, rough: 0.08)
        m.clearCoat.contents = 1.0; m.clearCoatRoughness.contents = 0.02
        m.emission.contents = art; m.emission.intensity = 0.16
        return m
    }
    static func lid(_ c: Int) -> SCNMaterial { let m = rimmed(pbr(PColor(rgb: mix3(c, 0xffffff, 0.12)), rough: 0.8), amount: 0.6); m.isDoubleSided = true; return m }
}

/// Eyeball and eyelid shapes, and the pictures on them.
enum EyeArt {
    /// Front of a unit ball looking along +x; the picture is spread from the middle outwards.
    static let dome: SCNGeometry = {
        let rings = 18, sides = 32, reach = Float.pi * 0.6
        var p: [V3] = [], uv: [SIMD2<Float>] = [], idx: [UInt32] = []
        for r in 0...rings { for s in 0...sides {
            let t = Float(r) / Float(rings) * reach, a = Float(s) / Float(sides) * 2 * .pi
            p.append(V3(cos(t), sin(t) * cos(a), sin(t) * sin(a)))
            let q = 0.5 * Float(r) / Float(rings)
            uv.append(SIMD2(0.5 + q * sin(a), 0.5 - q * cos(a)))
            if r < rings, s < sides { let i = UInt32(r * (sides + 1) + s), n = UInt32(sides + 1); idx += [i, i + n, i + n + 1, i, i + n + 1, i + 1] }
        } }
        return SCNGeometry(sources: [ModelFile.source(p, .vertex, 3), ModelFile.source(p, .normal, 3), ModelFile.source(uv, .texcoord, 2)], elements: [ModelFile.element(idx)])
    }()
    /// Upper lid: a strip of the ball that turns around z. At angle 0 its edge looks straight ahead.
    static let lid: SCNGeometry = {
        let n = 20, m = 20
        var p: [V3] = [], idx: [UInt32] = []
        for i in 0...n { for j in 0...m {
            let e = Float(i) / Float(n) * 2.4, b = (Float(j) / Float(m) - 0.5) * .pi
            p.append(V3(cos(e) * cos(b), sin(e) * cos(b), sin(b)))
            if i < n, j < m { let k = UInt32(i * (m + 1) + j), w = UInt32(m + 1); idx += [k, k + w, k + w + 1, k, k + w + 1, k + 1] }
        } }
        return SCNGeometry(sources: [ModelFile.source(p, .vertex, 3), ModelFile.source(p, .normal, 3)], elements: [ModelFile.element(idx)])
    }()

    static func open(iris: Int, slit: Bool) -> CGImage { EyePicture.open(iris: iris, slit: slit) }
    static let spiral = EyePicture.spiral()
}
