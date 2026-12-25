import Nova3D
import NovaArt
import NovaCore
import SceneKit

/// Runs the 3D picture of a race: moves the racers and the camera every frame and shows effects.
@MainActor
final class RaceScene: NSObject, RaceEffects {
    private let game: RaceGame, view: SCNView, stage: RaceStage
    private var racers: [RacerNode] = []
    private var link: CADisplayLink?
    private var last: CFTimeInterval?
    private var focus = CGPoint.zero, lead = 0.0, zoom = 1.0, roll = 0.0
    private var shakeT = 0.0, shakeLen = 1.0, shakeAmp = 0.0, slowTimer = 0.0
    private let flashView = UIView()
    private let quality: Quality

    /// Builds the course and models; slow, call away from the main thread.
    nonisolated static func prepare(def: LevelDef, items: [(x: Double, y: Double)], chars: [CharDef]) async -> RaceStage {
        await withTaskGroup(of: Void.self) { g in for c in chars { g.addTask { AnimalNode.preload(c, low: true) } } }
        return RaceStage(def, items: items)
    }

    init(game: RaceGame, view: SCNView, stage: RaceStage) {
        self.game = game; self.view = view; self.stage = stage
        quality = Quality(view: view)
        super.init()
        var equipped = SaveStore.shared.data.equipped
        #if DEBUG
        if DebugOptions.costumes { equipped = ["helmet", "trail", "neon"] }
        #endif
        for (i, r) in game.race.racers.enumerated() {
            let n = RacerNode(racer: r, char: game.chars[i], me: r === game.player, equipped: equipped)
            stage.scene.rootNode.addChildNode(n)
            racers.append(n)
        }
        ambience()
        stage.fit(aspect: aspect)
        flashView.frame = view.bounds; flashView.autoresizingMask = [.flexibleWidth, .flexibleHeight]; flashView.alpha = 0; flashView.isUserInteractionEnabled = false
        view.addSubview(flashView)
        focus = goal(CGPoint(x: game.player.x, y: game.player.y))
        frame(0)
        view.scene = stage.scene; view.pointOfView = stage.camera
        view.delegate = quality
        view.isPlaying = true
        game.effects = self
        let l = CADisplayLink(target: self, selector: #selector(tick))
        l.preferredFrameRateRange = .init(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
    }
    func stop() { link?.invalidate(); link = nil; view.isPlaying = false; view.scene = nil }

    /// Weather around the camera: snow, embers, leaves…
    private func ambience() {
        let dir: Double, c: Int, size: Double, rate: Double, speed: Double, add: Bool
        switch game.def.world {
        case .ice: (dir, c, size, rate, speed, add) = (-1, 0xffffff, 0.14, 42, 1.7, false)
        case .forest: (dir, c, size, rate, speed, add) = (-1, 0xb7e07a, 0.16, 7, 1.1, false)
        case .candy: (dir, c, size, rate, speed, add) = (-1, 0xfff0fa, 0.12, 12, 1, false)
        case .volcano: (dir, c, size, rate, speed, add) = (1, 0xff8a3a, 0.12, 26, 1.8, true)
        case .core: (dir, c, size, rate, speed, add) = (1, 0xc58bff, 0.11, 12, 1, true)
        case .sea: (dir, c, size, rate, speed, add) = (1, 0xcffcff, 0.15, 10, 1.2, false)
        case .pyramid: (dir, c, size, rate, speed, add) = (1, 0xffd88a, 0.07, 14, 0.5, true)
        default: return
        }
        let p = SCNParticleSystem(), h = 18.0
        p.birthRate = rate; p.particleLifeSpan = h / speed; p.warmupDuration = h / speed
        p.particleSize = size; p.particleSizeVariation = size * 0.6; p.particleVelocity = speed; p.particleVelocityVariation = speed * 0.4
        p.birthDirection = .constant; p.emittingDirection = SCNVector3(0.12, dir, 0); p.spreadingAngle = 18
        p.particleImage = UIImage(cgImage: IconArt.dot()); p.particleColor = UIColor(hex: c).withAlphaComponent(0.75); p.blendMode = add ? .additive : .alpha; p.isLightingEnabled = false
        p.emitterShape = SCNBox(width: 44, height: 0.5, length: 9, chamferRadius: 0); p.birthLocation = .volume
        let n = SCNNode(); n.position = SCNVector3(0, -dir * 9, 0); n.addParticleSystem(p)
        weather.addChildNode(n)
        stage.scene.rootNode.addChildNode(weather)
    }
    private let weather = SCNNode()

    // MARK: Camera

    private var aspect: Double { max(1, view.bounds.width / max(1, view.bounds.height)) }

    /// Camera centre (world points) for a racer position, kept inside the course.
    private func goal(_ p: CGPoint) -> CGPoint {
        let L = game.race.level, W = Double(L.w) * TILE, H = Double(L.h) * TILE
        let hh = RaceStage.view * zoom * TILE / 2, hw = hh * aspect
        return CGPoint(x: W < hw * 2 ? W / 2 : min(W - hw, max(hw, p.x + lead)), y: H < hh * 2 ? H / 2 : min(H - hh, max(hh, p.y - 56)))
    }
    private func aim(_ dt: Double) {
        var x = focus.x, y = focus.y
        if shakeT > 0 {
            shakeT -= dt
            let a = shakeAmp * max(0, shakeT / shakeLen)
            x += .random(in: -a...a); y += .random(in: -a...a)
        }
        let c = scenePos(x, y)
        stage.aim(x: c.x, y: c.y, zoom: Float(zoom), roll: Float(roll))
        weather.simdPosition = c
    }
    private func shake(_ len: Double, _ amp: Double) { shakeT = len; shakeLen = len; shakeAmp = amp }
    private func flash(_ color: Int, _ alpha: CGFloat, _ t: Double) {
        flashView.layer.removeAllAnimations()
        flashView.backgroundColor = UIColor(hex: color); flashView.alpha = alpha
        UIView.animate(withDuration: t, delay: 0, options: .curveEaseOut) { self.flashView.alpha = 0 }
    }

    // MARK: Loop

    @objc private func tick(_ l: CADisplayLink) {
        let dt = last.map { max(0, l.timestamp - $0) } ?? 0
        last = l.timestamp
        game.tick(dt)
        let frozen = game.paused && game.canFreeze
        if stage.scene.isPaused != frozen { stage.scene.isPaused = frozen }
        if frozen { return }
        SCNTransaction.begin(); SCNTransaction.animationDuration = 0
        frame(min(dt, 0.05))
        SCNTransaction.commit()
    }

    private func frame(_ d: Double) {
        let a = game.alpha, me = game.player
        for (i, r) in game.race.racers.enumerated() {
            let p = game.previous[i]
            let jumped = abs(r.x - p.x) > 80 || abs(r.y - p.y) > 80 // respawn, blink, swap
            racers[i].update(x: jumped ? r.x : p.x + (r.x - p.x) * a, y: jumped ? r.y : p.y + (r.y - p.y) * a, dt: d, time: game.race.time)
        }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "netlog"), game.race.started, d > 0 {
            print("NET \(game.race.time) \(d) " + racers.map { "\(Int($0.spot.x * 10)),\(Int($0.spot.y * 10)),\($0.racer.remote ? 1 : 0)" }.joined(separator: " "))
        }
        #endif
        let at = racers[me.id].spot
        lead += (Double(me.dir) * 80 - lead) * (1 - exp(-d * 2.4))
        zoom += ((me.comet > 0 || me.isDashing ? 1.12 : 1) - zoom) * (1 - exp(-d * 6))
        let g = goal(at)
        focus.x += (g.x - focus.x) * (1 - pow(0.88, d * 60)); focus.y += (g.y - focus.y) * (1 - pow(0.86, d * 60))
        aim(d)
        let boxes = game.race.boxes
        stage.course.update(time: game.race.time) { boxes[$0].respawn <= 0 }
        slowTimer -= d
        if slowTimer <= 0 { slowTimer = 0.15; let c = scenePos(focus.x, focus.y); stage.cull(x: c.x, y: c.y); quality.adapt(stage) }
    }

    // MARK: Effects

    private func near(_ x: Double, _ y: Double) -> Bool { abs(x - focus.x) < 760 && abs(y - focus.y) < 460 }

    private func burst(_ x: Double, _ y: Double, _ n: Int, color: Int, dust: Bool = false) {
        guard near(x, y) else { return }
        let p = scenePos(x, y - 5, 0.25)
        stage.scene.addParticleSystem(CourseProps.burst(color, count: n, dust: dust), transform: SCNMatrix4MakeTranslation(p.x, p.y, p.z))
    }

    private func ring(_ x: Double, _ y: Double, radius: Double, color: Int, _ t: Double) {
        let R = radius / TILE, n = SCNNode(geometry: SCNTorus(ringRadius: 1, pipeRadius: 0.05)), m = SCNMaterial()
        m.lightingModel = .constant; m.diffuse.contents = UIColor(hex: color); m.blendMode = .add; m.writesToDepthBuffer = false
        n.geometry!.materials = [m]; n.simdPosition = scenePos(x, y, 0.3); n.simdEulerAngles.x = .pi / 2 - 0.25; n.scale = SCNVector3(0.05, 0.05, 0.05); n.castsShadow = false
        let ball = SCNNode(geometry: SCNSphere(radius: 1)), b = RacerNode.shell(color, alpha: 0.08, rim: 1)
        ball.geometry!.materials = [b]; ball.castsShadow = false; n.addChildNode(ball)
        stage.scene.rootNode.addChildNode(n)
        let grow = SCNAction.scale(to: R, duration: t); grow.timingMode = .easeOut
        // additive and custom materials ignore node opacity, so they fade themselves
        let fade = SCNAction.customAction(duration: t) { _, now in
            let f = 1 - max(0, now / t - 0.35) / 0.65
            m.diffuse.contents = UIColor(hex: mix(0, color, f)); b.setValue(NSNumber(value: Float(f)), forKey: "fade")
        }
        n.runAction(.sequence([.group([grow, fade]), .removeFromParentNode()]))
    }

    func show(_ e: RacerEvent, of r: Racer) {
        let n = racers[r.id], me = r === game.player, d = Double(r.dir)
        switch e {
        case .jump: burst(r.x, r.y, 7, color: 0xe8edff, dust: true); n.stretch(5.5)
        case .walljump: burst(r.x - d * 16, r.y - 20, 8, color: 0xe8edff, dust: true); n.stretch(5.5)
        case .land: burst(r.x, r.y, 6, color: 0xe8edff, dust: true); n.stretch(-6.5)
        case .swim: burst(r.x, r.y - 10, 4, color: 0xcffcff, dust: true); n.stretch(4)
        case .turn: burst(r.x, r.y, 5, color: 0xe8edff, dust: true)
        case .die:
            burst(r.x, r.y - 20, 22, color: 0xff6f9a)
            if me { shake(0.22, 14); flash(0xff3c78, 0.4, 0.25) }
        case .respawn: n.blinkIn()
        case .knocked: burst(r.x, r.y - 20, 10, color: 0xffffff); if me { shake(0.2, 11) }
        case .bounce: burst(r.x, r.y, 9, color: game.def.theme.bounce); n.stretch(8)
        case .stunned: if me { shake(0.16, 8) }
        case .frozen: if me { shake(0.12, 6) }
        case .blocked: burst(r.x, r.y - 24, 14, color: 0xffe066)
        case .boostpad: burst(r.x, r.y - 6, 8, color: 0xffe066)
        case .skill:
            burst(r.x, r.y - 24, 18, color: 0xffb347)
            if me { flash(0xffb446, 0.28, 0.25) }
            guard let k = r.skill, near(r.x, r.y) else { break }
            let t = NameTag.node(k.name, height: 0.5, color: 0xffb347)
            t.simdPosition = scenePos(r.x, r.y - 92, 0.6)
            stage.scene.rootNode.addChildNode(t)
            t.runAction(.sequence([.wait(duration: 0.3), .group([.moveBy(x: 0, y: 0.7, z: 0, duration: 1.2), .fadeOut(duration: 1.2)]), .removeFromParentNode()]))
        case .comet, .shieldup, .bomb, .timefreeze, .ice, .item, .lap, .checkpoint, .autoturn, .finish: break
        }
    }

    func show(_ e: RaceEvent) {
        switch e.kind {
        case .bomb: ring(e.x, e.y, radius: Phys.bombRadius, color: 0xc58bff, 0.55); shake(0.15, 6)
        case .ice: ring(e.x, e.y, radius: Phys.iceRadius, color: 0xe8fdff, 0.5); burst(e.x, e.y, 26, color: 0xe8fdff)
        case .roar:
            ring(e.x, e.y, radius: game.race.racers[e.by].skill?.rad ?? 280, color: 0xffb347, 0.6)
            if e.by == game.player.id { shake(0.26, 13) }
        case .blink, .swap:
            burst(e.x, e.y, 18, color: 0xc58bff)
            let r = game.race.racers[e.target ?? e.by]
            burst(r.x, r.y - 20, 18, color: 0xc58bff)
        case .timefreeze: flash(0x9fe8ff, 0.35, Phys.timeFreezeTime)
        case .pickup: burst(e.x, e.y, 12, color: 0xffe066)
        case .stun: break
        }
    }
}

/// Lowers the picture quality step by step when a device cannot keep up.
final class Quality: NSObject, SCNSceneRendererDelegate, @unchecked Sendable {
    /// Remembered between races, so only the first one has to find out.
    @MainActor private static var level = 0
    private let lock = NSLock()
    private var frames = 0, since = CACurrentMediaTime()
    private weak var view: SCNView?
    @MainActor private var applied = 0, settle = 3

    @MainActor init(view: SCNView) { self.view = view; super.init(); view.antialiasingMode = .multisampling4X }

    func renderer(_ renderer: SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval) { lock.lock(); frames += 1; lock.unlock() }

    @MainActor func adapt(_ stage: RaceStage) {
        let now = CACurrentMediaTime()
        if applied != Self.level { apply(stage) }
        guard now - since > 1.5 else { return }
        lock.lock(); let n = frames; frames = 0; lock.unlock()
        let fps = Double(n) / (now - since)
        since = now
        settle -= 1 // the first moments always stutter
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "fps") { print("fps \(Int(fps)) quality \(Self.level)") }
        #endif
        #if !targetEnvironment(simulator)
        if settle < 0, fps < 52, Self.level < 4 { Self.level += 1; settle = 1; apply(stage) }
        #endif
    }
    @MainActor private func apply(_ stage: RaceStage) {
        applied = Self.level
        guard let view else { return }
        let full = view.window?.screen.scale ?? 3
        view.antialiasingMode = applied >= 1 ? .multisampling2X : .multisampling4X
        view.contentScaleFactor = applied >= 3 ? max(1.3, full * 0.55) : applied >= 2 ? full * 0.72 : full
        stage.simplify(applied)
    }
}

extension UIColor {
    convenience init(hex: Int) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1) }
}
