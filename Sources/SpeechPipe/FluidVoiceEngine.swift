import Foundation

public struct FluidVoiceEngine: SpeechEngine {
    private let session: URLSession
    private let baseURL: URL
    private let delegate: NoRedirects

    public init(port: Int) async throws {
        guard (1...65535).contains(port) else {
            throw FluidVoiceError.message("bad port: \(port) (expected 1...65535)")
        }
        guard let baseURL = URL(string: "http://127.0.0.1:\(port)") , baseURL.host == "127.0.0.1" else {
            throw FluidVoiceError.message("bad port: \(port)")
        }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 60
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.waitsForConnectivity = false
        config.connectionProxyDictionary = [
            "HTTPEnable": 0,
            "HTTPSEnable": 0,
        ]
        let delegate = NoRedirects()
        self.session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        self.baseURL = baseURL
        self.delegate = delegate

        var request = URLRequest(url: baseURL.appending(path: "/v1/health"))
        request.httpMethod = "GET"
        request.timeoutInterval = 60
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw FluidVoiceError.message("FluidVoice is not answering; open it and turn on its local API")
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw FluidVoiceError.message("port \(port) answered with \(status): \(String(decoding: data.prefix(300), as: UTF8.self))")
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["status"] as? String == "ok"
        else {
            throw FluidVoiceError.message("FluidVoice is not answering; open it and turn on its local API")
        }
    }

    public func transcribe(_ samples: [Float]) async throws -> String {
        let url = baseURL.appending(path: "/v1/transcribe")
        guard url.host == "127.0.0.1" else {
            throw FluidVoiceError.message("refusing host: \(url.host ?? "?")")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        request.setValue("audio.wav", forHTTPHeaderField: "X-Filename")
        request.httpBody = Wav.data(from: samples)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw FluidVoiceError.message("FluidVoice request failed: \(error.localizedDescription)")
        }
        guard let http = response as? HTTPURLResponse else {
            throw FluidVoiceError.message("FluidVoice gave no HTTP response")
        }
        guard http.statusCode == 200 else {
            let body = String(decoding: data, as: UTF8.self)
            let trimmed = body.count > 300 ? String(body.prefix(300)) : body
            throw FluidVoiceError.message(trimmed)
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = object["text"] as? String
        else {
            let body = String(decoding: data, as: UTF8.self)
            let trimmed = body.count > 300 ? String(body.prefix(300)) : body
            throw FluidVoiceError.message("unexpected answer: \(trimmed)")
        }
        return text
    }
}

public enum FluidVoiceError: Error, Equatable, CustomStringConvertible {
    case message(String)

    public var description: String {
        switch self {
        case .message(let text): return text
        }
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
