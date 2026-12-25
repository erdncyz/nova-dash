import CoreGraphics
import Foundation
import ImageIO
import Nova3D
import NovaArt
import NovaCore
import SceneKit
import simd
import UniformTypeIdentifiers

// Usage: artgen app <App/Resources> | icon <models> <out.png> | logo <out.png> | animals <folder> [index…]
//        zoo <models> <out.png> [pose] [index…] | world <models> <out.png> <level> [seconds]
//        cutout <models> <out.png> <index> <pose> <turn> [size]
func write(_ image: CGImage, _ path: String) {
    let heic = path.hasSuffix(".heic")
    let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, (heic ? UTType.heic : .png).identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, image, heic ? [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary : nil)
    guard CGImageDestinationFinalize(d) else { fatalError("cannot write \(path)") }
}
func sheet(_ images: [CGImage], columns: Int, background: Int = 0x2a2558) -> CGImage {
    let w = images[0].width, h = images[0].height, rows = (images.count + columns - 1) / columns
    let c = CGContext(data: nil, width: w * columns, height: h * rows, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.setFillColor(Gfx.color(background)); c.fill(CGRect(x: 0, y: 0, width: w * columns, height: h * rows))
    for (i, m) in images.enumerated() { c.draw(m, in: CGRect(x: (i % columns) * w, y: (rows - 1 - i / columns) * h, width: w, height: h)) }
    return c.makeImage()!
}

/// Six bots on a course, some seconds after the start.
func raceShot(_ level: Int, seconds: Double, width: Int, height: Int) -> CGImage {
    let d = Levels.all[level], race = Race(def: d, names: ["a", "b", "c", "d", "e", "f"], playerIndex: nil, seed: 5)
    let stage = RaceStage(d, items: race.boxes.map { ($0.x, $0.y) })
    let kids = (0..<6).map { AnimalNode(Roster.all[[1, 2, 8, 12, 17, 6][($0 + level) % 6]], low: true) }
    for k in kids { stage.scene.rootNode.addChildNode(k) }
    race.started = true
    let steps = Int(seconds * 120)
    for i in 0..<steps {
        race.step(nil)
        if i > steps - 60 { for (k, r) in zip(kids, race.racers) { k.update(r.grounded ? Motion(abs(r.vx) > 20 ? .run : .idle, speed: abs(r.vx) / 340) : Motion(.air, rise: -r.vy / 620), dt: STEP) } }
    }
    for (k, r) in zip(kids, race.racers) { k.simdPosition = scenePos(r.x, r.y, -0.2 * Double(r.id)); k.simdScale = SIMD3<Float>(repeating: 1.32); k.simdEulerAngles.y = r.dir > 0 ? -0.4 : .pi + 0.4 }
    stage.fit(aspect: Double(width) / Double(height))
    stage.course.update(time: race.time) { race.boxes[$0].respawn <= 0 }
    let p = scenePos(race.racers[0].x, race.racers[0].y), half = Float(RaceStage.view / 2 * Double(width) / Double(height))
    stage.aim(x: max(half, p.x), y: p.y + 1.2)
    return Studio.picture(stage.scene, camera: stage.camera, width: width, height: height, time: 1.3)
}

let args = CommandLine.arguments
guard args.count >= 3 else { print("usage: artgen app|icon|logo|animals|zoo|world <path> …"); exit(1) }
switch args[1] {
case "icon":
    AnimalNode.folder = URL(fileURLWithPath: args[2])
    write(LogoArt.icon(cat: Studio.portrait(Roster.all[1], motion: Motion(.air, rise: 1), turn: 0.62, size: 1400, seconds: 1)), args[3])
case "animals":
    let only = args.dropFirst(3).compactMap { Int($0) }
    try ModelFile.bakeAnimals(to: URL(fileURLWithPath: args[2]), only: only.isEmpty ? nil : only)
case "zoo":
    AnimalNode.folder = URL(fileURLWithPath: args[2])
    let pose = args.count > 4 ? args[4] : "idle", only = args.dropFirst(5).compactMap { Int($0) }
    let motion: Motion = switch pose { case "run": Motion(.run, speed: 1); case "air": Motion(.air, rise: 1); case "fall": Motion(.air, rise: -1); case "wall": Motion(.wall); case "cheer": Motion(.cheer); case "dizzy": Motion(.dizzy); default: Motion(.idle) }
    let list = only.isEmpty ? Array(Roster.all.indices) : only
    let side: Float = pose == "idle" || pose == "cheer" ? 0.75 : 0.35
    write(sheet(list.map { Studio.portrait(Roster.all[$0], helmet: pose == "helmet", motion: motion, turn: side, size: only.isEmpty ? 400 : 700, seconds: 1.2 + Double($0) * 0.07) }, columns: only.isEmpty ? 5 : min(3, list.count)), args[3])
case "world":
    // artgen world <models> <out.png> <level> [seconds into the race]
    AnimalNode.folder = URL(fileURLWithPath: args[2])
    write(raceShot(Int(args[4])!, seconds: args.count > 5 ? Double(args[5])! : 0, width: 1560, height: 720), args[3])
case "app":
    // artgen app <App/Resources>: everything the app ships with
    let res = URL(fileURLWithPath: args[2]), models = res.appendingPathComponent("Models")
    try ModelFile.bakeAnimals(to: models)
    AnimalNode.folder = models
    for f in ["Portraits", "Previews"] { try FileManager.default.createDirectory(at: res.appendingPathComponent(f), withIntermediateDirectories: true) }
    for c in Roster.all { for h in [false, true] { write(Studio.portrait(c, helmet: h, size: 640), res.path + "/Portraits/\(c.id)\(h ? "-h" : "").heic") } }
    for i in Levels.all.indices { write(raceShot(i, seconds: 5 + Double(i % 3) * 2, width: 750, height: 450), res.path + "/Previews/\(i).heic") }
case "cutout":
    // artgen cutout <models> <out.png> <index> <pose> <turn> [size]: one animal on a clear background
    AnimalNode.folder = URL(fileURLWithPath: args[2])
    let pose: Motion = switch args[5] { case "run": Motion(.run, speed: 1); case "air": Motion(.air, rise: 1); case "cheer": Motion(.cheer); default: Motion(.idle) }
    write(Studio.portrait(Roster.all[Int(args[4])!], motion: pose, turn: Float(args[6])!, size: args.count > 7 ? Int(args[7])! : 1200, seconds: 1.12), args[3])
case "logo": write(LogoArt.wordmark(), args[2])
default: print("unknown command \(args[1])"); exit(1)
}
