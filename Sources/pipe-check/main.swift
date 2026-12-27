import AVFoundation
import Foundation

// Starts coreml-stt as another program would and sends it clips through a pipe.
//   pipe-check <clips folder> -- <coreml-stt> <its arguments...>

func words(_ text: String) -> String {
    text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.joined(separator: " ")
}

func usage() -> Never {
    print("usage: pipe-check <clips folder> -- <coreml-stt> <its arguments...>")
    exit(2)
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard let separator = arguments.firstIndex(of: "--") else { usage() }
let before = Array(arguments[..<separator])
let command = Array(arguments[(separator + 1)...])
guard before.count == 1, let executable = command.first else { usage() }

let clipsFolder = before[0]
let helper = Process()
let input = Pipe()
let output = Pipe()
helper.executableURL = URL(fileURLWithPath: executable)
helper.arguments = Array(command.dropFirst())
helper.standardInput = input
helper.standardOutput = output

var buffer = Data()
@MainActor func answer() -> [String: Any] {
    while true {
        if let end = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<end]
            buffer = Data(buffer[(end + 1)...])
            return (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] ?? ["error": "not JSON"]
        }
        let part = output.fileHandleForReading.availableData
        if part.isEmpty { print("the helper stopped"); exit(1) }
        buffer.append(part)
    }
}

let clock = ContinuousClock()
let loading = clock.now
do {
    try helper.run()
} catch {
    print("could not start \(executable): \(error)")
    exit(1)
}
guard answer()["ready"] as? Bool == true else { print("not ready"); exit(1) }
print("ready after \(clock.now - loading)")

let folder = URL(fileURLWithPath: clipsFolder, isDirectory: true)
let clips: [URL]
do {
    clips = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "wav" }.sorted { $0.path < $1.path }
} catch {
    print("could not read clips folder: \(error)")
    exit(1)
}

var right = 0
var times: [Double] = []
for clip in clips {
    let file: AVAudioFile
    let sound: AVAudioPCMBuffer
    do {
        file = try AVAudioFile(forReading: clip, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard file.processingFormat.sampleRate == 16_000, file.processingFormat.channelCount == 1 else {
            print("\(clip.path): not 16 kHz mono")
            exit(1)
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
            print("\(clip.path): could not make audio buffer")
            exit(1)
        }
        try file.read(into: buffer)
        sound = buffer
    } catch {
        print("\(clip.path): \(error)")
        exit(1)
    }
    var message = Data()
    withUnsafeBytes(of: UInt32(sound.frameLength).littleEndian) { message.append(contentsOf: $0) }
    message.append(Data(bytes: sound.floatChannelData![0], count: Int(sound.frameLength) * 4))
    let sent = clock.now
    do {
        try input.fileHandleForWriting.write(contentsOf: message)
    } catch {
        print("could not write to helper: \(error)")
        exit(1)
    }
    let reply = answer()
    let took = clock.now - sent
    times.append(Double(took.components.attoseconds) / 1e15 + Double(took.components.seconds) * 1000)
    let wanted: String
    do {
        wanted = try String(contentsOf: clip.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
    } catch {
        print("\(clip.path): missing or unreadable .txt")
        exit(1)
    }
    let heard = reply["text"] as? String ?? "ERROR \(reply["error"] ?? "")"
    if words(heard) == words(wanted) { right += 1 } else { print("  wanted \(words(wanted)) | heard \(words(heard))") }
}
try? input.fileHandleForWriting.close()
helper.waitUntilExit()
times.sort()
if times.isEmpty {
    print("0 of \(clips.count) exactly right; exit \(helper.terminationStatus)")
} else {
    print("\(right) of \(clips.count) exactly right; there and back, median \(Int(times[times.count / 2])) ms, slowest \(Int(times.last!)) ms; exit \(helper.terminationStatus)")
}
