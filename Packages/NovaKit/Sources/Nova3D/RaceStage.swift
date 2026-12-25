import CoreGraphics
import Foundation
import NovaArt
import NovaCore
import SceneKit
import simd

/// Scene, light and camera for one course.
public final class RaceStage: @unchecked Sendable {
    public let scene = SCNScene(), camera = SCNNode(), course: CourseNode, def: LevelDef
    private let sun: SCNNode, floating: SCNNode, sunOffset = V3(-5.5, 15, 13)
    /// Height of the visible slice of the course at the racers' depth, in tiles.
    public static let view = 11.6
    private static let fov = 27.0

    public init(_ d: LevelDef, items: [(x: Double, y: Double)]) {
        def = d
        let m = Mood.of(d.world)
        course = CourseNode(d, items: items)
        scene.rootNode.addChildNode(course)
        let s = Scenery.build(d)
        floating = s.floating
        scene.rootNode.addChildNode(s.fixed); scene.rootNode.addChildNode(s.floating)

        scene.background.contents = d.level.interior ? PColor(rgb: d.theme.skyBottom) : SkyPicture.backdrop(top: d.theme.skyTop, bottom: d.theme.skyBottom, haze: m.haze, disc: d.theme.planet, glow: d.theme.neb1, stars: ![.candy, .golf, .sea].contains(d.world))
        scene.fogColor = PColor(rgb: m.haze); scene.fogStartDistance = CGFloat(m.hazeNear); scene.fogEndDistance = CGFloat(m.hazeFar); scene.fogDensityExponent = 1
        scene.lightingEnvironment.contents = Studio.surroundings(sky: m.sky, horizon: m.horizon, ground: m.ground)
        scene.lightingEnvironment.intensity = m.env

        sun = Studio.light(.directional, m.sun, m.sunPower, from: sunOffset, shadows: true)
        sun.light!.orthographicScale = 13; sun.light!.zNear = 1; sun.light!.zFar = 50; sun.light!.shadowBias = 6
        scene.rootNode.addChildNode(sun)
        let back = Studio.light(.directional, m.back, m.backPower, from: V3(4, 5, -8))
        scene.rootNode.addChildNode(back)

        let c = SCNCamera()
        c.fieldOfView = Self.fov; c.projectionDirection = .vertical; c.zNear = 4; c.zFar = 170
        c.wantsHDR = true; c.wantsExposureAdaptation = false
        c.bloomIntensity = 0.55; c.bloomThreshold = 0.92; c.bloomBlurRadius = 9
        c.saturation = 1.12; c.contrast = 0.08; c.vignettingIntensity = 0.35; c.vignettingPower = 0.8
        camera.camera = c
        scene.rootNode.addChildNode(camera)
    }

    /// Looks at a point (tiles, y up); `zoom` 1 is the normal view.
    public func aim(x: Float, y: Float, zoom: Float = 1, roll: Float = 0) {
        let d = Float(Self.view / 2 / tan(Self.fov * .pi / 360)) * zoom, tilt: Float = 0.12
        camera.simdPosition = V3(x, y + d * sin(tilt), d * cos(tilt))
        camera.simdEulerAngles = V3(-tilt, 0, roll)
        sun.simdPosition = V3(x, y, 0) + sunOffset
        let mid = -Float(def.level.h) / 2
        floating.simdPosition.y = y - max(-5, min(5, (y - mid) * 0.22))
    }
    /// Keeps the sky's moon round on every screen shape.
    public func fit(aspect: Double) {
        guard !def.level.interior else { return }
        let k = SCNFloat(min(1, aspect / (1280.0 / 600)))
        scene.background.contentsTransform = SCNMatrix4Translate(SCNMatrix4MakeScale(k, 1, 1), (1 - k) * 0.8, 0, 0)
    }
    /// Cheaper light for slower devices, 0 is full quality.
    public func simplify(_ level: Int) {
        guard level > 0 else { return }
        sun.light!.shadowSampleCount = level > 1 ? 1 : 4
        sun.light!.shadowMapSize = level > 1 ? CGSize(width: 1024, height: 1024) : CGSize(width: 2048, height: 2048)
        if level > 2 { camera.camera!.bloomIntensity = 0 }
        if level > 3 { sun.light!.castsShadow = false }
    }
    public func cull(x: Float, y: Float) { course.cull(x: x, y: y) }
}
