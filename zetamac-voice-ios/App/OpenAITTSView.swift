import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct OpenAITTSView: View {
    @Environment(\.appTheme) private var theme
    @StateObject private var speech = OpenAITTSPlayback()
    @AppStorage("zetamac.openAI.voice") private var voice = "marin"
    @AppStorage("zetamac.openAI.vibe") private var vibe = ""
    @State private var input = "Two plus nine."
    @State private var showConnection = false
    @State private var exporting = false

    var body: some View {
        Form {
            if let catalog = OpenAICatalog.bundled {
                Section("Voice and delivery") {
                    Picker("Voice", selection: $voice) {
                        ForEach(catalog.voices, id: \.self) { name in Text(name.capitalized).tag(name) }
                    }.pickerStyle(.menu).accessibilityIdentifier("openAITTSVoice")
                    Picker("Vibe", selection: $vibe) {
                        Text("Default").tag("")
                        ForEach(catalog.vibes) { preset in Text(preset.name).tag(preset.id) }
                    }.pickerStyle(.menu).accessibilityIdentifier("openAITTSVibe")
                }
                Section {
                    TextEditor(text: $input)
                        .frame(minHeight: 112)
                        .accessibilityLabel("Text to speak")
                        .accessibilityIdentifier("openAITTSInput")
                    Button("Load sample") {
                        input = catalog.vibes.first { $0.id == vibe }?.input ?? "Two plus nine."
                    }
                } header: {
                    Text("Text to speak")
                } footer: {
                    Text("\(input.utf16.count) of 1,000 characters")
                }
                Section {
                    Button(action: generate) {
                        Label("Generate and Play", systemImage: "waveform")
                    }.accessibilityIdentifier("openAITTSGenerate")
                     .disabled(speech.isGenerating || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || input.utf16.count > 1000)
                    if speech.isGenerating {
                        ProgressView("Generating speech…")
                        Button("Cancel", action: speech.cancel)
                    }
                    if speech.clip != nil {
                        Button(speech.isPlaying ? "Stop" : "Replay") {
                            if speech.isPlaying { speech.stop() } else { speech.play() }
                        }.accessibilityIdentifier("openAITTSPlayback")
                        Button("Save Audio") { exporting = true }
                            .accessibilityIdentifier("openAITTSSave")
                    }
                    if let error = speech.error {
                        Text(error).foregroundStyle(.secondary)
                            .accessibilityIdentifier("openAITTSError")
                    }
                } footer: {
                    Text("This voice is AI-generated. Text goes to OpenAI when you generate audio.")
                }
                OpenAISpeechServerSection(expanded: $showConnection)
            } else {
                Text("The OpenAI voice catalog could not be loaded.")
            }
        }
        .scrollContentBackground(.hidden).background(theme.canvas)
        .navigationTitle("OpenAI Text to Speech").navigationBarTitleDisplayMode(.inline)
        .onDisappear { speech.cancel() }
        .fileExporter(isPresented: $exporting, document: speech.clip.map(SpeechFile.init(data:)),
                      contentType: .wav, defaultFilename: "Zetamac Speech") { result in
            if case .failure = result { speech.error = "Couldn't save the audio file." }
        }
    }

    private func generate() {
        guard let connection = OpenAISpeechConnection.load() else {
            showConnection = true
            speech.error = "Set up your speech server connection first."
            return
        }
        speech.generate(.init(input: input, voice: voice, vibe: vibe), using: connection)
    }
}

struct OpenAISpeechServerSection: View {
    @AppStorage(OpenAISpeechConnection.addressKey) private var server = ""
    @Binding var expanded: Bool
    @State private var editedServer = ""
    @State private var token = ""
    @State private var error: String?

    var body: some View {
        Section {
            DisclosureGroup("Speech Server", isExpanded: $expanded) {
                TextField("HTTPS server address", text: $editedServer)
                    .keyboardType(.URL).textContentType(.URL)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Server access token", text: $token)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Save Connection", action: saveConnection)
                if let error { Text(error).foregroundStyle(.secondary) }
            }
        } footer: {
            Text("Enter the address and access token for your Zetamac speech server.")
        }
        .onAppear { editedServer = server }
    }

    private func saveConnection() {
        let address = editedServer.trimmingCharacters(in: .whitespacesAndNewlines)
        let accessToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard OpenAISpeechConnection.speechEndpoint(address) != nil else {
            error = "Enter a valid HTTPS speech server address."
            return
        }
        guard accessToken.count >= 24, !accessToken.hasPrefix("sk-") else {
            error = "Enter your speech server access token from ZETAMAC_TTS_TOKEN."
            return
        }
        guard SpeechServerToken.save(accessToken) else {
            error = "Couldn't save the access token in Keychain."
            return
        }
        server = address
        error = nil
        token = ""
        expanded = false
    }
}

private struct SpeechFile: FileDocument {
    static let readableContentTypes: [UTType] = [.wav]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor
private final class OpenAITTSPlayback: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var clip: Data?
    @Published private(set) var isPlaying = false
    @Published private(set) var isGenerating = false
    @Published var error: String?

    private var player: AVAudioPlayer?
    private var task: Task<Void, Never>?
    func generate(_ request: OpenAISpeechRequest, using connection: OpenAISpeechConnection) {
        cancel()
        clip = nil
        error = nil
        isGenerating = true
        task = Task {
            defer { if !Task.isCancelled { isGenerating = false; task = nil } }
            do {
                let data = try await OpenAISpeechClient.audio(for: request, using: connection)
                try Task.checkCancellation()
                clip = data
                play()
            } catch let failure as OpenAISpeechClient.Failure {
                if !Task.isCancelled { error = failure.error }
            } catch {
                if !Task.isCancelled { self.error = "Couldn't reach the speech server. Check the address and internet connection." }
            }
        }
    }

    func play() {
        guard let clip else { return }
        stop()
        do {
            let audio = try AVAudioPlayer(data: clip)
            audio.delegate = self
            try AppAudioSession.acquire("openai-speech")
            player = audio
            if audio.play() { isPlaying = true } else { stop(); error = "Couldn't play the generated audio." }
        } catch { self.error = "Couldn't play the generated audio." }
    }

    func stop() {
        guard let player else { return }
        player.stop()
        self.player = nil
        isPlaying = false
        AppAudioSession.release("openai-speech")
    }

    func cancel() {
        task?.cancel()
        task = nil
        isGenerating = false
        stop()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let identifier = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let current = self.player, ObjectIdentifier(current) == identifier else { return }
            self.stop()
        }
    }
}
