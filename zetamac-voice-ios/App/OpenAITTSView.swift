import AVFoundation
import Security
import SwiftUI
import UniformTypeIdentifiers

private struct OpenAICatalog: Decodable {
    struct Vibe: Decodable, Identifiable {
        let id: String
        let name: String
        let input: String
    }

    let voices: [String]
    let vibes: [Vibe]

    static let bundled: Self? = {
        guard let url = Bundle.main.url(forResource: "OpenAITTSCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }()
}

struct OpenAITTSView: View {
    @Environment(\.appTheme) private var theme
    @StateObject private var speech = OpenAITTSPlayback()
    @AppStorage("zetamac.openAI.server") private var server = ""
    @AppStorage("zetamac.openAI.voice") private var voice = "marin"
    @AppStorage("zetamac.openAI.vibe") private var vibe = ""
    @State private var input = "Two plus nine."
    @State private var editedServer = ""
    @State private var token = ""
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
                Section {
                    DisclosureGroup("Speech Server", isExpanded: $showConnection) {
                        TextField("HTTPS server address", text: $editedServer)
                            .keyboardType(.URL).textContentType(.URL)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("Server access token", text: $token)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button("Save Connection", action: saveConnection)
                    }
                } footer: {
                    Text("Enter the address and access token for your Zetamac speech server.")
                }
            } else {
                Text("The OpenAI voice catalog could not be loaded.")
            }
        }
        .scrollContentBackground(.hidden).background(theme.canvas)
        .navigationTitle("OpenAI Text to Speech").navigationBarTitleDisplayMode(.inline)
        .onAppear { editedServer = server }
        .onDisappear { speech.cancel() }
        .fileExporter(isPresented: $exporting, document: speech.clip.map(SpeechFile.init(data:)),
                      contentType: .wav, defaultFilename: "Zetamac Speech") { result in
            if case .failure = result { speech.error = "Couldn't save the audio file." }
        }
    }

    private func saveConnection() {
        let address = editedServer.trimmingCharacters(in: .whitespacesAndNewlines)
        let accessToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard OpenAITTSPlayback.speechEndpoint(address) != nil else {
            speech.error = "Enter a valid HTTPS speech server address."
            return
        }
        guard accessToken.count >= 24, !accessToken.hasPrefix("sk-") else {
            speech.error = "Enter your speech server access token from ZETAMAC_TTS_TOKEN."
            return
        }
        guard SpeechServerToken.save(accessToken) else {
            speech.error = "Couldn't save the access token in Keychain."
            return
        }
        server = address
        speech.error = nil
        token = ""
        showConnection = false
    }

    private func generate() {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-test-openai-tts"),
           let endpoint = OpenAITTSPlayback.speechEndpoint("http://127.0.0.1:8787") {
            speech.generate(input: input, voice: voice, vibe: vibe, endpoint: endpoint,
                            token: "test-zetamac-tts-fixture-token")
            return
        }
        #endif
        guard let endpoint = OpenAITTSPlayback.speechEndpoint(server), let accessToken = SpeechServerToken.load() else {
            showConnection = true
            speech.error = "Set up your speech server connection first."
            return
        }
        speech.generate(input: input, voice: voice, vibe: vibe, endpoint: endpoint, token: accessToken)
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

private enum SpeechServerToken {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "app.zetamacvoice.practice.openai",
        kSecAttrAccount as String: "speech-server-token",
    ]

    static func load() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) -> Bool {
        let fields: [String: Any] = [kSecValueData as String: Data(token.utf8)]
        let status = SecItemUpdate(query as CFDictionary, fields as CFDictionary)
        if status != errSecItemNotFound { return status == errSecSuccess }
        var entry = query.merging(fields) { current, _ in current }
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(entry as CFDictionary, nil) == errSecSuccess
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
    private static let session = URLSession(configuration: .ephemeral, delegate: SpeechRedirectBlocker(), delegateQueue: nil)

    private struct SpeechRequest: Encodable { let input: String; let voice: String; let vibe: String }
    private struct ServerError: Decodable { let error: String }

    static func speechEndpoint(_ address: String) -> URL? {
        guard let parts = URLComponents(string: address), let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else { return nil }
        #if DEBUG && targetEnvironment(simulator)
        if parts.scheme == "http", host == "127.0.0.1" { return parts.url?.appendingPathComponent("speech") }
        #endif
        guard parts.scheme?.lowercased() == "https" else { return nil }
        return parts.url?.appendingPathComponent("speech")
    }

    func generate(input: String, voice: String, vibe: String, endpoint: URL, token: String) {
        cancel()
        clip = nil
        error = nil
        isGenerating = true
        task = Task {
            defer { if !Task.isCancelled { isGenerating = false; task = nil } }
            do {
                var request = URLRequest(url: endpoint, timeoutInterval: 65)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                request.httpBody = try JSONEncoder().encode(SpeechRequest(input: input, voice: voice, vibe: vibe))
                let (data, response) = try await Self.session.data(for: request)
                try Task.checkCancellation()
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    error = (try? JSONDecoder().decode(ServerError.self, from: data))?.error ?? "The speech server couldn't generate audio. Check the connection and try again."
                    return
                }
                guard data.count <= 8 * 1024 * 1024, http.mimeType == "audio/wav" else {
                    error = "The speech server returned an unsupported audio file."
                    return
                }
                clip = data
                play()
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

private final class SpeechRedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
