import AVFoundation

/// Offline synthesis of effects and music into sample arrays.
enum Synth {
    static let rate = 44_100.0
    enum Wave { case sine, triangle, square, saw }

    static func osc(_ w: Wave, _ phase: Double) -> Double {
        let p = phase - floor(phase)
        switch w {
        case .sine: return sin(p * 2 * .pi)
        case .triangle: return 1 - 4 * abs(p - 0.5)
        case .square: return p < 0.5 ? 0.8 : -0.8
        case .saw: return 2 * p - 1
        }
    }

    static func buffer(_ s: [Float], _ format: AVAudioFormat) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count))!
        b.frameLength = b.frameCapacity
        s.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: s.count) }
        return b
    }

    // MARK: Effects

    /// A pitch sweep with an exponential fade: start, end, length, wave, volume, delay.
    private typealias Tone = (Double, Double, Double, Wave, Double, Double)

    static func effect(_ s: Sfx) -> [Float] {
        func run(_ f: [Double], _ gap: Double, _ len: Double, _ w: Wave, _ v: Double) -> [Tone] { f.enumerated().map { ($1, $1, len, w, v, Double($0) * gap) } }
        let tones: [Tone] = switch s {
        case .jump: [(420, 760, 0.12, .triangle, 0.12, 0)]
        case .wall: [(520, 980, 0.1, .square, 0.06, 0)]
        case .land: [(160, 90, 0.07, .sine, 0.12, 0)]
        case .die: [(500, 60, 0.45, .saw, 0.1, 0)]
        case .item: [(660, 990, 0.08, .triangle, 0.1, 0), (990, 1320, 0.1, .triangle, 0.1, 0.07)]
        case .comet: [(300, 1400, 0.4, .saw, 0.08, 0)]
        case .bomb: [(200, 40, 0.6, .sine, 0.25, 0), (900, 200, 0.3, .square, 0.05, 0)]
        case .boost: [(500, 1100, 0.18, .triangle, 0.08, 0)]
        case .cp: [(880, 1180, 0.12, .sine, 0.1, 0)]
        case .lap: [(660, 660, 0.12, .triangle, 0.12, 0), (880, 880, 0.18, .triangle, 0.12, 0.12)]
        case .count: [(440, 440, 0.15, .square, 0.08, 0)]
        case .go: [(880, 880, 0.35, .square, 0.1, 0)]
        case .freeze: [(1800, 600, 0.25, .triangle, 0.08, 0), (2400, 1200, 0.2, .sine, 0.05, 0.05)]
        case .timefreeze: [(1200, 200, 0.7, .sine, 0.12, 0), (2400, 2400, 0.5, .triangle, 0.04, 0.1)]
        case .shield: [(300, 900, 0.25, .sine, 0.1, 0)]
        case .unlock: run([523, 784, 1047, 1568], 0.1, 0.25, .square, 0.06)
        case .click: [(700, 500, 0.06, .triangle, 0.08, 0)]
        case .win: run([523, 659, 784, 1047], 0.12, 0.2, .triangle, 0.12)
        }
        let len = tones.map { $0.2 + $0.5 }.max()! + 0.02
        var out = [Float](repeating: 0, count: Int(len * rate))
        for (f0, f1, dur, wave, vol, delay) in tones {
            let n = Int(dur * rate), start = Int(delay * rate)
            var phase = 0.0
            for i in 0..<n where start + i < out.count {
                let u = Double(i) / Double(n)
                phase += f0 * pow(max(20, f1) / f0, u) / rate
                let attack = min(1, Double(i) / 90)
                out[start + i] += Float(osc(wave, phase) * vol * 1.8 * pow(0.001 / vol, u) * attack)
            }
        }
        return out
    }

    // MARK: Music

    /// Sixteen bars that loop without a seam. The race version adds drums and a faster lead.
    static func song(race: Bool) -> [Float] {
        let bpm = race ? 138.0 : 96.0
        let six = 60 / bpm / 4 // one sixteenth note
        let steps = 16 * 16, total = Int(six * Double(steps) * rate)
        var out = [Float](repeating: 0, count: total)

        // Am  F  C  G | Am  F  Dm  E
        let chords: [[Int]] = [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62], [57, 60, 64], [53, 57, 60], [50, 53, 57], [52, 56, 59]]
        func hz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }
        func note(_ step: Double, _ midi: Int, _ len: Double, _ w: Wave, _ vol: Double, decay: Double, attack: Double = 0.004, detune: Double = 0) {
            let start = Int(step * six * rate), n = Int(len * six * rate), f = hz(midi)
            for i in 0..<n {
                let t = Double(i) / rate
                let env = min(1, t / attack) * exp(-t * decay) * min(1, Double(n - i) / (0.012 * rate))
                var s = osc(w, f * t)
                if detune > 0 { s = (s + osc(w, f * (1 + detune) * t)) / 2 }
                out[(start + i) % total] += Float(s * env * vol)
            }
        }
        var noise = UInt32(7)
        func hat(_ step: Double, _ vol: Double, _ decay: Double) {
            let start = Int(step * six * rate)
            var last = 0.0
            for i in 0..<Int(0.12 * rate) {
                noise = noise &* 1_664_525 &+ 1_013_904_223
                let x = Double(noise) / 2_147_483_648 - 1
                out[(start + i) % total] += Float((x - last) * 0.5 * vol * exp(-Double(i) / rate * decay))
                last = x
            }
        }
        func kick(_ step: Double) {
            let start = Int(step * six * rate)
            var ph = 0.0
            for i in 0..<Int(0.22 * rate) {
                let t = Double(i) / rate
                ph += (46 + 110 * exp(-t * 34)) / rate
                out[(start + i) % total] += Float(sin(ph * 2 * .pi) * exp(-t * 13) * 0.34)
            }
        }

        let lead = [0, nil, 2, nil, 1, nil, 2, 3, nil, 2, nil, 1, 2, nil, 1, nil] as [Int?]
        for bar in 0..<16 {
            let c = chords[bar % 8], b0 = Double(bar * 16)
            for m in c { note(b0, m, 16, .triangle, race ? 0.035 : 0.06, decay: 0.25, attack: 0.18, detune: 0.004) }
            let root = c[0] - 12
            if race {
                for k in 0..<8 { note(b0 + Double(k * 2), k % 4 == 3 ? root + 12 : root, 1.7, .saw, 0.055, decay: 7) }
                for k in 0..<4 { kick(b0 + Double(k * 4)); hat(b0 + Double(k * 4 + 2), 0.09, 42) }
                hat(b0 + 4, 0.16, 20); hat(b0 + 12, 0.16, 20)
            } else {
                note(b0, root, 7, .triangle, 0.12, decay: 1.6); note(b0 + 8, root + 7, 7, .triangle, 0.09, decay: 1.6)
            }
            guard !(race && bar < 4) else { continue }
            for (k, l) in lead.enumerated() {
                guard let l, race || k % 2 == 0 else { continue }
                let m = (l == 3 ? c[0] + 12 : c[l]) + 12 + (bar >= 8 && k >= 8 ? 12 : 0)
                note(b0 + Double(k), m, race ? 1.6 : 3.5, race ? .square : .sine, race ? 0.028 : 0.06, decay: race ? 7 : 3.2)
                note(b0 + Double(k) + 3, m, race ? 1.6 : 3.5, .sine, 0.018, decay: 5) // echo
            }
        }
        return out.map { tanh($0 * 1.3) }
    }
}
