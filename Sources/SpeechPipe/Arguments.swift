import Foundation

public enum FluidAudioModel: String, CaseIterable, Sendable, Equatable {
    case mini, pico, v2, v3
}

public enum EngineConfig: Sendable, Equatable {
    case fluidAudio(model: FluidAudioModel, folder: String)
    case fluidVoice(port: Int)
}

public enum ArgumentsError: Error, Equatable, CustomStringConvertible {
    case message(String)

    public var description: String {
        switch self {
        case .message(let text): return text
        }
    }
}

public enum Arguments {
    public static let usage =
        "usage: coreml-stt --engine mini|pico|v2|v3 <model folder>\n"
        + "       coreml-stt --engine fluidvoice [--port 47733]\n"
        + "       coreml-stt <folder>\n"
        + "       coreml-stt --serve 47800 <any of the above>"

    /// Takes "--serve <port>" out of the front; nil without it.
    public static func takeServe(_ arguments: inout [String]) throws -> Int? {
        guard arguments.count > 1, arguments[1] == "--serve" else { return nil }
        guard arguments.count > 2 else { throw ArgumentsError.message("missing port value") }
        let port = try parsePort(arguments[2])
        arguments.removeSubrange(1...2)
        return port
    }

    public static func parse(_ arguments: [String]) throws -> EngineConfig {
        let args = Array(arguments.dropFirst())
        guard let first = args.first else {
            throw ArgumentsError.message(usage)
        }

        if first == "--engine" {
            return try parseEngine(Array(args.dropFirst()))
        }

        if first.hasPrefix("--") {
            throw ArgumentsError.message("unknown option: \(first)\n\(usage)")
        }

        guard args.count == 1 else {
            throw ArgumentsError.message(usage)
        }
        return .fluidAudio(model: .mini, folder: first)
    }

    private static func parseEngine(_ args: [String]) throws -> EngineConfig {
        guard let name = args.first else {
            throw ArgumentsError.message("missing engine name\n\(usage)")
        }

        switch name {
        case "fluidvoice":
            return try parseFluidVoice(Array(args.dropFirst()))
        case "mini", "pico", "v2", "v3":
            guard let model = FluidAudioModel(rawValue: name) else {
                throw ArgumentsError.message("unknown engine: \(name)")
            }
            let rest = Array(args.dropFirst())
            guard let folder = rest.first else {
                throw ArgumentsError.message("missing model folder for engine \(name)\n\(usage)")
            }
            guard rest.count == 1 else {
                throw ArgumentsError.message("unexpected argument: \(rest[1])\n\(usage)")
            }
            return .fluidAudio(model: model, folder: folder)
        default:
            throw ArgumentsError.message("unknown engine: \(name)")
        }
    }

    private static func parseFluidVoice(_ args: [String]) throws -> EngineConfig {
        var port = 47733
        var index = 0
        while index < args.count {
            let arg = args[index]
            if arg == "--port" {
                guard index + 1 < args.count else {
                    throw ArgumentsError.message("missing port value")
                }
                port = try parsePort(args[index + 1])
                index += 2
                continue
            }
            if arg.hasPrefix("--port=") {
                let value = String(arg.dropFirst("--port=".count))
                port = try parsePort(value)
                index += 1
                continue
            }
            throw ArgumentsError.message("unexpected argument: \(arg)\n\(usage)")
        }
        return .fluidVoice(port: port)
    }

    private static func parsePort(_ value: String) throws -> Int {
        guard let port = Int(value), (1...65535).contains(port) else {
            throw ArgumentsError.message("bad port: \(value) (expected 1...65535)")
        }
        return port
    }
}
