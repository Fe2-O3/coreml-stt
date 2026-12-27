import FluidAudio
import Foundation

public struct FluidAudioEngine: SpeechEngine {
    private let manager: AsrManager

    public init(model: FluidAudioModel, folder: String) async throws {
        let version = model.asrVersion
        let manager = AsrManager(
            config: ASRConfig(tdtConfig: TdtConfig(blankId: version.blankId), encoderHiddenSize: version.encoderHiddenSize)
        )
        let url = URL(fileURLWithPath: folder, isDirectory: true)
        try await manager.initialize(models: AsrModels.loadLocalOnly(from: url, version: version))
        self.manager = manager
    }

    public func transcribe(_ samples: [Float]) async throws -> String {
        guard !samples.isEmpty else { return "" }
        var padded = samples
        // FluidAudio refuses less than one second.
        if padded.count < 16_000 {
            padded += [Float](repeating: 0, count: 19_200 - padded.count)
        }
        return try await manager.transcribe(padded, source: .system).text
    }
}

extension FluidAudioModel {
    var asrVersion: AsrModelVersion {
        switch self {
        case .mini: return .fluidParakeetMini
        case .pico: return .fluidParakeetPico
        case .v2: return .v2
        case .v3: return .v3
        }
    }
}
