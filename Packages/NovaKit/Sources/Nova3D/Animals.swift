import Foundation
import NovaCore
import simd

/// Part tags the painters look at.
enum Tag { static let body = 0, belly = 1, head = 2, muzzle = 3, ear = 4, leg = 5, paw = 6, tail = 7, tailTip = 8, mane = 9, cheek = 10, face = 11, tuft = 12, hood = 13
    static let nose = 20, collar = 21, tagMetal = 22, boot = 23, bootCuff = 24, hat = 25, hatBand = 26, feather = 27, cape = 28, belt = 29, claw = 30, rattle = 31, tongue = 32 }

public enum Animals {
    static func sculpt(_ c: CharDef) -> Sculpt {
        switch c.family {
        case .cat: cat(c)
        case .dog: dog(c)
        case .monkey: monkey(c)
        case .snake: snake(c)
        }
    }

    // MARK: Four legs

    struct Quad {
        var legLen: Float = 0.27, legR: Float = 0.062, pawR: Float = 0.078
        var rear: Float = -0.27, front: Float = 0.11, chestR: Float = 0.165, hipR: Float = 0.16, waist: Float = 0.145, width: Float = 1
        var head = V3(0.27, 0.70, 0), headR = V3(0.25, 0.235, 0.265)
        var tail: [V3] = [V3(-0.40, 0.40, 0), V3(-0.53, 0.47, 0), V3(-0.60, 0.61, 0), V3(-0.57, 0.76, 0), V3(-0.49, 0.86, 0)]
        var tailR: (Float, Float) = (0.055, 0.045)
        var legZ: Float = 0.095
    }

    /// Skeleton, trunk, legs and tail shared by cats and dogs.
    private static func quad(_ q: Quad) -> Sculpt {
        let s = Sculpt(), y = q.legLen + 0.075
        s.joint("root", nil, (q.rear + q.front) / 2, y)
        s.joint("hips", "root", q.rear + 0.04, y)
        s.joint("chest", "root", q.front - 0.06, y + 0.02)
        s.joint("head", "chest", q.front + 0.06, y + 0.15)
        s.both { z, n in
            s.joint("ear" + n, "head", q.head.x - 0.02, q.head.y + q.headR.y * 0.72, z * q.headR.z * 0.62)
            for (leg, x, parent) in [("fore", q.front, "chest"), ("hind", q.rear, "hips")] as [(String, Float, String)] {
                let back = leg == "hind"
                s.joint(leg + n, parent, x, q.legLen + 0.02, z * q.legZ)
                s.joint(leg + "Low" + n, leg + n, x + (back ? -0.035 : 0.005), q.legLen * 0.5, z * q.legZ)
            }
        }
        for i in 0..<q.tail.count - 1 { s.joint("tail\(i)", i == 0 ? "hips" : "tail\(i - 1)", q.tail[i].x, q.tail[i].y, q.tail[i].z) }

        // trunk
        let w = q.width
        s.ball(.fur, "hips", V3(q.rear + 0.02, y + 0.005, 0), V3(0.17, q.hipR, q.hipR * w), blend: 0)
        s.ball(.fur, "root", V3((q.rear + q.front) / 2, y + 0.005, 0), V3(0.22, q.waist, q.waist * w * 1.02), blend: 0.1, tag: Tag.belly)
        s.ball(.fur, "chest", V3(q.front + 0.01, y + 0.025, 0), V3(0.17, q.chestR * 1.06, q.chestR * w), blend: 0.1)
        s.cone(.fur, "chest", V3(q.front + 0.05, y + 0.07, 0), V3(q.head.x - 0.05, q.head.y - 0.1, 0), 0.13, 0.14, blend: 0.09)
        // legs
        s.both { z, n in
            for (leg, x) in [("fore", q.front), ("hind", q.rear)] {
                let back = leg == "hind", hip = s.at(leg + n), knee = s.at(leg + "Low" + n), foot = V3(x + 0.012, 0.05, z * q.legZ)
                if back { s.ball(.fur, leg + n, hip + V3(0.01, 0.015, 0), V3(0.1, 0.115, 0.07), blend: 0.07, tag: Tag.leg) }
                else { s.ball(.fur, leg + n, hip + V3(0, 0.02, 0), V3(0.075, 0.1, 0.062), blend: 0.07, tag: Tag.leg) }
                s.cone(.fur, leg + n, hip, knee, q.legR * 1.12, q.legR, blend: 0.05, tag: Tag.leg)
                s.cone(.fur, leg + "Low" + n, knee, foot + V3(0, 0.02, 0), q.legR, q.legR * 0.92, blend: 0.02, tag: Tag.leg)
                s.ball(.fur, leg + "Low" + n, foot + V3(0.022, 0, 0), V3(q.pawR * 1.12, 0.052, q.pawR), blend: 0.035, tag: Tag.paw)
                for k in -1...1 { s.ball(.fur, leg + "Low" + n, foot + V3(0.022 + q.pawR * (k == 0 ? 0.86 : 0.72), -0.008, Float(k) * q.pawR * 0.52), V3(0.034, 0.034, 0.03), blend: 0.014, tag: Tag.paw) }
            }
        }
        // tail
        for i in 0..<q.tail.count - 1 {
            let n = Float(q.tail.count - 1), r = { (k: Float) in q.tailR.0 + (q.tailR.1 - q.tailR.0) * k / n }
            s.cone(.fur, "tail\(i)", q.tail[i], q.tail[i + 1], r(Float(i)), r(Float(i + 1)), blend: i == 0 ? 0.05 : 0.012, tag: i == q.tail.count - 2 ? Tag.tailTip : Tag.tail)
        }
        // skull
        s.ball(.fur, "head", q.head, q.headR, blend: 0.07, tag: Tag.head)
        s.headTop = V3(q.head.x - 0.02, q.head.y + q.headR.y, 0)
        return s
    }

    private static func collar(_ s: Sculpt, _ q: Quad, _ color: Int, r: Float = 0.158, badge: Bool = true) {
        let c = V3(q.front + 0.105, q.legLen + 0.205, 0), ax = V3(0.55, 0.83, 0)
        s.ring(.cloth, "chest", c, r, 0.026, axis: ax, squash: 1.25, tag: Tag.collar)
        if badge { s.ball(.metal, "chest", c + V3(r * 0.86 + 0.018, -r * 0.62 - 0.03, 0), V3(0.034, 0.036, 0.036), blend: 0, tag: Tag.tagMetal) }
        s.paint[.cloth] = { p, _, t in rgb(color) * (0.92 + 0.08 * noise(p * 60)) }
        s.paint[.metal] = { _, _, _ in rgb(0xffcf4a) }
    }

    private static func cat(_ c: CharDef) -> Sculpt {
        var q = Quad()
        let look = c.look, big = look == .lion || look == .tiger || look == .panther
        if big { q.chestR = 0.18; q.hipR = 0.168; q.legR = 0.07; q.pawR = 0.088; q.waist = 0.15 }
        if look == .cheetah { q.legLen = 0.32; q.legR = 0.053; q.pawR = 0.07; q.waist = 0.118; q.hipR = 0.14; q.head = V3(0.28, 0.74, 0); q.headR = V3(0.225, 0.215, 0.24) }
        if look == .van { q.tailR = (0.07, 0.085) }
        if look == .panther { q.headR = V3(0.24, 0.222, 0.262) }
        if look == .lion { q.tail = [V3(-0.40, 0.40, 0), V3(-0.54, 0.42, 0), V3(-0.64, 0.52, 0), V3(-0.68, 0.66, 0), V3(-0.65, 0.78, 0)]; q.tailR = (0.04, 0.03) }
        let s = quad(q), h = q.head, R = q.headR
        // cheeks, muzzle, chin
        s.both { z, _ in
            s.ball(.fur, "head", h + V3(R.x * 0.42, -R.y * 0.38, z * R.z * 0.56), V3(0.12, 0.1, 0.105), blend: 0.07, tag: Tag.cheek)
            s.ball(.fur, "head", h + V3(R.x * 0.9, -R.y * 0.36, z * 0.048), V3(0.075, 0.057, 0.066), blend: 0.03, tag: Tag.muzzle)
            if look == .tiger || look == .van || look == .boots { // fluffy cheeks
                for k in 0..<3 { let a = Float(k) * 0.55; s.cone(.fur, "head", h + V3(0.03, -0.09 + Float(k) * 0.035, z * R.z * 0.8), h + V3(-0.05, -0.17 + sin(a) * 0.12, z * (R.z + 0.075)), 0.05, 0.012, blend: 0.05, tag: Tag.cheek) }
            }
        }
        s.ball(.fur, "head", h + V3(R.x * 0.82, -R.y * 0.58, 0), V3(0.065, 0.045, 0.06), blend: 0.035, tag: Tag.muzzle)
        s.cone(.fur, "head", h + V3(R.x * 0.72, 0.0, 0), h + V3(R.x * 0.98, -R.y * 0.2, 0), 0.052, 0.036, blend: 0.06, tag: Tag.face)
        // ears
        s.both { z, n in
            if look == .lion || look == .cheetah || look == .panther || look == .tiger {
                let r: Float = look == .lion ? 0.082 : 0.078, e = h + V3(-0.02, R.y * 0.83, z * R.z * 0.68)
                s.ball(.fur, "ear" + n, e, V3(0.042, r, r), blend: 0.04, tag: Tag.ear, rot: simd_quatf(angle: z * -0.25, axis: V3(0, 1, 0)))
                s.ball(.fur, "ear" + n, e + V3(0.045, 0.008, 0), V3(0.035, r * 0.62, r * 0.62), blend: 0.03, tag: Tag.ear, cut: true)
            } else {
                let a = h + V3(-0.02, R.y * 0.62, z * R.z * 0.55), b = h + V3(-0.035, R.y * 1.52, z * R.z * 0.83)
                s.blade(.fur, "ear" + n, a, b, 0.112, 0.016, flat: 0.5, facing: V3(1, 0, z * 0.35), blend: 0.035, tag: Tag.ear)
                s.blade(.fur, "ear" + n, a + V3(0.066, 0.045, 0), b + V3(0.04, -0.06, 0), 0.066, 0.008, flat: 0.5, facing: V3(1, 0, z * 0.35), blend: 0.02, tag: Tag.ear, cut: true)
            }
        }
        // mane
        if look == .lion {
            for ringN in 0..<4 {
                let n = 13 - ringN, rr = 0.262 - Float(ringN) * 0.022, x = 0.045 - Float(ringN) * 0.085
                for i in 0..<n {
                    let a = (Float(i) + Float(ringN) * 0.5) / Float(n) * 2 * .pi, d = V3(0, cos(a), sin(a)), side = V3(0, -sin(a), cos(a))
                    let len: Float = 0.075 + 0.02 * hash(SIMD3(i, ringN, 3)) + (d.y < -0.2 ? 0.05 : 0)
                    let c0 = h + V3(x, -0.012, 0) + d * rr * 0.8, c1 = h + V3(x - 0.05, -0.025, 0) + d * (rr + len * 0.55), c2 = c1 + V3(-0.055, -0.012, 0) + d * len * 0.55 + side * 0.028
                    s.cone(.fur, "head", c0, c1, 0.1, 0.07, blend: 0.035, tag: Tag.mane)
                    s.cone(.fur, "head", c1, c2, 0.07, 0.024, blend: 0.02, tag: Tag.mane)
                }
            }
            s.ball(.fur, "chest", V3(q.front + 0.1, q.legLen + 0.16, 0), V3(0.12, 0.17, 0.13), blend: 0.06, tag: Tag.mane)
            let t = q.tail.last!
            s.ball(.fur, "tail3", t, V3(0.06, 0.075, 0.06), blend: 0.02, tag: Tag.mane)
            s.cone(.fur, "tail3", t, t + V3(0.03, 0.13, 0), 0.05, 0.008, blend: 0.03, tag: Tag.mane)
        }
        s.ball(.gloss, "head", h + V3(R.x * 1.16, -R.y * 0.16, 0), V3(0.024, 0.021, 0.033), blend: 0, tag: Tag.nose)
        s.both { z, _ in s.cone(.gloss, "head", h + V3(R.x * 1.155, -R.y * 0.16, z * 0.017), h + V3(R.x * 1.15, -R.y * 0.21, 0), 0.016, 0.014, blend: 0.015, tag: Tag.nose) }
        let mx = h.x + R.x * 1.2, my = h.y - R.y * 0.36
        let dark = look == .panther ? 0x11111a : shade3(c.color, 0.32)
        s.line("head", [V3(mx, my + 0.03, 0), V3(mx, my - 0.02, 0)], 0.0065, dark)
        s.both { z, _ in s.line("head", [V3(mx, my - 0.02, 0), V3(mx, my - 0.05, z * 0.045), V3(mx - 0.03, my - 0.035, z * 0.095)], 0.0065, dark) }
        s.whiskers(h + V3(R.x * 1.08, -R.y * 0.37, 0.085), look == .panther ? 0x9a9ab8 : 0xffffff)

        let iris = look == .panther ? 0xffd23a : big ? 0xe0a020 : look == .cheetah ? 0xd08a20 : look == .boots ? 0x3fb56a : 0x62cf5a
        s.both { z, _ in s.eyes.append(Eye(at: h + V3(R.x * 0.66, R.y * 0.13, z * R.z * 0.42), radius: 0.082, yaw: z * 0.36, iris: look == .van ? (z > 0 ? 0x38a8ff : 0xf2b630) : iris, slit: !big && look != .cheetah, lid: look == .van ? 0xf3e2d2 : look == .panther ? 0x3a3a4c : shade3(c.color, 0.82), lidOpen: big ? 0.72 : 0.9)) }

        if look == .boots { boots(s, q, c) } else if look != .lion { collar(s, q, look == .panther ? 0xffc93a : look == .tiger || look == .cheetah ? 0xe8455a : 0x25b8e8, r: q.chestR * 0.93) }
        s.paint[.gloss] = { _, _, _ in rgb(look == .panther ? 0x3a3a48 : look == .van ? 0xff9db0 : look == .tiger || look == .lion ? 0xc9606a : 0xf0808f) }
        s.paint[.fur] = catCoat(c, q)
        return s
    }

    private static func boots(_ s: Sculpt, _ q: Quad, _ c: CharDef) {
        // cape over the back
        let y = q.legLen + 0.075
        s.ball(.cloth, "chest", V3(q.front - 0.03, y + 0.055, 0), V3(0.16, 0.165, 0.19), blend: 0, tag: Tag.cape)
        s.ball(.cloth, "root", V3(q.rear + 0.16, y + 0.06, 0), V3(0.2, 0.145, 0.2), blend: 0.08, tag: Tag.cape)
        s.ball(.cloth, "root", V3(-0.08, y - 0.16, 0), V3(0.5, 0.17, 0.3), blend: 0.02, tag: Tag.cape, cut: true)
        s.both { z, n in
            for (leg, x) in [("fore", q.front), ("hind", q.rear)] {
                let b = leg + "Low" + n, f = V3(x + 0.012, 0.05, z * q.legZ)
                s.cone(.cloth, b, f + V3(-0.004, 0.02, 0), f + V3(-0.004, 0.105, 0), 0.088, 0.092, blend: 0.02, tag: Tag.boot)
                s.ball(.cloth, b, f + V3(0.045, 0.0, 0), V3(0.128, 0.066, 0.1), blend: 0.04, tag: Tag.boot)
                s.ring(.cloth, b, f + V3(-0.004, 0.122, 0), 0.084, 0.03, axis: V3(0, 1, 0), tag: Tag.bootCuff)
            }
        }
        s.ring(.cloth, "chest", V3(q.front + 0.1, q.legLen + 0.2, 0), 0.158, 0.034, axis: V3(0.55, 0.83, 0), tag: Tag.cape)
        s.ball(.metal, "chest", V3(q.front + 0.255, q.legLen + 0.1, 0), V3(0.028, 0.036, 0.036), blend: 0, tag: Tag.belt)
        // hat
        let h = q.head, top = h + V3(-0.045, q.headR.y * 0.8, 0), tilt = simd_quatf(angle: 0.2, axis: V3(0, 0, 1)) * simd_quatf(angle: 0.1, axis: V3(1, 0, 0))
        s.ball(.cloth, "head", top, V3(0.29, 0.032, 0.3), blend: 0, tag: Tag.hat, rot: tilt)
        s.ball(.cloth, "head", top + V3(-0.02, 0.07, 0), V3(0.155, 0.13, 0.16), blend: 0.04, tag: Tag.hat, rot: tilt)
        s.ring(.metal, "head", top + V3(-0.005, 0.045, 0), 0.153, 0.016, axis: tilt.act(V3(0, 1, 0)), squash: 1.6, tag: Tag.hatBand)
        for i in 0..<7 { // feather
            let t = Float(i) / 6, a = top + V3(-0.02 - 0.2 * t, 0.06 + 0.2 * sin(t * 2.2), 0.15 + 0.05 * t), b = top + V3(-0.06 - 0.24 * t, 0.075 + 0.2 * sin(t * 2.2 + 0.3), 0.155 + 0.05 * t)
            s.blade(.skin, "head", a, b, 0.045 * (1.15 - 0.7 * t), 0.04 * (1.1 - 0.75 * t), flat: 0.35, facing: V3(0, 0, 1), blend: 0.03, tag: Tag.feather)
        }
        s.paint[.skin] = { p, _, _ in blend(rgb(0xffffff), rgb(0xe9e4ff), noise(p * 30)) }
        s.paint[.metal] = { _, _, _ in rgb(0xffcf4a) }
        s.paint[.cloth] = { p, n, t in
            switch t {
            case Tag.boot: rgb(p.y < 0.022 ? 0x2c1a10 : 0x7c4a28) * (0.9 + 0.15 * noise(p * 24))
            case Tag.bootCuff: rgb(0xa86a3c)
            case Tag.cape: blend(rgb(c.accent), rgb(0x5a22a0), step(0.44, 0.30, p.y)) * (0.93 + 0.1 * noise(p * V3(9, 40, 9)))
            default: rgb(0x6a2fb0) * (0.93 + 0.1 * noise(p * 40))
            }
        }
    }

    static func shade3(_ c: Int, _ f: Float) -> Int {
        let v = rgb(c) * f * 255
        return Int(v.x) << 16 | Int(v.y) << 8 | Int(v.z)
    }

    // MARK: Dogs

    private static func dog(_ c: CharDef) -> Sculpt {
        var q = Quad()
        let look = c.look
        q.tail = [V3(-0.40, 0.42, 0), V3(-0.50, 0.50, 0), V3(-0.57, 0.60, 0), V3(-0.61, 0.70, 0), V3(-0.62, 0.79, 0)]
        q.tailR = (0.045, 0.024)
        q.headR = V3(0.215, 0.21, 0.225); q.head = V3(0.26, 0.71, 0)
        var muzzle: Float = 0.2, mr: (Float, Float) = (0.118, 0.092)
        switch look {
        case .kangal:
            q.chestR = 0.195; q.hipR = 0.18; q.waist = 0.17; q.legR = 0.073; q.pawR = 0.088; q.headR = V3(0.235, 0.225, 0.245); mr = (0.135, 0.108); muzzle = 0.18
            q.tail = [V3(-0.42, 0.46, 0), V3(-0.55, 0.56, 0), V3(-0.55, 0.71, 0), V3(-0.43, 0.76, 0), V3(-0.35, 0.68, 0)]; q.tailR = (0.062, 0.05)
        case .greyhound:
            q.legLen = 0.35; q.legR = 0.046; q.pawR = 0.062; q.waist = 0.098; q.hipR = 0.135; q.chestR = 0.165; q.width = 0.82; q.head = V3(0.28, 0.80, 0); q.headR = V3(0.18, 0.165, 0.17); muzzle = 0.265; mr = (0.09, 0.056)
            q.tail = [V3(-0.38, 0.46, 0), V3(-0.49, 0.44, 0), V3(-0.59, 0.46, 0), V3(-0.67, 0.53, 0), V3(-0.71, 0.62, 0)]; q.tailR = (0.034, 0.014)
        case .dachshund:
            q.legLen = 0.135; q.rear = -0.39; q.front = 0.17; q.legR = 0.06; q.pawR = 0.075; q.waist = 0.14; q.hipR = 0.145; q.chestR = 0.155; q.head = V3(0.33, 0.52, 0); q.headR = V3(0.2, 0.185, 0.2); muzzle = 0.24; mr = (0.1, 0.07)
            q.tail = [V3(-0.52, 0.25, 0), V3(-0.62, 0.30, 0), V3(-0.70, 0.38, 0), V3(-0.75, 0.47, 0), V3(-0.77, 0.56, 0)]; q.tailR = (0.04, 0.016)
        default: break
        }
        let s = quad(q), h = q.head, R = q.headR
        if look == .dachshund { s.ball(.fur, "root", V3(-0.11, q.legLen + 0.075, 0), V3(0.36, 0.138, 0.142), blend: 0.08, tag: Tag.belly) }
        // snout
        let m0 = h + V3(R.x * 0.45, -R.y * 0.28, 0), m1 = h + V3(R.x * 0.72 + muzzle, -R.y * 0.42, 0)
        s.cone(.fur, "head", m0, m1, mr.0, mr.1, blend: 0.07, tag: Tag.muzzle)
        s.both { z, _ in
            s.ball(.fur, "head", m1 + V3(-0.035, -0.022, z * mr.1 * 0.5), V3(0.085, mr.1 * 0.72, mr.1 * 0.62), blend: 0.035, tag: Tag.muzzle) // lips
            s.ball(.fur, "head", h + V3(R.x * 0.3, -R.y * 0.3, z * R.z * 0.55), V3(0.11, 0.1, 0.09), blend: 0.07, tag: Tag.cheek)
            s.ball(.fur, "head", h + V3(R.x * 0.66, R.y * 0.42, z * R.z * 0.36), V3(0.055, 0.035, 0.06), blend: 0.05, tag: Tag.face) // brow
        }
        s.cone(.fur, "head", m0 + V3(0.02, -0.07, 0), m1 + V3(-0.055, -mr.1 * 0.78, 0), 0.06, 0.05, blend: 0.03, tag: Tag.muzzle)
        s.both { z, n in
            let e = h + V3(-0.03, R.y * 0.62, z * R.z * 0.74)
            if look == .greyhound {
                s.blade(.fur, "ear" + n, e, e + V3(-0.17, 0.03, z * 0.055), 0.06, 0.014, flat: 0.42, facing: V3(0, 0.3, z), blend: 0.03, tag: Tag.ear)
            } else {
                let drop: Float = look == .dachshund ? 0.29 : look == .kangal ? 0.19 : 0.235
                s.blade(.fur, "ear" + n, e, e + V3(-0.015, -drop, z * 0.075), 0.062, look == .dachshund ? 0.092 : 0.078, flat: 0.36, facing: V3(0.15, 0.25, z), blend: 0.03, tag: Tag.ear)
            }
        }
        let nose = m1 + V3(mr.1 * 0.86, mr.1 * 0.52, 0)
        s.ball(.gloss, "head", nose, V3(0.038, 0.034, 0.048), blend: 0, tag: Tag.nose)
        let mx = m1.x + mr.1 * 1.15, my = m1.y - mr.1 * 0.12
        s.line("head", [V3(mx, my + 0.02, 0), V3(mx, my - 0.05, 0)], 0.0065, 0x1c1418)
        s.both { z, _ in s.line("head", [V3(mx, my - 0.05, 0), V3(mx - 0.045, my - 0.075, z * 0.05), V3(mx - 0.12, my - 0.055, z * 0.12), V3(mx - 0.19, my - 0.02, z * 0.15)], 0.0065, 0x1c1418) }
        if look != .greyhound { // happy tongue
            s.blade(.skin, "head", m1 + V3(mr.1 * 0.42, -mr.1 * 0.72, 0.012), m1 + V3(mr.1 * 0.62, -mr.1 * 0.72 - 0.085, 0.018), 0.034, 0.038, flat: 0.4, facing: V3(1, 0.1, 0), blend: 0, tag: Tag.tongue)
            s.paint[.skin] = { p, _, _ in blend(rgb(0xff7f9a), rgb(0xe85f80), noise(p * 30)) }
        }
        s.both { z, _ in s.eyes.append(Eye(at: h + V3(R.x * 0.62, R.y * 0.17, z * R.z * 0.45), radius: look == .greyhound ? 0.062 : 0.072, yaw: z * 0.4, iris: look == .greyhound ? 0xb87a30 : look == .dalmatian ? 0x4a90d8 : 0x7a4420, slit: false, lid: look == .kangal ? 0x3a302a : shade3(c.color, 0.8), lidOpen: look == .kangal ? 0.75 : 0.88)) }
        s.paint[.gloss] = { _, _, _ in rgb(0x1a1418) }
        var cq = q; if look == .dachshund { cq.front = q.front + 0.02 }
        collar(s, cq, look == .kangal ? 0x9a2020 : look == .greyhound ? 0x2f7bff : look == .dalmatian ? 0xe23a4e : 0x2fae6a, r: look == .greyhound ? 0.128 : look == .dachshund ? 0.142 : q.chestR * 0.9)
        if look == .kangal { // spiked collar
            for i in 0..<11 {
                let a = Float(i) / 11 * 2 * .pi, ax = normalize(V3(0.55, 0.83, 0)), u = normalize(cross(ax, V3(0, 0, 1))), v = V3(0, 0, 1), d = u * cos(a) + v * sin(a)
                let cc = V3(q.front + 0.105, q.legLen + 0.205, 0)
                s.cone(.metal, "chest", cc + d * (q.chestR * 0.9 + 0.02), cc + d * (q.chestR * 0.9 + 0.066), 0.018, 0.003, blend: 0)
            }
            s.paint[.metal] = { p, _, _ in rgb(0xd8dce6) }
        }
        s.paint[.fur] = dogCoat(c, q)
        return s
    }

    // MARK: Monkeys

    private static func monkey(_ c: CharDef) -> Sculpt {
        let s = Sculpt(), look = c.look, big = look == .gorilla
        let w: Float = big ? 1.28 : look == .orangutan ? 1.12 : look == .lemur ? 0.86 : 1, legLen: Float = look == .lemur ? 0.27 : 0.225
        let hipY = legLen + 0.05, neck = hipY + (big ? 0.27 : 0.235), head = V3(big ? 0.09 : 0.055, neck + (big ? 0.19 : 0.215), 0), R: Float = look == .lemur ? 0.205 : 0.225
        s.joint("root", nil, -0.02, hipY)
        s.joint("hips", "root", -0.02, hipY)
        s.joint("chest", "root", 0.0, hipY + 0.13)
        s.joint("head", "chest", 0.02, neck + 0.03)
        let arm: Float = big ? 0.235 : look == .orangutan ? 0.25 : 0.195
        s.both { z, n in
            s.joint("ear" + n, "head", head.x - 0.03, head.y, z * R)
            s.joint("hind" + n, "hips", 0, legLen, z * 0.085 * w)
            s.joint("hindLow" + n, "hind" + n, 0.02, legLen * 0.52, z * 0.095 * w)
            s.joint("fore" + n, "chest", 0.0, neck - 0.035, z * 0.15 * w)
            s.joint("foreLow" + n, "fore" + n, -0.02, neck - 0.035 - arm * 0.85, z * 0.235 * w)
        }
        let tail: [V3] = look == .lemur
            ? [V3(-0.15, 0.32, 0), V3(-0.30, 0.34, 0), V3(-0.43, 0.46, 0), V3(-0.47, 0.64, 0), V3(-0.43, 0.82, 0), V3(-0.33, 0.95, 0)]
            : [V3(-0.14, 0.29, 0), V3(-0.27, 0.27, 0), V3(-0.39, 0.33, 0), V3(-0.44, 0.45, 0), V3(-0.38, 0.55, 0), V3(-0.29, 0.52, 0)]
        let hasTail = !big && look != .orangutan
        if hasTail { for i in 0..<tail.count - 1 { s.joint("tail\(i)", i == 0 ? "hips" : "tail\(i - 1)", tail[i].x, tail[i].y) } }

        s.ball(.fur, "hips", V3(-0.02, hipY + 0.015, 0), V3(0.135, 0.125, 0.14 * w), blend: 0)
        s.ball(.fur, "root", V3(0.0, hipY + 0.085, 0), V3(0.14 * (big ? 1.15 : 1), 0.14, 0.142 * w), blend: 0.09, tag: Tag.belly)
        s.ball(.fur, "chest", V3(0.0, hipY + 0.17, 0), V3(big ? 0.175 : 0.128, big ? 0.15 : 0.125, 0.145 * w), blend: 0.09)
        s.cone(.fur, "chest", V3(0.0, neck - 0.03, 0), V3(head.x - 0.02, head.y - 0.1, 0), 0.09, 0.1, blend: 0.07)
        if big { s.both { z, n in s.ball(.fur, "fore" + n, s.at("fore" + n), V3(0.11, 0.1, 0.1), blend: 0.06) } }
        s.both { z, n in
            let hip = s.at("hind" + n), knee = s.at("hindLow" + n), foot = V3(0.02, 0.045, z * 0.095 * w), lr: Float = big ? 0.082 : look == .lemur ? 0.05 : 0.064
            s.cone(.fur, "hind" + n, hip + V3(-0.01, 0.02, 0), knee, lr * 1.25, lr, blend: 0.05, tag: Tag.leg)
            s.cone(.fur, "hindLow" + n, knee, foot + V3(-0.01, 0.02, 0), lr, lr * 0.85, blend: 0.02, tag: Tag.leg)
            s.ball(.fur, "hindLow" + n, foot + V3(0.035, -0.002, 0), V3(0.1, 0.044, 0.064), blend: 0.03, tag: Tag.paw)
            s.ball(.fur, "hindLow" + n, foot + V3(0.045, 0.004, -z * 0.055), V3(0.045, 0.028, 0.026), blend: 0.02, tag: Tag.paw)
            let sh = s.at("fore" + n), el = s.at("foreLow" + n), ar: Float = big ? 0.076 : look == .lemur ? 0.044 : 0.053
            let hand = el + V3(0.065, -arm * 0.78, z * 0.025)
            s.cone(.fur, "fore" + n, sh, el, ar * 1.12, ar, blend: 0.05, tag: Tag.leg)
            s.cone(.fur, "foreLow" + n, el, hand, ar * (big ? 1.15 : 1), ar * 0.88, blend: 0.02, tag: Tag.leg)
            s.ball(.fur, "foreLow" + n, hand + V3(0.01, -0.025, 0), V3(ar * 1.12, ar * 1.05, ar * 0.95), blend: 0.03, tag: Tag.paw)
            for k in 0..<3 { s.cone(.fur, "foreLow" + n, hand + V3(0.02 + Float(k - 1) * ar * 0.55, -0.055, 0), hand + V3(0.035 + Float(k - 1) * ar * 0.62, -0.09, -z * 0.012), 0.021, 0.018, blend: 0.012, tag: Tag.paw) }
            s.cone(.fur, "foreLow" + n, hand + V3(0.035, -0.015, -z * 0.02), hand + V3(0.07, -0.04, -z * 0.03), 0.02, 0.016, blend: 0.015, tag: Tag.paw)
            if look == .orangutan { // long shaggy hair on the arms
                for k in 0..<4 { let t = Float(k) / 4, p = simd_mix(sh, hand, V3(repeating: 0.15 + t * 0.7)); s.cone(.fur, t < 0.45 ? "fore" + n : "foreLow" + n, p, p + V3(-0.075, -0.1, z * 0.02), 0.05, 0.008, blend: 0.035, tag: Tag.tuft) }
            }
        }
        if hasTail {
            for i in 0..<tail.count - 1 {
                let fat = look == .lemur, r0: Float = fat ? 0.058 + 0.004 * Float(i) : 0.034 - 0.002 * Float(i)
                s.cone(.fur, "tail\(i)", tail[i], tail[i + 1], r0, fat ? r0 + 0.004 : r0 - 0.002, blend: i == 0 ? 0.04 : 0.01, tag: Tag.tail)
            }
        }
        // head
        s.ball(.fur, "head", head, V3(R, R * 0.96, R * 1.02), blend: 0.06, tag: Tag.head)
        s.headTop = head + V3(-0.02, R * 0.96, 0)
        if big { s.ball(.fur, "head", head + V3(-0.06, R * 0.72, 0), V3(0.12, 0.12, 0.085), blend: 0.09, tag: Tag.head) }
        if look == .orangutan { s.both { z, _ in s.ball(.fur, "head", head + V3(0.075, -0.03, z * R * 0.95), V3(0.05, 0.15, 0.075), blend: 0.035, tag: Tag.cheek) }
            s.cone(.fur, "head", head + V3(0.12, -0.14, 0), head + V3(0.13, -0.3, 0), 0.075, 0.015, blend: 0.05, tag: Tag.tuft)
            for k in -1...1 { s.cone(.fur, "head", head + V3(-0.03, R * 0.8, Float(k) * 0.05), head + V3(-0.02 - 0.03 * Float(abs(k)), R * 1.36, Float(k) * 0.09), 0.05, 0.008, blend: 0.04, tag: Tag.tuft) }
        }
        if look == .chimp { for k in -1...1 { s.cone(.fur, "head", head + V3(0.0, R * 0.82, Float(k) * 0.03), head + V3(0.05 - 0.02 * Float(abs(k)), R * 1.28, Float(k) * 0.06), 0.04, 0.008, blend: 0.035, tag: Tag.head) } }
        if look == .lemur {
            s.both { z, n in
                let e = head + V3(-0.03, R * 0.62, z * R * 0.7)
                s.ball(.fur, "ear" + n, e + V3(0, 0.05, z * 0.02), V3(0.04, 0.085, 0.065), blend: 0.03, tag: Tag.ear)
                s.ball(.fur, "ear" + n, e + V3(0.04, 0.055, z * 0.02), V3(0.03, 0.055, 0.04), blend: 0.02, tag: Tag.ear, cut: true)
                for k in 0..<3 { s.cone(.fur, "ear" + n, e + V3(-0.01, 0.06, z * 0.04), e + V3(-0.03, 0.1 + Float(k) * 0.03, z * (0.12 - Float(k) * 0.025)), 0.03, 0.006, blend: 0.02, tag: Tag.tuft) }
            }
            s.cone(.fur, "head", head + V3(R * 0.55, -0.055, 0), head + V3(R * 1.38, -0.085, 0), 0.092, 0.045, blend: 0.06, tag: Tag.muzzle)
            s.ball(.gloss, "head", head + V3(R * 1.56, -0.07, 0), V3(0.028, 0.026, 0.034), blend: 0, tag: Tag.nose)
        } else {
            s.both { z, n in
                let e = head + V3(-0.02, 0.0, z * R * 1.05), er: Float = big ? 0.055 : 0.085
                s.ball(.fur, "ear" + n, e, V3(0.032, er, er * 0.9), blend: 0.025, tag: Tag.ear)
                s.ball(.fur, "ear" + n, e + V3(0.034, 0, z * 0.012), V3(0.026, er * 0.62, er * 0.55), blend: 0.02, tag: Tag.ear, cut: true)
                s.ball(.fur, "head", head + V3(R * 0.6, 0.035, z * 0.075), V3(0.09, 0.09, 0.082), blend: 0.04, tag: Tag.face) // eye sockets
                s.ball(.fur, "head", head + V3(R * 0.78, 0.105, z * 0.07), V3(0.05, 0.028, 0.075), blend: 0.04, tag: big ? Tag.face : Tag.head) // brow
            }
            s.ball(.fur, "head", head + V3(R * 0.8, -0.075, 0), V3(big ? 0.115 : 0.105, big ? 0.095 : 0.085, big ? 0.135 : 0.12), blend: 0.05, tag: Tag.muzzle)
            s.ball(.fur, "head", head + V3(R * 0.92, -0.035, 0), V3(0.06, 0.035, big ? 0.075 : 0.05), blend: 0.04, tag: Tag.muzzle)
            let nx = head.x + R * 1.25, ny = head.y - 0.03
            s.both { z, _ in s.line("head", [V3(nx, ny - 0.004, z * 0.016), V3(nx, ny + 0.002, z * (big ? 0.036 : 0.026))], 0.0095, 0x2a1810) }
            let my = head.y - 0.1
            s.line("head", [V3(nx, my + 0.018, -0.085), V3(nx, my - 0.012, -0.045), V3(nx, my - 0.02, 0), V3(nx, my - 0.012, 0.045), V3(nx, my + 0.018, 0.085)], 0.0075, 0x3a1c14)
        }
        let er: Float = look == .lemur ? 0.074 : big ? 0.06 : 0.068
        s.both { z, _ in s.eyes.append(Eye(at: head + V3(look == .lemur ? R * 0.72 : R * 0.87, look == .lemur ? 0.03 : 0.045, z * (look == .lemur ? 0.095 : 0.078)), radius: er, yaw: z * (look == .lemur ? 0.38 : 0.22), iris: look == .lemur ? 0xff9a2a : big ? 0x8a4a20 : 0x6a3c1c, slit: false, lid: look == .lemur ? 0x22222c : big ? 0x4a4a55 : shade3(c.accent, 0.82), lidOpen: big ? 0.68 : 0.92)) }
        s.paint[.gloss] = { _, _, _ in rgb(0x1a1418) }
        // scarf
        let sc = [Look.chimp: 0xe8455a, .gorilla: 0x2f7bff, .orangutan: 0x2fae8a, .lemur: 0x8a4fe0][look] ?? 0x25b8e8
        let nc = V3(0.015, neck - 0.012, 0)
        s.ring(.cloth, "chest", nc, 0.105 * (big ? 1.25 : 1), 0.036, axis: V3(0.2, 1, 0), tag: Tag.collar)
        s.blade(.cloth, "chest", nc + V3(-0.1, 0, 0.05), nc + V3(-0.25, -0.07, 0.1), 0.03, 0.045, flat: 0.4, facing: V3(0.2, 1, 0.3), blend: 0.02, tag: Tag.collar)
        s.blade(.cloth, "chest", nc + V3(-0.1, -0.01, 0.03), nc + V3(-0.21, -0.14, 0.05), 0.03, 0.042, flat: 0.4, facing: V3(0.4, 1, 0.3), blend: 0.02, tag: Tag.collar)
        s.paint[.cloth] = { p, _, _ in rgb(sc) * (sin((p.x + p.z) * 95) > 0.55 ? 1.25 : 0.95) }
        s.paint[.fur] = monkeyCoat(c, head: head, R: R)
        return s
    }

    // MARK: Snakes

    private static func snake(_ c: CharDef) -> Sculpt {
        let s = Sculpt(), look = c.look, fat: Float = look == .python ? 1.22 : look == .viper ? 1.05 : 0.95
        // spine from the tail tip to the neck
        var pts: [V3] = []
        for i in 0...9 { pts.append(V3(-0.72 + Float(i) * 0.082, 0.082 * fat, 0)) }
        pts += [V3(0.085, 0.115, 0), V3(0.145, 0.22, 0), V3(0.145, 0.34, 0), V3(0.13, 0.46, 0), V3(0.16, 0.57, 0)]
        s.joint("root", nil, 0.02, 0.08)
        let mid = 9 // the body grows out of this point in both directions
        s.joint("s\(mid)", "root", pts[mid].x, pts[mid].y)
        for i in stride(from: mid - 1, through: 0, by: -1) { s.joint("s\(i)", "s\(i + 1)", pts[i].x, pts[i].y) }
        for i in mid + 1..<pts.count - 1 { s.joint("s\(i)", "s\(i - 1)", pts[i].x, pts[i].y) }
        s.joint("head", "s\(pts.count - 2)", pts.last!.x, pts.last!.y)
        func rad(_ i: Int) -> Float { let t = Float(i) / Float(pts.count - 1); return fat * (0.026 + 0.062 * step(0, 0.32, t) - 0.022 * step(0.68, 0.95, t)) }
        for i in 0..<pts.count - 1 {
            let b = i < mid ? "s\(i + 1)" : "s\(i)"
            s.cone(.fur, b, pts[i], pts[i + 1], rad(i), rad(i + 1), blend: 0.015, tag: Tag.body)
        }
        let h = V3(0.225, 0.655, 0), wide: Float = look == .viper || look == .rattle ? 1.16 : 1
        s.ball(.fur, "head", h, V3(0.165, 0.122, 0.155 * wide), blend: 0.05, tag: Tag.head)
        s.ball(.fur, "head", h + V3(0.125, -0.025, 0), V3(0.12, 0.078, 0.112), blend: 0.06, tag: Tag.muzzle)
        s.both { z, _ in
            s.ball(.fur, "head", h + V3(-0.055, -0.02, z * 0.1 * wide), V3(0.095, 0.075, 0.07), blend: 0.05, tag: Tag.head)
            s.ball(.fur, "head", h + V3(0.075, 0.082, z * 0.082), V3(0.075, 0.035, 0.05), blend: 0.035, tag: Tag.face)
            if look == .viper { s.cone(.fur, "head", h + V3(0.06, 0.1, z * 0.085), h + V3(0.04, 0.2, z * 0.12), 0.03, 0.006, blend: 0.02, tag: Tag.tuft) }
        }
        s.headTop = h + V3(-0.03, 0.12, 0)
        if look == .cobra {
            for (i, y, r) in [(11, 0.33, 0.13), (12, 0.45, 0.205), (13, 0.55, 0.19)] as [(Int, Float, Float)] {
                s.ball(.fur, "s\(i)", V3(0.115, y, 0), V3(0.045, 0.115, r), blend: 0.06, tag: Tag.hood)
            }
            s.ball(.fur, "head", V3(0.115, 0.645, 0), V3(0.045, 0.09, 0.15), blend: 0.05, tag: Tag.hood)
        }
        if look == .rattle {
            for i in 0..<5 { let t = Float(i), p = pts[0] + V3(-0.02 - t * 0.042, 0.012 + t * 0.03, 0); s.ball(.gloss, "s0", p, V3(0.034, 0.045 - t * 0.004, 0.045 - t * 0.004), blend: 0.006, tag: Tag.rattle) }
        }
        let mx = h.x + 0.27, my = h.y - 0.052
        s.both { z, _ in
            s.line("head", [V3(mx, my, 0), V3(mx - 0.05, my - 0.002, z * 0.07), V3(mx - 0.13, my + 0.004, z * 0.13), V3(mx - 0.22, my + 0.03, z * 0.17)], 0.0065, 0x2a1418)
            s.line("head", [V3(mx, h.y + 0.0, z * 0.03), V3(mx, h.y + 0.004, z * 0.042)], 0.008, 0x20101a)
        }
        let t0 = h + V3(0.235, -0.052, 0)
        let red = rgb(0xff3f66)
        s.extra.append((.skin, Mesher.tube([t0, t0 + V3(0.05, -0.006, 0), t0 + V3(0.09, 0.004, 0)], [0.011, 0.01, 0.009], bone: s.bone("head"), color: red)))
        s.both { z, _ in s.extra.append((.skin, Mesher.tube([t0 + V3(0.088, 0.004, 0), t0 + V3(0.115, 0.012, z * 0.016), t0 + V3(0.14, 0.028, z * 0.034)], [0.009, 0.006, 0.002], bone: s.bone("head"), color: red))) }
        s.both { z, _ in s.eyes.append(Eye(at: h + V3(0.07, 0.052, z * 0.1), radius: 0.068, yaw: z * 0.5, iris: look == .cobra ? 0xff6a2a : look == .viper ? 0xff3a6a : look == .python ? 0xf0c030 : 0x7ad03a, slit: true, lid: shade3(c.color, 0.8), lidOpen: look == .python ? 0.66 : 0.78)) }
        s.paint[.gloss] = { p, _, _ in blend(rgb(0xe8d0a0), rgb(0xa8885a), step(0.2, 0.8, noise(p * 40))) }
        s.paint[.fur] = snakeCoat(c)
        return s
    }
}
