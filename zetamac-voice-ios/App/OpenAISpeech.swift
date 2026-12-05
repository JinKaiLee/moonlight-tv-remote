import Foundation
import Security

struct OpenAICatalog: Decodable {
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

struct OpenAISpeechConnection: Equatable, Sendable {
    static let addressKey = "zetamac.openAI.server"
    let endpoint: URL
    let accessToken: String

    static var usesFixture: Bool {
        #if DEBUG && targetEnvironment(simulator)
        ProcessInfo.processInfo.arguments.contains("-test-openai-tts")
        #else
        false
        #endif
    }

    static func load() -> Self? {
        if usesFixture {
            return Self(endpoint: URL(string: "http://127.0.0.1:8787/speech")!,
                        accessToken: "test-zetamac-tts-fixture-token")
        }
        guard let address = UserDefaults.standard.string(forKey: addressKey),
              let endpoint = speechEndpoint(address), let token = SpeechServerToken.load() else { return nil }
        return Self(endpoint: endpoint, accessToken: token)
    }

    static func speechEndpoint(_ address: String) -> URL? {
        guard let parts = URLComponents(string: address), let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.scheme?.lowercased() == "https" else { return nil }
        return parts.url?.appendingPathComponent("speech")
    }
}

struct OpenAISpeechRequest: Encodable, Equatable, Sendable {
    let input: String
    let voice: String
    let vibe: String
    var practice = false
}

enum OpenAISpeechClient {
    struct Failure: LocalizedError, Decodable {
        let error: String
        var errorDescription: String? { error }
    }

    private static let previewSession = session(timeout: 65)
    private static let practiceSession = session(timeout: 3)

    static func audio(for speech: OpenAISpeechRequest, using connection: OpenAISpeechConnection) async throws -> Data {
        let session = speech.practice ? practiceSession : previewSession
        var request = URLRequest(url: connection.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(connection.accessToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(speech)
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw (try? JSONDecoder().decode(Failure.self, from: data))
                ?? Failure(error: "The speech server couldn't generate audio.")
        }
        guard data.count <= 8 * 1024 * 1024, http.mimeType == "audio/wav" else {
            throw Failure(error: "The speech server returned an unsupported audio file.")
        }
        return data
    }

    private static func session(timeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        return URLSession(configuration: config, delegate: SpeechRedirectBlocker(), delegateQueue: nil)
    }
}

enum SpeechServerToken {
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

private final class SpeechRedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
