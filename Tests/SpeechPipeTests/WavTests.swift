import Testing
import Foundation
@testable import SpeechPipe

@Suite struct WavTests {
    @Test func headerAndLength() {
        let samples: [Float] = [0.0, 0.5, -0.5]
        let data = Wav.data(from: samples)

        #expect(data.count == 44 + samples.count * 2)

        #expect(String(data: data[0..<4], encoding: .ascii) == "RIFF")
        #expect(String(data: data[8..<12], encoding: .ascii) == "WAVE")
        #expect(String(data: data[12..<16], encoding: .ascii) == "fmt ")
        #expect(String(data: data[36..<40], encoding: .ascii) == "data")

        #expect(readU32LE(data, 4) == UInt32(36 + samples.count * 2))
        #expect(readU32LE(data, 16) == 16)
        #expect(readU16LE(data, 20) == 1)
        #expect(readU16LE(data, 22) == 1)
        #expect(readU32LE(data, 24) == 16_000)
        #expect(readU32LE(data, 28) == 32_000)
        #expect(readU16LE(data, 32) == 2)
        #expect(readU16LE(data, 34) == 16)
        #expect(readU32LE(data, 40) == UInt32(samples.count * 2))
    }

    @Test func emptySamples() {
        let data = Wav.data(from: [])
        #expect(data.count == 44)
        #expect(readU32LE(data, 40) == 0)
        #expect(readU32LE(data, 4) == 36)
    }

    @Test func clamping() {
        let data = Wav.data(from: [2.0, -2.0, 1.0, -1.0])
        #expect(readI16LE(data, 44) == 32767)
        #expect(readI16LE(data, 46) == -32767)
        #expect(readI16LE(data, 48) == 32767)
        #expect(readI16LE(data, 50) == -32767)
    }

    @Test func sampleEncoding() {
        let data = Wav.data(from: [0.0])
        #expect(readI16LE(data, 44) == 0)
    }
}

private func readU16LE(_ data: Data, _ offset: Int) -> UInt16 {
    data[offset..<offset + 2].withUnsafeBytes { $0.loadUnaligned(as: UInt16.self).littleEndian }
}

private func readU32LE(_ data: Data, _ offset: Int) -> UInt32 {
    data[offset..<offset + 4].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self).littleEndian }
}

private func readI16LE(_ data: Data, _ offset: Int) -> Int16 {
    data[offset..<offset + 2].withUnsafeBytes { $0.loadUnaligned(as: Int16.self).littleEndian }
}
