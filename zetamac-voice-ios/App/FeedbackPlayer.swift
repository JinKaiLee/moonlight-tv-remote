import AVFoundation
import UIKit

struct FeedbackPreferences: Codable {
    var sounds = true
    var navigationSounds = true
    var volume = 0.35
    var haptics = true
}

// Speech and short effects share one audio route without stopping each other.
@MainActor
enum AppAudioSession {
    private static var owners = Set<String>()
    static func acquire(_ owner: String) throws {
        let next = owners.union([owner])
        let audio = AVAudioSession.sharedInstance()
        if next.contains("speech") || next.contains("openai-speech") {
            try audio.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        } else {
            try audio.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        }
        try audio.setActive(true)
        owners = next
    }
    static func release(_ owner: String) {
        owners.remove(owner)
        if owners.isEmpty {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}

@MainActor
final class FeedbackPlayer {
    enum Cue: CaseIterable, Hashable { case navigation, record, finish }
    private var players: [Cue: AVAudioPlayer] = [:]
    private var releaseTask: Task<Void, Never>?
    private let silent: Bool
    private let keyHaptic = UISelectionFeedbackGenerator()
    init(silent: Bool) {
        self.silent = silent
        guard !silent else { return }
        for cue in Cue.allCases {
            if let player = try? AVAudioPlayer(data: Self.audio(cue)) {
                player.prepareToPlay()
                players[cue] = player
            }
        }
    }
    deinit { releaseTask?.cancel() }
    func keyTap(preferences: FeedbackPreferences) {
        guard !silent, preferences.haptics else { return }
        keyHaptic.selectionChanged()
        keyHaptic.prepare()
    }
    func play(_ cue: Cue, preferences: FeedbackPreferences) {
        guard !silent else { return }
        if preferences.haptics {
            if cue == .record { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            else { UISelectionFeedbackGenerator().selectionChanged() }
        }
        guard preferences.sounds, cue != .navigation || preferences.navigationSounds,
              let player = players[cue] else { return }
        do { try AppAudioSession.acquire("effects") } catch { return }
        releaseTask?.cancel()
        // Never cut off a high-score chime with a navigation tap.
        if cue != .record, players[.record]?.isPlaying == true { scheduleRelease(after: 0.8); return }
        for other in players.values { other.stop() }
        player.currentTime = 0
        player.volume = Float(min(1, max(0, preferences.volume)))
        player.play()
        scheduleRelease(after: player.duration + 0.1)
    }
    private func scheduleRelease(after seconds: Double) {
        releaseTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, self != nil else { return }
            AppAudioSession.release("effects")
        }
    }
    private static func audio(_ cue: Cue) -> Data {
        let rate = 22_050
        let duration = cue == .record ? 0.72 : (cue == .finish ? 0.28 : 0.055)
        let notes: [(Double, Double)]
        switch cue {
        case .navigation: notes = [(0, 880), (0.008, 1320)]
        case .record: notes = [(0, 523.25), (0.09, 659.25), (0.18, 783.99), (0.30, 1046.5)]
        case .finish: notes = [(0, 659.25), (0.09, 523.25)]
        }
        let samples = Int(Double(rate) * duration)
        var pcm = Data()
        for index in 0..<samples {
            let time = Double(index) / Double(rate)
            var sample = 0.0
            for (start, frequency) in notes where time >= start {
                let age = time - start
                let tail = cue == .navigation ? 0.025 : 0.16
                let envelope = min(1, age / 0.004) * exp(-age / tail)
                sample += envelope * (sin(2 * .pi * frequency * age) + 0.18 * sin(4 * .pi * frequency * age)) * 0.23
            }
            let fade = min(1, (duration - time) / 0.02)
            var value = Int16(max(-1, min(1, sample * fade)) * 32767).littleEndian
            withUnsafeBytes(of: &value) { pcm.append(contentsOf: $0) }
        }
        return waveAudio(pcm: pcm, sampleRate: rate)
    }
}

func waveAudio(pcm: Data, sampleRate: Int) -> Data {
    var wav = Data()
    func word<T: FixedWidthInteger>(_ number: T) {
        var little = number.littleEndian
        withUnsafeBytes(of: &little) { wav.append(contentsOf: $0) }
    }
    wav.append(contentsOf: "RIFF".utf8)
    word(UInt32(36 + pcm.count))
    wav.append(contentsOf: "WAVEfmt ".utf8)
    word(UInt32(16))
    word(UInt16(1))
    word(UInt16(1))
    word(UInt32(sampleRate))
    word(UInt32(sampleRate * 2))
    word(UInt16(2))
    word(UInt16(16))
    wav.append(contentsOf: "data".utf8)
    word(UInt32(pcm.count))
    wav.append(pcm)
    return wav
}
