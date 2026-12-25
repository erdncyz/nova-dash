import AVFoundation
import UIKit

enum Sfx: CaseIterable {
    case jump, wall, land, die, item, comet, bomb, boost, cp, lap, count, go, freeze, timefreeze, shield, unlock, click, win
}

/// Every sound is synthesised, there are no audio files.
@MainActor
final class Sound {
    static let shared = Sound()
    enum Track { case menu, race }

    private let engine = AVAudioEngine()
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private let musicNode = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Synth.rate, channels: 1)!
    private var buffers: [Sfx: AVAudioPCMBuffer] = [:]
    private var tracks: [Track: AVAudioPCMBuffer] = [:]
    private var wanted: Track?
    private var playing: Track?
    private var settings: SaveData { SaveStore.shared.data }

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        for _ in 0..<10 {
            let n = AVAudioPlayerNode()
            engine.attach(n); engine.connect(n, to: engine.mainMixerNode, format: format)
            voices.append(n)
        }
        engine.attach(musicNode); engine.connect(musicNode, to: engine.mainMixerNode, format: format)
        musicNode.volume = 0.5
        let format = format
        Task.detached(priority: .userInitiated) {
            let fx = Dictionary(uniqueKeysWithValues: Sfx.allCases.map { ($0, Synth.buffer(Synth.effect($0), format)) })
            await MainActor.run { self.buffers = fx }
            let menu = Synth.buffer(Synth.song(race: false), format), race = Synth.buffer(Synth.song(race: true), format)
            await MainActor.run { self.tracks = [.menu: menu, .race: race]; self.refreshMusic() }
        }
        for name in [AVAudioSession.interruptionNotification, .AVAudioEngineConfigurationChange, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Sound.shared.restart() }
            }
        }
        start()
    }

    @discardableResult
    private func start() -> Bool {
        if engine.isRunning { return true }
        try? AVAudioSession.sharedInstance().setActive(true)
        return (try? engine.start()) != nil
    }

    private func restart() {
        guard UIApplication.shared.applicationState != .background else { return }
        if engine.isRunning, musicNode.isPlaying || playing == nil { return }
        playing = nil
        refreshMusic()
    }

    func play(_ s: Sfx) {
        guard settings.sound, let b = buffers[s], start() else { return }
        let n = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        n.stop()
        n.scheduleBuffer(b)
        n.play()
    }

    func music(_ t: Track) { wanted = t; refreshMusic() }

    /// Call after the music setting changes.
    func refreshMusic() {
        guard settings.music, let wanted else { musicNode.stop(); playing = nil; return }
        guard playing != wanted, let b = tracks[wanted], start() else { return }
        musicNode.stop()
        musicNode.scheduleBuffer(b, at: nil, options: .loops)
        musicNode.play()
        playing = wanted
    }
}

@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let note = UINotificationFeedbackGenerator()
    private static var on: Bool { SaveStore.shared.data.haptics }

    static func tap() { if on { light.impactOccurred(intensity: 0.7) } }
    static func hit() { if on { heavy.impactOccurred() } }
    static func success() { if on { note.notificationOccurred(.success) } }
    static func warning() { if on { note.notificationOccurred(.warning) } }
}
