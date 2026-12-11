import AVFoundation
import UIKit

enum AnswerSound: String, CaseIterable, Codable, Identifiable {
    case chime = "Soft chime"
    case arcade = "Arcade"
    case wood = "Wood tap"
    case off = "Off"

    var id: Self { self }
}

struct AnswerFeedbackSettings: Codable {
    var correctSound = AnswerSound.chime
    var correctVolume = 0.45
    var wrongSound = AnswerSound.wood
    var wrongVolume = 0.45
}

struct FeedbackPreferences: Codable {
    var sounds = true
    var navigationSounds = true
    var volume = 0.35
    var haptics = true
    private var savedAnswers: AnswerFeedbackSettings?

    var answers: AnswerFeedbackSettings {
        get { savedAnswers ?? AnswerFeedbackSettings() }
        set { savedAnswers = newValue }
    }
}

// Speech and short effects share one audio route without stopping each other.
@MainActor
enum AppAudioSession {
    private static var owners = Set<String>()
    static func acquire(_ owner: String) throws {
        guard !owners.contains(owner) else { return }
        let next = owners.union([owner])
        if owners.isEmpty || usesSpeech(next) != usesSpeech(owners) {
            try configure(speech: usesSpeech(next))
        }
        if owners.isEmpty { try AVAudioSession.sharedInstance().setActive(true) }
        owners = next
    }
    static func release(_ owner: String) {
        let didUseSpeech = usesSpeech(owners)
        guard owners.remove(owner) != nil else { return }
        if owners.isEmpty {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } else if didUseSpeech, !usesSpeech(owners) {
            try? configure(speech: false)
        }
    }
    private static func usesSpeech(_ owners: Set<String>) -> Bool {
        owners.contains("speech") || owners.contains("openai-speech")
    }
    private static func configure(speech: Bool) throws {
        let audio = AVAudioSession.sharedInstance()
        if speech {
            try audio.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        } else {
            try audio.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        }
    }
}

@MainActor
final class FeedbackPlayer {
    enum Cue: CaseIterable, Hashable { case navigation, record, finish }
    private struct AnswerCue: Hashable {
        let correct: Bool
        let sound: AnswerSound
    }
    private var players: [Cue: AVAudioPlayer] = [:]
    private var answerPlayers: [AnswerCue: AVAudioPlayer] = [:]
    private var releaseTask: Task<Void, Never>?
    private var keepsAudioReady = false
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
        for sound in AnswerSound.allCases where sound != .off {
            for correct in [true, false] {
                let cue = AnswerCue(correct: correct, sound: sound)
                if let player = try? AVAudioPlayer(data: Self.answerAudio(cue)) {
                    player.prepareToPlay()
                    answerPlayers[cue] = player
                }
            }
        }
    }
    deinit { releaseTask?.cancel() }
    func beginRound(preferences: FeedbackPreferences) {
        guard !silent else { return }
        if preferences.haptics { keyHaptic.prepare() }
        let answers = preferences.answers
        let hasAnswerSound = (answers.correctSound != .off && answers.correctVolume > 0)
            || (answers.wrongSound != .off && answers.wrongVolume > 0)
        guard preferences.sounds, hasAnswerSound else { return }
        do {
            try AppAudioSession.acquire("effects")
            releaseTask?.cancel()
            releaseTask = nil
            keepsAudioReady = true
        } catch { return }
    }
    func endRound() {
        guard keepsAudioReady else { return }
        keepsAudioReady = false
        scheduleReleaseForPlayingSounds()
    }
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
        // Never cut off a high-score chime with a navigation tap.
        guard cue == .record || players[.record]?.isPlaying != true else { return }
        for other in players.values { other.stop() }
        start(player, volume: preferences.volume)
    }
    func playAnswer(correct: Bool, preferences: FeedbackPreferences, preview: Bool = false) {
        let settings = preferences.answers
        let sound = correct ? settings.correctSound : settings.wrongSound
        let volume = correct ? settings.correctVolume : settings.wrongVolume
        guard (preview || preferences.sounds), volume > 0,
              let player = answerPlayers[AnswerCue(correct: correct, sound: sound)] else { return }
        for other in answerPlayers.values where other.isPlaying { other.stop() }
        start(player, volume: volume)
    }
    private func start(_ player: AVAudioPlayer, volume: Double) {
        do { try AppAudioSession.acquire("effects") } catch { return }
        player.currentTime = 0
        player.volume = Float(min(1, max(0, volume)))
        player.play()
        if !keepsAudioReady { scheduleReleaseForPlayingSounds() }
    }
    private func scheduleReleaseForPlayingSounds() {
        let longestRemaining = (Array(players.values) + Array(answerPlayers.values))
            .filter(\.isPlaying).map { $0.duration - $0.currentTime }.max() ?? 0
        scheduleRelease(after: longestRemaining + 0.1)
    }
    private func scheduleRelease(after seconds: Double) {
        releaseTask?.cancel()
        releaseTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, self != nil else { return }
            AppAudioSession.release("effects")
        }
    }
    private static func audio(_ cue: Cue) -> Data {
        let duration = cue == .record ? 0.72 : (cue == .finish ? 0.28 : 0.055)
        let notes: [(Double, Double)]
        switch cue {
        case .navigation: notes = [(0, 880), (0.008, 1320)]
        case .record: notes = [(0, 523.25), (0.09, 659.25), (0.18, 783.99), (0.30, 1046.5)]
        case .finish: notes = [(0, 659.25), (0.09, 523.25)]
        }
        return tones(notes, duration: duration, tail: cue == .navigation ? 0.025 : 0.16, overtone: 0.18)
    }
    private static func answerAudio(_ cue: AnswerCue) -> Data {
        switch cue.sound {
        case .chime:
            return tones(cue.correct ? [(0, 880), (0.026, 1318.5)] : [(0, 440), (0.034, 293.66)],
                         duration: 0.13, tail: 0.041, overtone: 0.14)
        case .arcade:
            return tones(cue.correct ? [(0, 659.25), (0.025, 1046.5)] : [(0, 392), (0.03, 220)],
                         duration: 0.105, tail: 0.027, overtone: 0.5)
        case .wood:
            return tones(cue.correct ? [(0, 730), (0.023, 970)] : [(0, 290), (0.027, 220)],
                         duration: 0.085, tail: 0.015, overtone: 0.34)
        case .off:
            return Data()
        }
    }
    private static func tones(_ notes: [(Double, Double)], duration: Double, tail: Double, overtone: Double) -> Data {
        let rate = 22_050
        let samples = Int(Double(rate) * duration)
        var pcm = Data()
        for index in 0..<samples {
            let time = Double(index) / Double(rate)
            var sample = 0.0
            for (start, frequency) in notes where time >= start {
                let age = time - start
                let envelope = min(1, age / 0.004) * exp(-age / tail)
                sample += envelope * (sin(2 * .pi * frequency * age) + overtone * sin(4 * .pi * frequency * age)) * 0.23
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
