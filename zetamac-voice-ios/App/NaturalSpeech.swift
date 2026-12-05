import Foundation
import SherpaOnnx

enum NaturalVoice: Int, CaseIterable, Identifiable {
    case voiceOne = 0
    case voiceTwo = 3
    case marinCalm = 100

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .voiceOne: return "Natural 1"
        case .voiceTwo: return "Natural 2"
        case .marinCalm: return "Marin · Calm"
        }
    }
}

private struct RecordedSpeechPack {
    private struct Clip: Decodable {
        let start: Int
        let length: Int
    }

    private let pcm: Data
    private let clips: [String: Clip]
    private static let sampleRate = 24_000

    init() throws {
        guard let audioURL = Bundle.main.url(forResource: "MarinCalm", withExtension: "pcm"),
              let indexURL = Bundle.main.url(forResource: "MarinCalm", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        pcm = try Data(contentsOf: audioURL, options: .mappedIfSafe)
        clips = try JSONDecoder().decode([String: Clip].self, from: Data(contentsOf: indexURL))
    }

    func audio(for text: String) -> Data? {
        let words = text.split(separator: " ")
        guard words.count >= 3,
              let first = words.first, let last = words.last else { return nil }
        let operation = words.dropFirst().dropLast().joined(separator: " ")
        let keys = [String(first), operation, String(last)]
        var question = Data()
        for key in keys {
            guard let clip = clips[key], clip.start >= 0, clip.length > 0,
                  clip.start < pcm.count, clip.length <= pcm.count - clip.start else { return nil }
            question.append(pcm[clip.start..<(clip.start + clip.length)])
        }
        return waveAudio(pcm: question, sampleRate: Self.sampleRate)
    }
}

actor NaturalSpeechRenderer {
    private struct Request: Equatable {
        let text: String
        let voice: NaturalVoice
        let speed: Float
    }

    private enum Failure: Error { case modelUnavailable, audioUnavailable }
    private var engine: SherpaOnnxOfflineTtsWrapper?
    private var recordings: RecordedSpeechPack?
    private var recent: [(request: Request, audio: Data)] = []
    private let numbers: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .spellOut
        return formatter
    }()

    func prepare(voice: NaturalVoice) throws {
        if voice == .marinCalm {
            if recordings == nil { recordings = try RecordedSpeechPack() }
            return
        }
        guard engine == nil else { return }
        guard let directory = Bundle.main.url(forResource: "VoiceModel", withExtension: nil) else {
            throw Failure.modelUnavailable
        }
        let model = sherpaOnnxOfflineTtsKittenModelConfig(
            model: directory.appendingPathComponent("model.int8.onnx").path,
            voices: directory.appendingPathComponent("voices.bin").path,
            tokens: directory.appendingPathComponent("tokens.txt").path,
            lexicon: directory.appendingPathComponent("ArithmeticPronunciations.txt").path
        )
        let modelConfig = sherpaOnnxOfflineTtsModelConfig(numThreads: 2, kitten: model)
        var config = sherpaOnnxOfflineTtsConfig(model: modelConfig)
        let loaded = SherpaOnnxOfflineTtsWrapper(config: &config)
        guard loaded.tts != nil else { throw Failure.modelUnavailable }
        engine = loaded
    }

    func render(_ text: String, voice: NaturalVoice, rate: Double) throws -> (data: Data, playbackRate: Double) {
        try Task.checkCancellation()
        if voice == .marinCalm {
            try? prepare(voice: voice)
            if let data = recordings?.audio(for: text) {
                let speed = 1 + (min(0.65, max(0.20, rate)) - 0.48) * 2
                return (data, max(0.5, speed))
            }
        }
        let synthesisVoice = voice == .marinCalm ? NaturalVoice.voiceOne : voice
        let speed = Float(1.13 * pow(2, 1.6 * (rate - 0.48)))
        let request = Request(text: text, voice: synthesisVoice, speed: speed)
        if let cached = recent.first(where: { $0.request == request }) { return (cached.audio, 1) }
        try prepare(voice: synthesisVoice)
        guard let engine else { throw Failure.modelUnavailable }
        let phrase = text.split(separator: " ").map { word in
            Int(word).flatMap { numbers.string(from: NSNumber(value: $0)) } ?? String(word)
        }.joined(separator: " ").replacingOccurrences(of: "-", with: " ")
        // Sherpa-ONNX 2.0.3 appends trailing punctuation again after the model's
        // end token, which can produce an extra spoken sound or number.
        let audio = engine.generate(text: phrase, sid: synthesisVoice.rawValue, speed: speed)
        guard audio.audio != nil, audio.sampleRate > 0, audio.n > 0 else { throw Failure.audioUnavailable }
        let samples = audio.samples
        guard let start = samples.firstIndex(where: { abs($0) > 0.006 }) else { throw Failure.audioUnavailable }
        let sampleRate = Int(audio.sampleRate)
        // Keep the first consonant and remove the brief synthesized tail.
        let firstSample = max(0, start - sampleRate / 50)
        let end = max(firstSample + 1, samples.count - sampleRate * 60 / 1_000)
        let fadeSamples = max(1, sampleRate / 100)
        let pcm = (firstSample..<end).map { index in
            let sample = samples[index]
            let fade = min(1, Float(end - 1 - index) / Float(fadeSamples))
            let amplitude = sample.isFinite ? min(1, max(-1, sample)) * fade : 0
            return Int16(amplitude * 32_767).littleEndian
        }
        let wave = waveAudio(pcm: pcm.withUnsafeBytes { Data($0) }, sampleRate: sampleRate)
        recent.insert((request, wave), at: 0)
        if recent.count > 3 { recent.removeLast() }
        return (wave, 1)
    }
}
