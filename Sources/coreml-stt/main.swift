import Foundation
import SpeechPipe

// Speech to text on Core ML for a program in any language. No microphone, and no network but FluidVoice on this Mac:
// it reads audio from standard input and writes text to standard output.
//
//   coreml-stt --engine mini|pico|v2|v3 <model folder>     Core ML through FluidAudio, local files only
//   coreml-stt --engine fluidvoice [--port 47733]          whatever speech model is chosen in the FluidVoice app
//   coreml-stt <folder>                                    as before: mini
//   coreml-stt --serve 47800 <any of the above>            the same as a server on this Mac, with OpenAI's speech route
//
// Out, once loaded:  {"ready":true}
// In, per sentence:  sample count (UInt32, little endian), then that many Float32 samples, 16 kHz mono
// Out, per sentence: {"ms":41.2,"text":"open safari"}  or  {"error":"…"}
// End of input ends the program.

func say(_ object: [String: Any]) throws {
    var line = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
    line.append(0x0A)
    try FileHandle.standardOutput.write(contentsOf: line)
}

func fail(_ message: String) -> Never {
    try? FileHandle.standardError.write(contentsOf: Data((message + "\n").utf8))
    exit(1)
}

/// Exactly `count` bytes; nil at the end of input.
func read(_ count: Int) throws -> Data? {
    var data = Data()
    while data.count < count {
        guard let part = try FileHandle.standardInput.read(upToCount: count - data.count), !part.isEmpty else { return nil }
        data.append(part)
    }
    return data
}

func makeEngine(_ config: EngineConfig) async throws -> any SpeechEngine {
    switch config {
    case .fluidAudio(let model, let folder):
        return try await FluidAudioEngine(model: model, folder: folder)
    case .fluidVoice(let port):
        return try await FluidVoiceEngine(port: port)
    }
}

do {
    var arguments = CommandLine.arguments
    let port = try Arguments.takeServe(&arguments)
    let config = try Arguments.parse(arguments)
    let engine = try await makeEngine(config)
    if let port {
        let name = if case .fluidAudio(let model, _) = config { "parakeet-\(model.rawValue)" } else { "fluidvoice" }
        let server = try SpeechServer(port: port, model: name, engine: engine)
        try say(["ready": true, "url": "http://127.0.0.1:\(try await server.start())"])
        while true { try await Task.sleep(for: .seconds(86_400)) }
    }
    try say(["ready": true])

    while let header = try read(4) {
        let count = Int(header.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) })
        guard count <= 16_000 * 600 else { fail("a sentence of \(count) samples is over ten minutes") }
        guard let bytes = try read(count * 4) else { fail("the input ended inside a sentence") }
        let samples = bytes.withUnsafeBytes { raw in
            (0..<count).map { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self))) }
        }
        let started = DispatchTime.now().uptimeNanoseconds
        do {
            let text = samples.isEmpty ? "" : try await engine.transcribe(samples)
            let ms = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
            try say(["text": text, "ms": (ms * 10).rounded() / 10])
        } catch {
            try say(["error": "\(error)"])
        }
    }
} catch {
    fail("\(error)")
}
