import Foundation
import Network

/// OpenAI's speech route on this Mac only: POST /v1/audio/transcriptions, and
/// GET /v1/models with the one model there is.
public final class SpeechServer: Sendable {
    private let listener: NWListener
    private let turns: Turns
    private let model: String
    private let queue = DispatchQueue(label: "coreml-stt.server")

    public init(port: Int, model: String, engine: any SpeechEngine) throws {
        guard let number = UInt16(exactly: port), let local = NWEndpoint.Port(rawValue: number) else {
            throw ArgumentsError.message("bad port: \(port)")
        }
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        // Bound to loopback: nothing on the network can reach it.
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: local)
        listener = try NWListener(using: parameters)
        turns = Turns(engine: engine)
        self.model = model
    }

    /// Returns once it listens; throws when the port is taken.
    public func start() async throws -> Int {
        listener.newConnectionHandler = { [self] connection in
            connection.start(queue: queue)
            receive(connection, Data())
        }
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let once = Once()
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready: once.run { done.resume() }
                case .failed(let error), .waiting(let error): once.run { done.resume(throwing: error) }
                default: break
                }
            }
            listener.start(queue: queue)
        }
        return Int(listener.port?.rawValue ?? 0)
    }

    public func stop() { listener.cancel() }

    private func receive(_ connection: NWConnection, _ earlier: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [self] part, _, ended, error in
            let data = earlier + (part ?? Data())
            switch HttpRequest.read(data) {
            case .complete(let request):
                Task { send(connection, await answer(request)) }
            case .refused(let status, let message):
                send(connection, Self.failure(status, message))
            case .needsMore(let continueFirst):
                guard error == nil, !ended else { return connection.cancel() }
                if continueFirst {
                    connection.send(content: Data("HTTP/1.1 100 Continue\r\n\r\n".utf8), completion: .idempotent)
                }
                receive(connection, data)
            }
        }
    }

    private func send(_ connection: NWConnection, _ response: Data) {
        connection.send(content: response, isComplete: true, completion: .contentProcessed { _ in connection.cancel() })
    }

    func answer(_ request: HttpRequest) async -> Data {
        // A web page may not use it.
        if request.headers["origin"] != nil { return Self.failure(403, "not for web pages") }
        switch (request.method, request.path) {
        case ("GET", "/v1/models"):
            return HttpRequest.response(200, ["object": "list", "data": [["id": model, "object": "model"]]])
        case ("POST", "/v1/audio/transcriptions"):
            guard let file = request.formField("file") else { return Self.failure(400, "the form has no file") }
            do {
                return HttpRequest.response(200, ["text": try await turns.transcribe(try Wav.samples(from: file))])
            } catch let error as WavError {
                return Self.failure(400, "\(error)")
            } catch {
                return Self.failure(500, "\(error)")
            }
        default:
            return Self.failure(404, "no \(request.method) \(request.path) here")
        }
    }

    private static func failure(_ status: Int, _ message: String) -> Data {
        HttpRequest.response(status, ["error": ["message": message]])
    }
}

/// One sentence at a time, in order: the models are not made for more.
private actor Turns {
    private let engine: any SpeechEngine
    private var last: Task<String, Error>?

    init(engine: any SpeechEngine) { self.engine = engine }

    func transcribe(_ samples: [Float]) async throws -> String {
        let turn = Task { [last, engine] in
            _ = try? await last?.value
            return samples.isEmpty ? "" : try await engine.transcribe(samples)
        }
        last = turn
        return try await turn.value
    }
}

private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var isDone = false

    func run(_ body: () -> Void) {
        let first = lock.withLock { defer { isDone = true }; return !isDone }
        if first { body() }
    }
}
