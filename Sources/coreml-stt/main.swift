import FluidAudio
import Foundation

// Speech to text on Core ML for a program in any language. No network, no microphone:
// it reads audio from standard input and writes text to standard output.
//
//   coreml-stt <Parakeet Mini folder>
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

let arguments = CommandLine.arguments
let version = AsrModelVersion.fluidParakeetMini
guard arguments.count == 2 else { fail("usage: coreml-stt <Parakeet Mini folder>") }

let manager = AsrManager(
    config: ASRConfig(tdtConfig: TdtConfig(blankId: version.blankId), encoderHiddenSize: version.encoderHiddenSize)
)
do {
    let folder = URL(fileURLWithPath: arguments[1], isDirectory: true)
    try await manager.initialize(models: AsrModels.loadLocalOnly(from: folder, version: version))
    try say(["ready": true])

    while let header = try read(4) {
        let count = Int(header.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) })
        guard count <= 16_000 * 600 else { fail("a sentence of \(count) samples is over ten minutes") }
        guard let bytes = try read(count * 4) else { fail("the input ended inside a sentence") }
        var samples = bytes.withUnsafeBytes { raw in
            (0..<count).map { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self))) }
        }
        // FluidAudio refuses less than one second.
        if count < 16_000 { samples += [Float](repeating: 0, count: 19_200 - count) }
        let started = DispatchTime.now().uptimeNanoseconds
        do {
            let text = count == 0 ? "" : try await manager.transcribe(samples, source: .system).text
            let ms = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
            try say(["text": text, "ms": (ms * 10).rounded() / 10])
        } catch {
            try say(["error": "\(error)"])
        }
    }
} catch {
    fail("\(error)")
}
