import AVFoundation
import Foundation

// Starts coreml-stt as another program would and sends it clips through a pipe.
//   pipe-check <coreml-stt> <Parakeet Mini folder> <folder with NAME.wav and NAME.txt>

func words(_ text: String) -> String {
    text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.joined(separator: " ")
}

let arguments = CommandLine.arguments
guard arguments.count == 4 else { print("usage: pipe-check <coreml-stt> <Parakeet Mini folder> <clips>"); exit(2) }
let helper = Process(), input = Pipe(), output = Pipe()
helper.executableURL = URL(fileURLWithPath: arguments[1])
helper.arguments = [arguments[2]]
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
try helper.run()
guard answer()["ready"] as? Bool == true else { print("not ready"); exit(1) }
print("ready after \(clock.now - loading)")

let folder = URL(fileURLWithPath: arguments[3], isDirectory: true)
let clips = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "wav" }.sorted { $0.path < $1.path }
var right = 0
var times: [Double] = []
for clip in clips {
    let file = try AVAudioFile(forReading: clip, commonFormat: .pcmFormatFloat32, interleaved: false)
    guard file.processingFormat.sampleRate == 16_000, file.processingFormat.channelCount == 1 else { print("\(clip.path): not 16 kHz mono"); exit(1) }
    let sound = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: sound)
    var message = Data()
    withUnsafeBytes(of: UInt32(sound.frameLength).littleEndian) { message.append(contentsOf: $0) }
    message.append(Data(bytes: sound.floatChannelData![0], count: Int(sound.frameLength) * 4))
    let sent = clock.now
    try input.fileHandleForWriting.write(contentsOf: message)
    let reply = answer()
    let took = clock.now - sent
    times.append(Double(took.components.attoseconds) / 1e15 + Double(took.components.seconds) * 1000)
    let wanted = try String(contentsOf: clip.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
    let heard = reply["text"] as? String ?? "ERROR \(reply["error"] ?? "")"
    if words(heard) == words(wanted) { right += 1 } else { print("  wanted \(words(wanted)) | heard \(words(heard))") }
}
try input.fileHandleForWriting.close()
helper.waitUntilExit()
times.sort()
print("\(right) of \(clips.count) exactly right; there and back, median \(Int(times[times.count / 2])) ms, slowest \(Int(times.last!)) ms; exit \(helper.terminationStatus)")
