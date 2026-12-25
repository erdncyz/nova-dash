import CoreGraphics
import Foundation
import Metal
import NovaArt
import NovaCore
import SceneKit
import simd

/// Lights, reflections and off-screen pictures.
public enum Studio {
    /// Surroundings that light the models: bright sky, coloured horizon, darker ground.
    public static func surroundings(sky: Int, horizon: Int, ground: Int) -> CGImage {
        SkyPicture.panorama(sky: sky, horizon: horizon, ground: ground)
    }

    public static func light(_ type: SCNLight.LightType, _ color: Int, _ intensity: Double, from: V3 = .init(0, 0, 1), shadows: Bool = false) -> SCNNode {
        let n = SCNNode(), l = SCNLight()
        l.type = type; l.color = PColor(rgb: color); l.intensity = intensity
        if shadows {
            l.castsShadow = true; l.shadowMode = .forward; l.shadowSampleCount = 8; l.shadowRadius = 4
            l.shadowMapSize = CGSize(width: 2048, height: 2048); l.shadowColor = PColor(rgb: 0x050818, 0.62); l.shadowBias = 3
        }
        n.light = l
        n.simdPosition = from
        n.simdLook(at: .init(0, 0, 0), up: V3(0, 1, 0.001), localFront: V3(0, 0, -1))
        return n
    }

    /// A lit stage for one or more animals (menu, shop, portraits).
    public static func stage(_ scene: SCNScene) {
        scene.lightingEnvironment.contents = surroundings(sky: 0xdfe8ff, horizon: 0xb9a6ff, ground: 0x4a3a6a)
        scene.lightingEnvironment.intensity = 0.95
        let key = light(.directional, 0xfff1dc, 880, from: V3(3.2, 4.6, 4.2), shadows: true)
        key.light!.orthographicScale = 1.6; key.light!.zNear = 1; key.light!.zFar = 14
        scene.rootNode.addChildNode(key)
        scene.rootNode.addChildNode(light(.directional, 0x7fd8ff, 700, from: V3(-3.5, 2.5, -3.5)))
        scene.rootNode.addChildNode(light(.directional, 0xff9fe0, 260, from: V3(-3, 0.6, 3)))
    }

    public static func camera(at p: V3, look: V3, fov: Double) -> SCNNode {
        let n = SCNNode(), c = SCNCamera()
        c.fieldOfView = fov; c.zNear = 0.05; c.zFar = 400
        c.wantsHDR = true; c.wantsExposureAdaptation = false; c.exposureOffset = 0
        n.camera = c; n.simdPosition = p
        n.simdLook(at: look, up: V3(0, 1, 0), localFront: V3(0, 0, -1))
        return n
    }

    /// Renders a scene without a view.
    public static func picture(_ scene: SCNScene, camera: SCNNode, width: Int, height: Int, time: Double = 0, samples: SCNAntialiasingMode = .multisampling4X) -> CGImage {
        let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        r.scene = scene; r.pointOfView = camera
        let i = r.snapshot(atTime: time, with: CGSize(width: width, height: height), antialiasingMode: samples)
        #if os(macOS)
        return i.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        #else
        return i.cgImage!
        #endif
    }

    /// Framing shared by portraits and live characters: how far up the square picture the feet are.
    public static let feet = 0.073
    public static func portraitCamera() -> SCNNode { camera(at: V3(0, 0.92, 4.4), look: V3(0, 0.645, 0), fov: 19.4) }

    /// A studio portrait on a clear background.
    public static func portrait(_ c: CharDef, helmet: Bool = false, motion: Motion = Motion(.idle), turn: Float = 0.75, size: Int = 512, seconds: Double = 1.2) -> CGImage {
        let scene = SCNScene()
        stage(scene)
        scene.background.contents = PColor.clear
        let a = AnimalNode(c)
        a.blinks = false; a.setHelmet(helmet); a.lookAt = -0.12
        a.simdEulerAngles.y = -turn
        for _ in 0..<Int(seconds * 60) { a.update(motion, dt: 1.0 / 60) }
        scene.rootNode.addChildNode(a)
        return picture(scene, camera: portraitCamera(), width: size, height: size)
    }
}
