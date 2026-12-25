import CoreGraphics
import Foundation
import NovaCore
import SceneKit
import simd

/// Seamless relief textures, one set per world. A texture covers 4 x 4 course tiles.
enum SurfaceArt {
    struct Maps { var color: CGImage, normal: CGImage, rough: CGImage, glow: CGImage? }
    private struct Px { var h: Float = 0, shade: Float = 1, rough: Float = 0.85, glow: Float = 0 }
    static let span: Float = 4

    // MARK: Repeating noise

    private static func m(_ v: Int, _ n: Int) -> Int { ((v % n) + n) % n }
    static func value(_ x: Float, _ y: Float, _ n: Int, _ seed: Int) -> Float {
        let xi = Int(x.rounded(.down)), yi = Int(y.rounded(.down)), fx = x - Float(xi), fy = y - Float(yi)
        let u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
        func h(_ a: Int, _ b: Int) -> Float { hash(SIMD3(m(xi + a, n), m(yi + b, n), seed)) }
        return (h(0, 0) * (1 - u) + h(1, 0) * u) * (1 - v) + (h(0, 1) * (1 - u) + h(1, 1) * u) * v
    }
    static func fbm(_ x: Float, _ y: Float, _ n: Int, _ seed: Int, _ oct: Int = 4) -> Float {
        var a: Float = 0.5, s: Float = 0, k: Float = 1
        for o in 0..<oct { s += a * value(x * k, y * k, n * Int(k), seed + o); a *= 0.5; k *= 2 }
        return s / (1 - pow(0.5, Float(oct)))
    }
    /// Cells: distance to the border, and the cell's random number.
    static func cells(_ x: Float, _ y: Float, _ n: Int, _ seed: Int) -> (edge: Float, d: Float, r: Float) {
        let xi = Int(x.rounded(.down)), yi = Int(y.rounded(.down))
        var a: Float = 9, b: Float = 9, r: Float = 0
        for j in -1...1 { for i in -1...1 {
            let cx = xi + i, cy = yi + j, k = SIMD3(m(cx, n), m(cy, n), seed)
            let px = Float(cx) + 0.15 + 0.7 * hash(k, 1), py = Float(cy) + 0.15 + 0.7 * hash(k, 2)
            let d = hypot(px - x, py - y)
            if d < a { b = a; a = d; r = hash(k, 3) } else if d < b { b = d }
        } }
        return (b - a, a, r)
    }
    /// Raised rectangle with soft edges inside a unit cell.
    private static func plate(_ fx: Float, _ fy: Float, _ w: Float, _ soft: Float) -> Float {
        step(w, w + soft, min(min(fx, 1 - fx), min(fy, 1 - fy)))
    }
    private static func fract(_ v: Float) -> Float { v - v.rounded(.down) }

    // MARK: Patterns (x, y in tiles, 0..<4)

    private static func ground(_ w: WorldKey, _ x: Float, _ y: Float) -> Px {
        let grain = fbm(x * 8, y * 8, 32, 5, 3)
        switch w {
        case .station, .metro:
            if w == .metro { // glazed bricks
                let row = (y * 3).rounded(.down), bx = x * 1.5 + (Int(row) % 2 == 0 ? 0 : 0.5), id = hash(SIMD3(m(Int(bx.rounded(.down)), 6), Int(row), 3))
                let p = min(step(0.02, 0.06, min(fract(bx), 1 - fract(bx))), step(0.04, 0.12, min(fract(y * 3), 1 - fract(y * 3))))
                return Px(h: p * 0.6 + id * 0.1, shade: 0.62 + 0.38 * p + (id - 0.5) * 0.16, rough: 0.32 + (1 - p) * 0.5)
            }
            let id = hash(SIMD3(Int(x), Int(y), 9)), big = plate(fract(x), fract(y), 0.025, 0.03)
            var h = big * 0.6, sh = 0.72 + 0.28 * big + (id - 0.5) * 0.12, glow: Float = 0
            let fx = fract(x), fy = fract(y)
            for (cx, cy) in [(0.12, 0.12), (0.88, 0.12), (0.12, 0.88), (0.88, 0.88)] as [(Float, Float)] { h += 0.35 * step(0.045, 0.02, hypot(fx - cx, fy - cy)) }
            if id > 0.62 { let v = plate(fx, fy, 0.2, 0.03); h -= v * 0.25; sh -= v * 0.1; if fy > 0.25, fy < 0.75 { h += v * 0.25 * step(0.3, 0.6, abs(sin(fy * 40))) } }
            else if id < 0.16 { let s = step(0.03, 0.02, abs(fy - 0.5)) * step(0.2, 0.22, min(fx, 1 - fx)); glow = s; h -= s * 0.3 }
            return Px(h: h + grain * 0.03, shade: sh + (grain - 0.5) * 0.08, rough: 0.42 + grain * 0.18, glow: glow)
        case .candy: // chocolate bar
            let fx = fract(x), fy = fract(y), p = plate(fx, fy, 0.05, 0.11), inner = plate(fx, fy, 0.22, 0.05)
            return Px(h: p * 1.1 - inner * 0.25, shade: 0.82 + 0.2 * p - 0.06 * inner + (grain - 0.5) * 0.05, rough: 0.36 + grain * 0.1)
        case .pyramid:
            let row = (y * 2).rounded(.down), bx = x * 1.0 + (Int(row) % 2 == 0 ? 0 : 0.5), id = hash(SIMD3(m(Int(bx.rounded(.down)), 4), Int(row), 4))
            let wob = (value(x * 6, y * 6, 24, 8) - 0.5) * 0.05, ex = min(fract(bx), 1 - fract(bx)) + wob, ey = (min(fract(y * 2), 1 - fract(y * 2))) * 0.5 + wob
            let p = step(0.015, 0.055, min(ex, ey)), chips = step(0.62, 0.72, fbm(x * 5, y * 5, 20, 13)) * 0.25
            return Px(h: p * 0.9 - chips + grain * 0.12, shade: 0.6 + 0.4 * p + (id - 0.5) * 0.22 + (grain - 0.5) * 0.16, rough: 0.9)
        case .ice:
            let a = cells(x * 1.5, y * 1.5, 6, 3), crack = step(0.05, 0.0, a.edge)
            let facet = a.r * 0.4 + (fract(x * 1.5) * (a.r - 0.5) + fract(y * 1.5) * (0.5 - a.r)) * 0.2
            return Px(h: facet * 0.9 - crack * 0.5, shade: 0.82 + a.r * 0.26 + crack * 0.25, rough: 0.16 + grain * 0.18)
        case .volcano:
            let a = cells(x * 1.25, y * 1.25, 5, 7), vein = step(0.055, 0.0, a.edge) * step(0.42, 0.62, fbm(x * 1, y * 1, 4, 21, 2))
            return Px(h: step(0, 0.16, a.edge) * 0.9 + grain * 0.35, shade: 0.7 + a.r * 0.4 + (grain - 0.5) * 0.3, rough: 0.92, glow: vein)
        case .core:
            let a = cells(x * 1.5, y * 1.5, 6, 17), vein = step(0.04, 0.0, a.edge) * step(0.55, 0.7, fbm(x, y, 4, 31, 2))
            return Px(h: step(0, 0.3, a.edge) * 0.8 + grain * 0.4, shade: 0.72 + a.r * 0.38 + (grain - 0.5) * 0.25, rough: 0.7, glow: vein * 0.8)
        case .sea:
            let a = cells(x * 2, y * 2, 8, 23), holes = step(0.3, 0.12, cells(x * 4, y * 4, 16, 29).d)
            return Px(h: (1 - a.d) * 0.7 - holes * 0.3 + grain * 0.2, shade: 0.78 + a.r * 0.28 - holes * 0.18, rough: 0.72)
        case .forest, .golf:
            let a = cells(x * 2, y * 2, 8, 41), stone = a.r > 0.72 ? step(0.42, 0.3, a.d) : 0, layer = fbm(x * 1, y * 4, 4, 51, 3)
            return Px(h: stone * 0.7 + grain * 0.55 + layer * 0.3, shade: 0.7 + layer * 0.42 + (grain - 0.5) * 0.35 + stone * 0.32, rough: 0.95 - stone * 0.2)
        case .space:
            let a = cells(x * 1.25, y * 1.25, 5, 61), R: Float = 0.2 + a.r * 0.16, rim = step(0.09, 0.0, abs(a.d - R)), bowl = step(R, R * 0.4, a.d)
            return Px(h: rim * 0.45 - bowl * 0.4 + grain * 0.3, shade: 0.88 + rim * 0.16 - bowl * 0.16 + (grain - 0.5) * 0.2, rough: 0.95)
        }
    }
    /// Walking surfaces: grass, icing, snow, plates…
    private static func cap(_ w: WorldKey, _ x: Float, _ y: Float) -> Px {
        let g = fbm(x * 8, y * 8, 32, 71, 3), soft = fbm(x * 2, y * 2, 8, 73, 3)
        switch w {
        case .forest, .golf:
            let blade = fbm(x * 24, y * 5, 96, 75, 2), mow: Float = w == .golf && Int(x * 1) % 2 == 0 ? 0.1 : 0
            return Px(h: blade * 0.9, shade: 0.74 + blade * 0.36 + (soft - 0.5) * 0.3 + mow, rough: 0.95)
        case .candy:
            let s = cells(x * 5, y * 5, 20, 77)
            return Px(h: soft * 0.35 + step(0.16, 0.1, s.d) * 0.5, shade: 0.97 + (soft - 0.5) * 0.06, rough: 0.25)
        case .ice: return Px(h: g * 0.3 + soft * 0.4, shade: 0.93 + (soft - 0.5) * 0.14, rough: 0.7 - step(0.6, 0.75, soft) * 0.4)
        case .station, .metro:
            let fx = fract(x * 2), fy = fract(y * 2), p = plate(fx, fy, 0.03, 0.04), grip = step(0.2, 0.7, abs(sin((x + y) * 25)))
            return Px(h: p * 0.5 + grip * 0.15, shade: 0.78 + p * 0.18, rough: 0.4)
        case .pyramid:
            let p = plate(fract(x), fract(y * 1), 0.02, 0.04)
            return Px(h: p * 0.5 + g * 0.3, shade: 0.72 + p * 0.24 + (g - 0.5) * 0.2, rough: 0.85)
        default: return Px(h: g * 0.6 + soft * 0.3, shade: 0.8 + soft * 0.3 + (g - 0.5) * 0.2, rough: 0.85)
        }
    }

    // MARK: Images

    private nonisolated(unsafe) static var store: [String: Maps] = [:]
    private static let lock = NSLock()
    static func maps(_ w: WorldKey, cap isCap: Bool, size: Int = 512) -> Maps {
        let key = w.rawValue + (isCap ? "c" : "g")
        lock.lock(); if let m = store[key] { lock.unlock(); return m }; lock.unlock()
        var px = [Px](repeating: Px(), count: size * size)
        px.withUnsafeMutableBufferPointer { b in
            nonisolated(unsafe) let b = b
            DispatchQueue.concurrentPerform(iterations: size) { j in
                for i in 0..<size { let x = Float(i) / Float(size) * span, y = Float(j) / Float(size) * span; b[j * size + i] = isCap ? cap(w, x, y) : ground(w, x, y) }
            }
        }
        var c = [UInt8](repeating: 255, count: size * size * 4), n = c, r = c, e = c, hasGlow = false
        let k: Float = 5
        for j in 0..<size { for i in 0..<size {
            let o = (j * size + i) * 4, p = px[j * size + i]
            let dx = (px[j * size + m(i + 1, size)].h - px[j * size + m(i - 1, size)].h) * k, dy = (px[m(j + 1, size) * size + i].h - px[m(j - 1, size) * size + i].h) * k
            let nn = normalize(V3(-dx, dy, 1)) * 0.5 + 0.5
            func byte(_ v: Float) -> UInt8 { UInt8(max(0, min(255, v * 255))) }
            for q in 0..<3 { c[o + q] = byte(p.shade * 0.84); n[o + q] = byte(nn[q]); r[o + q] = byte(p.rough); e[o + q] = byte(p.glow) }
            if p.glow > 0 { hasGlow = true }
        } }
        func image(_ a: [UInt8], linear: Bool) -> CGImage {
            let d = CGDataProvider(data: Data(a) as CFData)!
            return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4, space: linear ? CGColorSpace(name: CGColorSpace.linearSRGB)! : CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: d, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        }
        let out = Maps(color: image(c, linear: false), normal: image(n, linear: true), rough: image(r, linear: true), glow: hasGlow ? image(e, linear: false) : nil)
        lock.lock(); store[key] = out; lock.unlock()
        return out
    }

    static func material(_ w: WorldKey, cap: Bool, glow: Int, glowPower: Double = 1.6) -> SCNMaterial {
        let t = maps(w, cap: cap), m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = t.color; m.normal.contents = t.normal; m.roughness.contents = t.rough
        m.metalness.contents = w == .station ? 0.35 : w == .metro && cap ? 0.3 : 0.0
        m.normal.intensity = cap ? 0.7 : 1
        if let g = t.glow { m.emission.contents = g; m.multiply.contents = nil; m.emission.intensity = glowPower }
        for p in [m.diffuse, m.normal, m.roughness, m.emission] { p.wrapS = .repeat; p.wrapT = .repeat; p.mipFilter = .linear; p.maxAnisotropy = 8 }
        if t.glow != nil { // tint the glow and let it breathe
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float3 glowColor;
            #pragma body
            float pulse = 0.75 + 0.25 * sin(scn_frame.time * 1.7 + _surface.diffuseTexcoord.x * 9.0);
            _surface.emission.rgb = _surface.emission.r * glowColor * pulse;
            """]
            m.setValue(NSValue(scnVector3: SCNVector3(linear(rgb(glow)))), forKey: "glowColor")
        }
        return m
    }
}
