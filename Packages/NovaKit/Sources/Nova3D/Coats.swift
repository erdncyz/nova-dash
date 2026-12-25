import Foundation
import NovaCore
import simd

/// Colour patterns. Every painter gets a surface point, its normal and the part it belongs to.
extension Animals {
    typealias Painter = (V3, V3, Int) -> V3

    /// Fine hair streaks and soft shading in the creases.
    private static func hair(_ col: V3, _ p: V3, _ n: V3, _ strength: Float = 1) -> V3 {
        let streak = noise(p * V3(22, 60, 60)) * 0.6 + noise(p * V3(50, 130, 130)) * 0.4
        let under = 0.86 + 0.14 * step(-0.9, 0.35, n.y)
        return col * (1 + (streak - 0.5) * 0.16 * strength) * under
    }
    /// Stripe strength 0...1 along `t`, with wavy, tapering bands.
    private static func stripes(_ t: Float, _ p: V3, width: Float = 0.45, wobble: Float = 1.6) -> Float {
        let v = sin(t + (noise(p * 7) - 0.5) * wobble)
        return step(1 - width * 1.15, 1 - width * 0.8, v)
    }

    static func catCoat(_ c: CharDef, _ q: Quad) -> Painter {
        let look = c.look, base = rgb(c.color), dark = rgb(c.accent), h = q.head, R = q.headR
        let cream = look == .panther ? rgb(0x3b3b4e) : look == .tiger || look == .cheetah || look == .lion ? rgb(0xfff3dc) : look == .ginger || look == .boots ? rgb(0xfff0d8) : look == .tabby ? rgb(0xe9e3da) : rgb(0xffffff)
        let pink = look == .panther ? rgb(0x57576e) : rgb(0xf6a3ab)
        let bodyY = q.legLen + 0.075
        return { p, n, tag in
            var col = base
            let d = p - h, onHead = tag == Tag.head || tag == Tag.cheek || tag == Tag.face || tag == Tag.muzzle
            // light underside
            let belly = step(0.0, -0.75, n.y) * step(bodyY + 0.02, bodyY - 0.07, p.y) * (tag == Tag.body || tag == Tag.belly ? 1 : 0)
            let bib = (tag == Tag.body && n.x > 0.2 ? step(0.25, 0.75, n.x) * step(0.14, 0.04, abs(p.z)) : 0)
            var light = max(belly, bib)
            if tag == Tag.muzzle { light = step(-R.y * 0.02, -R.y * 0.16, d.y) }
            if tag == Tag.cheek { light = step(-R.y * 0.2, -R.y * 0.45, d.y) * step(0.02, 0.12, d.x) }
            if tag == Tag.head || tag == Tag.face { light = step(-R.y * 0.4, -R.y * 0.7, d.y) * step(0, 0.1, d.x) }

            var mark: Float = 0
            switch look {
            case .tabby, .tiger, .ginger:
                let bold: Float = look == .tiger ? 0.5 : look == .tabby ? 0.4 : 0.36
                if onHead {
                    // bars on the forehead, streaks on the cheeks
                    let up = step(0.02, 0.12, d.y)
                    mark = up * step(-0.03, 0.06, d.x + 0.12) * step(1 - bold, 1 - bold + 0.2, cos(p.z * 62)) * step(0.13, 0.09, abs(p.z))
                    mark = max(mark, step(0.09, 0.15, abs(p.z)) * step(0.16, 0.06, d.x) * stripes(d.y * 52 + abs(p.z) * 16, p, width: bold, wobble: 1.2))
                } else if tag == Tag.tail || tag == Tag.tailTip {
                    mark = stripes(length(p - q.tail[0]) * 48, p, width: 0.55, wobble: 0.6)
                } else if tag == Tag.leg {
                    mark = stripes(p.y * 62, p, width: bold, wobble: 1) * step(0.09, 0.15, p.y)
                } else if tag == Tag.body || tag == Tag.belly {
                    mark = stripes(p.x * 44 + abs(p.z) * 10, p, width: bold + 0.05) * step(bodyY - 0.11, bodyY - 0.02, p.y)
                    mark = max(mark, step(0.022, 0.012, abs(p.z)) * step(0.5, 0.9, n.y) * (look == .ginger ? 0.6 : 1))
                }
                if tag == Tag.tailTip, look == .tabby || look == .tiger { mark = max(mark, step(0.8, 0.84, p.y)) }
                if tag == Tag.tailTip, look == .ginger { light = step(0.79, 0.83, p.y); mark *= 1 - light }
                if look == .ginger { mark *= 0.75 }
            case .cheetah:
                let s = spots(p * 21, 5)
                mark = step(0.36, 0.29, s.d) * (n.y < -0.65 ? 0 : 1)
                if onHead { let t = spots(p * 30, 9); mark = step(0.34, 0.27, t.d) * step(0.13, 0.05, d.x - (d.y > 0.06 ? 0.08 : 0)) }
                // tear lines
                if onHead, d.x > 0.1 { let z = abs(p.z), line = abs(z - (0.052 + max(0, -d.y) * 0.32)); mark = max(mark * 0.2, step(0.013, 0.007, line) * step(0.06, 0.03, d.y) * step(-0.145, -0.12, d.y)) }
                if tag == Tag.tailTip { mark = stripes(p.y * 55, p, width: 0.6, wobble: 0.3) }
                if tag == Tag.paw { mark = 0 }
            case .van:
                // auburn cap and tail on white
                if onHead { mark = step(0.05, 0.075, d.y + (noise(p * 14) - 0.5) * 0.05) * step(0.02, 0.045, abs(p.z) + d.x * -0.12) }
                if tag == Tag.tail || tag == Tag.tailTip { mark = 0.55 + 0.45 * stripes(length(p - q.tail[0]) * 30, p, width: 0.6) }
                if tag == Tag.ear { mark = 1 }
            case .boots:
                if onHead { mark = 0.8 * step(0.04, 0.1, d.y) * step(0.55, 0.75, cos(p.z * 58)) * step(0.13, 0.09, abs(p.z)) }
                if tag == Tag.tail { mark = 0.6 * stripes(length(p - q.tail[0]) * 42, p, width: 0.5) }
                if tag == Tag.tailTip { light = 1 }
            case .panther:
                let s = spots(p * 15, 2)
                mark = -0.35 * step(0.12, 0.05, abs(s.d - 0.3)) * (onHead ? 0.3 : 1)
            default: break
            }
            let ink = look == .boots ? rgb(0xb06a28) : dark
            if mark > 0 { col = blend(col, ink, mark * (1 - light * 0.85)) } else if mark < 0 { col = blend(col, rgb(0x14141d), -mark * 2) }
            if look == .lion, tag == Tag.mane {
                light = 0
            }
            if look == .lion, tag == Tag.mane || tag == Tag.head || tag == Tag.cheek {
                // golden near the face, chestnut towards the tips
                let r = length(V2(d.y + 0.02, d.z)), m = max(step(0.2, 0.235, r + (noise(p * 20) - 0.5) * 0.03), step(0.02, -0.03, d.x)) * (tag == Tag.mane ? 1 : step(0.19, 0.225, r))
                col = blend(col, blend(rgb(0xd98a34), rgb(0x84421a), step(0.24, 0.40, r + (noise(p * V3(12, 30, 30)) - 0.5) * 0.12)), tag == Tag.mane && onHead == false && d.y < -0.3 ? 1 : m)
                if d.x < -0.5 { col = rgb(0x84421a) }
            }
            col = blend(col, cream, light)
            if tag == Tag.paw { let white = look == .tabby || look == .ginger || look == .van; col = white ? blend(col, cream, step(0.11, 0.07, p.y)) : col }
            if tag == Tag.ear {
                let inner = step(0.35, 0.75, n.x) * step(0, 0.02, (p.x - (h.x - 0.03)))
                col = blend(look == .cheetah || look == .tiger ? blend(col, dark, step(0.2, -0.3, n.x)) : col, pink, inner * 0.9)
                return hair(col, p, n, 0.5)
            }
            return hair(col, p, n, look == .lion && tag == Tag.mane ? 3 : 1)
        }
    }

    static func dogCoat(_ c: CharDef, _ q: Quad) -> Painter {
        let look = c.look, base = rgb(c.color), dark = rgb(c.accent), h = q.head, R = q.headR, bodyY = q.legLen + 0.075
        return { p, n, tag in
            var col = base
            let d = p - h, onHead = tag == Tag.head || tag == Tag.cheek || tag == Tag.face || tag == Tag.muzzle
            let belly = step(0.0, -0.7, n.y) * (tag == Tag.body || tag == Tag.belly ? 1 : 0)
            switch look {
            case .kangal:
                col = blend(col, rgb(0xfaeed2), belly)
                col = blend(col, rgb(0xc9a86e), step(0.4, 1, n.y) * 0.45)
                if onHead {
                    let mask = max(tag == Tag.muzzle ? step(-0.02, 0.05, d.x - 0.1) : 0, step(0.115, 0.075, length(V2(abs(p.z) - 0.1, d.y - 0.03))) * step(0.05, 0.1, d.x))
                    col = blend(col, rgb(0x352a24), mask * 0.94)
                }
                if tag == Tag.ear { col = rgb(0x352a24) }
                if tag == Tag.tail || tag == Tag.tailTip { col = blend(col, rgb(0x6a5236), step(0.3, 0.9, noise(p * 9)) * 0.4) }
                if tag == Tag.paw { col = rgb(0xfaeed2) }
            case .dalmatian:
                let k: Float = onHead ? 14 : tag == Tag.leg || tag == Tag.paw ? 17 : 10.5
                let s = spots(p * k, 11)
                col = blend(rgb(0xfbfaf7), rgb(0x1d1b22), step(0.27 + 0.13 * s.r, 0.17 + 0.13 * s.r, s.d))
                if tag == Tag.ear { col = blend(rgb(0x1d1b22), rgb(0xfbfaf7), step(0.75, 0.8, noise(p * 13))) }
                if tag == Tag.muzzle, d.x > 0.2 { col = blend(col, rgb(0xfbfaf7), 0.8) }
            case .greyhound:
                col = blend(col, rgb(0xf2f3f7), max(belly, tag == Tag.body && n.x > 0.3 ? step(0.12, 0.03, abs(p.z)) : 0))
                col = blend(col, rgb(0x8a8f9e), step(0.3, 0.95, n.y) * 0.55 * (onHead ? 0.5 : 1))
                if onHead { col = blend(col, rgb(0xf2f3f7), step(0.03, 0.015, abs(p.z)) * step(0, 0.05, d.x) + (tag == Tag.muzzle ? step(-0.03, -0.07, d.y) : 0)) }
                if tag == Tag.ear { col = rgb(0x7c808c) }
                if tag == Tag.paw { col = rgb(0xf2f3f7) }
            default: // dachshund: warm chestnut with tan points
                let tan = rgb(0xd9924e)
                col = blend(col, rgb(0x7a3a1c), step(0.2, 0.95, n.y) * 0.5)
                col = blend(col, tan, max(belly * 0.8, tag == Tag.paw ? 1 : tag == Tag.leg ? step(0.12, 0.07, p.y) : 0))
                if tag == Tag.muzzle { col = blend(col, tan, step(-R.y * 0.1, -R.y * 0.35, d.y) * 0.9) }
                if tag == Tag.face { col = blend(col, tan, 0.85 * step(0.07, 0.03, length(V2(abs(p.z) - 0.07, d.y - 0.1)))) }
                if tag == Tag.body, n.x > 0.35 { col = blend(col, tan, step(0.05, 0.02, abs(abs(p.z) - 0.06)) * step(bodyY + 0.05, bodyY, p.y)) }
                if tag == Tag.ear { col = dark }
            }
            return hair(col, p, n, look == .kangal ? 1.8 : 0.8)
        }
    }

    static func monkeyCoat(_ c: CharDef, head h: V3, R: Float) -> Painter {
        let look = c.look, base = rgb(c.color), skin = look == .gorilla ? rgb(0x5b5b69) : rgb(c.accent)
        return { p, n, tag in
            var col = base
            let d = p - h
            switch look {
            case .lemur:
                if tag == Tag.tail { col = sin(length(p - V3(-0.15, 0.32, 0)) * 34 + p.y * 14) > 0 ? rgb(0x1e1e28) : rgb(0xf6f6fa) }
                if tag == Tag.belly || tag == Tag.body { col = blend(col, rgb(0xf6f6fa), step(0.1, 0.6, n.x)) }
                if tag == Tag.head {
                    let face = step(0.0, 0.35, n.x)
                    col = blend(col, rgb(0xf8f8fb), face)
                    let z = abs(p.z)
                    col = blend(col, rgb(0x1c1c26), step(0.108, 0.088, length(V2(z - 0.1, d.y - 0.025))) * step(0.05, 0.1, d.x))
                    col = blend(col, rgb(0x55555f), step(R * 0.55, R * 0.72, d.y))
                }
                if tag == Tag.muzzle { col = blend(rgb(0xf8f8fb), rgb(0x1c1c26), step(R * 0.95, R * 1.15, d.x)) }
                if tag == Tag.paw { col = rgb(0x2a2a34) }
                if tag == Tag.ear || tag == Tag.tuft { col = rgb(0xf6f6fa) }
                return hair(col, p, n, 1.2)
            default:
                if tag == Tag.face || tag == Tag.muzzle { col = skin }
                if tag == Tag.muzzle { col = blend(skin, rgb(look == .gorilla ? 0x6e6e7c : 0xfadfc0), 0.4) }
                if tag == Tag.face { col = skin }
                if tag == Tag.head { col = blend(base, skin, step(0.11, 0.09, length(V2(abs(p.z) - 0.075, d.y - 0.035))) * step(0.08, 0.14, d.x)) }
                if tag == Tag.cheek { col = blend(rgb(0xb5623a), rgb(0x8a4a30), noise(p * 16)) }
                if tag == Tag.ear { col = blend(base, skin, step(0.1, 0.5, n.x)); if look != .gorilla { col = skin * (0.9 + 0.1 * n.x) } }
                if tag == Tag.paw { col = blend(skin, look == .gorilla ? rgb(0x3a3a46) : skin, 0.6) }
                if tag == Tag.belly || tag == Tag.body {
                    let front = step(0.45, 0.8, n.x)
                    col = blend(col, look == .gorilla ? rgb(0x4e4e5c) : look == .orangutan ? rgb(0xe08a4c) : rgb(0xc99a70), front * (look == .chimp ? 0.8 : 0.6))
                    if look == .gorilla { col = blend(col, rgb(0xb4b8c8), step(0.1, -0.5, n.x) * step(-0.1, 0.1, p.y - 0.3)) } // silver back
                }
                if tag == Tag.tuft { col = blend(base, rgb(0xf08a3a), 0.35) }
                let bare = tag == Tag.face || tag == Tag.muzzle || tag == Tag.paw || (tag == Tag.ear && look != .gorilla)
                return hair(col, p, n, bare ? 0.15 : look == .orangutan ? 2.2 : 1.3)
            }
        }
    }

    static func snakeCoat(_ c: CharDef) -> Painter {
        let look = c.look, base = rgb(c.color), dark = rgb(c.accent), h = V3(0.225, 0.655, 0)
        let belly = blend(base, rgb(0xfff2cc), 0.75)
        return { p, n, tag in
            // position along the body, and angle around it
            let neck = p.x > 0.02 && p.y > 0.11, s = neck ? 0.06 + p.y : p.x
            let up = neck ? -n.x : n.y
            var col = base, mark: Float = 0
            let onBody = tag == Tag.body || tag == Tag.hood, side = abs(p.z)
            if onBody {
                switch look {
                case .cobra: mark = step(0.4, 0.6, sin(s * 46)) * step(-0.3, 0, up)
                case .python:
                    let u = s * 24, w = abs(sin(u)), v = 1 - side * 9
                    mark = step(0.42, 0.55, w * 0.75 + v * 0.35 + (noise(p * 12) - 0.5) * 0.25) * step(-0.35, 0.05, up)
                    if mark > 0.95, step(0.9, 0.97, w * 0.75 + v * 0.35) > 0.5 { col = blend(rgb(0xc8b85a), base, 0.3); mark = 0 }
                case .viper: mark = step(0.05, -0.02, side - 0.045 - 0.028 * (abs((s * 7).truncatingRemainder(dividingBy: 1)) * 2 - 1).magnitude) * step(0, 0.25, up)
                default:
                    let k = abs(((s + 2) * 7).truncatingRemainder(dividingBy: 1) - 0.5) * 2, diamond = k + side * 13
                    mark = step(0.95, 0.86, diamond) * step(-0.2, 0.1, up)
                    if diamond < 0.42 { col = blend(rgb(0xeacb98), base, 0.3); mark = 0 }
                }
            }
            col = blend(col, dark, mark * 0.92)
            if look == .cobra, tag == Tag.hood {
                if n.x < -0.2 { // spectacles on the back of the hood
                    let q = V2(side - 0.085, p.y - 0.47); col = blend(base, rgb(0x2a1a08), step(0.018, 0.008, abs(length(q) - 0.042))); col = blend(col, rgb(0xfff0c0), step(0.026, 0.016, length(q)))
                } else { col = blend(belly, base, step(0.13, 0.19, side)); col = blend(col, dark, step(0.6, 0.8, sin(p.y * 90)) * 0.35 * step(0.14, 0.1, side)) }
            }
            // belly scales
            let under = step(-0.3, -0.62, up)
            if onBody, tag != Tag.hood { col = blend(col, belly * (0.93 + 0.07 * sin(s * 160)), under) }
            if tag == Tag.head || tag == Tag.muzzle || tag == Tag.face {
                let d = p - h
                col = blend(base, belly, step(-0.045, -0.075, d.y))
                if look == .python || look == .rattle { col = blend(col, dark, step(0.02, 0.01, abs(side - 0.1 - d.x * -0.15)) * step(0.05, 0, d.x) * step(-0.03, 0, d.y)) }
                if look == .viper { col = blend(col, dark, step(0.03, 0.02, abs(side - (0.09 - d.x * 0.45))) * step(0.0, 0.05, d.y) * step(0.13, 0.08, d.x)) }
                if look == .python { col = blend(col, dark, step(0.06, 0.03, side) * step(0.05, 0.09, d.y) * 0.8) }
            }
            if tag == Tag.tuft { col = blend(base, rgb(0xfff2cc), 0.4) }
            // scale pattern
            let sc = spots(p * 48, 3)
            return col * (0.9 + 0.16 * step(0.55, 0.15, sc.d)) * (0.85 + 0.15 * step(-0.9, 0.2, n.y))
        }
    }
}
typealias V2 = SIMD2<Float>
