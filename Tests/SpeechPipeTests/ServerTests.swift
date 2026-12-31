import Foundation
import Testing
@testable import SpeechPipe

private struct Counter: SpeechEngine {
    func transcribe(_ samples: [Float]) async throws -> String { "\(samples.count) samples" }
}

@Suite struct ServerTests {
    private func ask(_ url: String, body: Data? = nil, headers: [String: String] = [:]) async throws -> (Int, [String: Any]) {
        var request = URLRequest(url: try #require(URL(string: url)))
        request.httpMethod = body == nil ? "GET" : "POST"
        request.httpBody = body
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await URLSession.shared.data(for: request)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, object)
    }

    private func form(_ file: Data) -> Data {
        Data("--b\r\nContent-Disposition: form-data; name=\"model\"\r\n\r\nany\r\n--b\r\nContent-Disposition: form-data; name=\"file\"; filename=\"a.wav\"\r\nContent-Type: audio/wav\r\n\r\n".utf8)
            + file + Data("\r\n--b--\r\n".utf8)
    }

    @Test func answersLikeAnOpenAISpeechServer() async throws {
        let server = try SpeechServer(port: 47_911, model: "test", engine: Counter())
        let port = try await server.start()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(port)"
        let type = ["Content-Type": "multipart/form-data; boundary=b"]

        let models = try await ask("\(base)/v1/models")
        #expect((models.1["data"] as? [[String: Any]])?.first?["id"] as? String == "test")

        let speech = form(Wav.data(from: [Float](repeating: 0.1, count: 32_000)))
        let heard = try await ask("\(base)/v1/audio/transcriptions", body: speech, headers: type)
        #expect(heard.0 == 200 && heard.1["text"] as? String == "32000 samples")

        #expect(try await ask("\(base)/v1/audio/transcriptions", body: form(Data("mp3".utf8)), headers: type).0 == 400)
        #expect(try await ask("\(base)/v1/chat/completions", body: Data(), headers: [:]).0 == 404)
        let page = type.merging(["Origin": "https://example.com"]) { $1 }
        #expect(try await ask("\(base)/v1/audio/transcriptions", body: speech, headers: page).0 == 403)
    }

    @Test func wavThereAndBack() throws {
        let samples: [Float] = [0, 0.5, -0.5, 1, -1]
        let back = try Wav.samples(from: Wav.data(from: samples))
        #expect(back.count == samples.count)
        #expect(zip(back, samples).allSatisfy { abs($0 - $1) < 0.001 })
        #expect(throws: WavError.self) { try Wav.samples(from: Wav.data(from: samples, sampleRate: 44_100)) }
        #expect(throws: WavError.self) { try Wav.samples(from: Data("RIFF".utf8)) }
    }

    @Test func requestInPieces() {
        let whole = Data("POST /v1/x?a=1 HTTP/1.1\r\nContent-Length: 4\r\nExpect: 100-continue\r\n\r\nabcd".utf8)
        #expect(HttpRequest.read(whole.prefix(20)) == .needsMore(continueFirst: false))
        #expect(HttpRequest.read(whole.dropLast(4)) == .needsMore(continueFirst: true))
        #expect(HttpRequest.read(whole.dropLast(1)) == .needsMore(continueFirst: false))
        guard case .complete(let request) = HttpRequest.read(whole) else { Issue.record("not complete"); return }
        #expect(request.path == "/v1/x" && request.body == Data("abcd".utf8))
        #expect(HttpRequest.read(Data("POST / HTTP/1.1\r\nContent-Length: 99999999999\r\n\r\n".utf8)) == .refused(413, "the sound is too long"))
        #expect(HttpRequest.read(Data("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n".utf8)) == .refused(411, "send a Content-Length"))
    }

    @Test func serveComesFirst() throws {
        var arguments = ["coreml-stt", "--serve", "47800", "--engine", "fluidvoice"]
        #expect(try Arguments.takeServe(&arguments) == 47_800)
        #expect(try Arguments.parse(arguments) == .fluidVoice(port: 47_733))
        var plain = ["coreml-stt", "/m"]
        #expect(try Arguments.takeServe(&plain) == nil)
    }
}
