import Foundation
import SherpaOnnx

enum NaturalVoice: Int, CaseIterable, Identifiable {
    case voiceOne = 0
    case voiceTwo = 3

    var id: Int { rawValue }
    var title: String { self == .voiceOne ? "Natural 1" : "Natural 2" }
}

actor NaturalSpeechRenderer {
    private struct Request: Equatable {
        let text: String
        let voice: NaturalVoice
        let speed: Float
    }

    private enum Failure: Error { case modelUnavailable, audioUnavailable }
    private var engine: SherpaOnnxOfflineTtsWrapper?
    private var recent: [(request: Request, audio: Data)] = []
    private let numbers: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .spellOut
        return formatter
    }()

    func prepare() throws {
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

    func render(_ text: String, voice: NaturalVoice, rate: Double) throws -> Data {
        try Task.checkCancellation()
        let speed = Float(1.13 * pow(2, 1.6 * (rate - 0.48)))
        let request = Request(text: text, voice: voice, speed: speed)
        if let cached = recent.first(where: { $0.request == request }) { return cached.audio }
        try prepare()
        guard let engine else { throw Failure.modelUnavailable }
        let phrase = text.split(separator: " ").map { word in
            Int(word).flatMap { numbers.string(from: NSNumber(value: $0)) } ?? String(word)
        }.joined(separator: " ").replacingOccurrences(of: "-", with: " ")
        // Sherpa-ONNX 2.0.3 appends trailing punctuation again after the model's
        // end token, which can produce an extra spoken sound or number.
        let audio = engine.generate(text: phrase, sid: voice.rawValue, speed: speed)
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
        return wave
    }
}
