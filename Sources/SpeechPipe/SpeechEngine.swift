public protocol SpeechEngine: Sendable {
    func transcribe(_ samples: [Float]) async throws -> String
}
