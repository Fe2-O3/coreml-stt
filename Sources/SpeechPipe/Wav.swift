import Foundation

public enum Wav {
    public static func data(from samples: [Float], sampleRate: UInt32 = 16_000) -> Data {
        let channels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let bytesPerSample = UInt32(bitsPerSample / 8)
        let dataSize = UInt32(samples.count) * bytesPerSample
        let byteRate = sampleRate * UInt32(channels) * bytesPerSample
        let blockAlign = channels * UInt16(bytesPerSample)

        var data = Data(capacity: 44 + Int(dataSize))
        data.appendASCII("RIFF")
        data.appendLE(UInt32(36) + dataSize)
        data.appendASCII("WAVE")
        data.appendASCII("fmt ")
        data.appendLE(UInt32(16))
        data.appendLE(UInt16(1))
        data.appendLE(channels)
        data.appendLE(sampleRate)
        data.appendLE(byteRate)
        data.appendLE(blockAlign)
        data.appendLE(bitsPerSample)
        data.appendASCII("data")
        data.appendLE(dataSize)

        for sample in samples {
            let clamped = max(-1.0 as Float, min(1.0 as Float, sample))
            data.appendLE(Int16((clamped * 32767).rounded()))
        }
        return data
    }
}

private extension Data {
    mutating func appendASCII(_ string: String) {
        append(contentsOf: string.utf8)
    }

    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}

public struct WavError: Error, CustomStringConvertible {
    public let description = "send a WAV file with 16 kHz mono sound in 16 bits"
}

extension Wav {
    /// The sound of a 16 kHz mono WAV file with 16 bits.
    public static func samples(from data: Data) throws -> [Float] {
        let bytes = [UInt8](data)
        func number(_ at: Int, _ count: Int) -> Int {
            (0..<count).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) }
        }
        func name(_ at: Int) -> String { String(decoding: bytes[at..<at + 4], as: UTF8.self) }
        guard bytes.count >= 12, name(0) == "RIFF", name(8) == "WAVE" else { throw WavError() }
        var at = 12, known = false
        while at + 8 <= bytes.count {
            let size = number(at + 4, 4), start = at + 8
            switch name(at) {
            case "fmt ":
                guard size >= 16, start + 16 <= bytes.count, [1, 0xFFFE].contains(number(start, 2)), number(start + 2, 2) == 1,
                      number(start + 4, 4) == 16_000, number(start + 14, 2) == 16
                else { throw WavError() }
                known = true
            case "data":
                guard known else { throw WavError() }
                // A streamed file may give no real size.
                let count = min(size, bytes.count - start) / 2
                return (0..<count).map { Float(Int16(truncatingIfNeeded: number(start + 2 * $0, 2))) / 32_768 }
            default: break
            }
            at = start + size + size % 2
        }
        throw WavError()
    }
}
