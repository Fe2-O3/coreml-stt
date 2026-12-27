import Testing
@testable import SpeechPipe

@Suite struct ArgumentsTests {
    @Test func defaultMini() throws {
        let config = try Arguments.parse(["coreml-stt", "/models/mini"])
        #expect(config == .fluidAudio(model: .mini, folder: "/models/mini"))
    }

    @Test func explicitEngines() throws {
        #expect(try Arguments.parse(["coreml-stt", "--engine", "mini", "/m"]) == .fluidAudio(model: .mini, folder: "/m"))
        #expect(try Arguments.parse(["coreml-stt", "--engine", "pico", "/p"]) == .fluidAudio(model: .pico, folder: "/p"))
        #expect(try Arguments.parse(["coreml-stt", "--engine", "v2", "/v2"]) == .fluidAudio(model: .v2, folder: "/v2"))
        #expect(try Arguments.parse(["coreml-stt", "--engine", "v3", "/v3"]) == .fluidAudio(model: .v3, folder: "/v3"))
    }

    @Test func fluidVoiceDefaultPort() throws {
        let config = try Arguments.parse(["coreml-stt", "--engine", "fluidvoice"])
        #expect(config == .fluidVoice(port: 47733))
    }

    @Test func fluidVoiceCustomPort() throws {
        #expect(try Arguments.parse(["coreml-stt", "--engine", "fluidvoice", "--port", "9999"]) == .fluidVoice(port: 9999))
        #expect(try Arguments.parse(["coreml-stt", "--engine", "fluidvoice", "--port=8080"]) == .fluidVoice(port: 8080))
    }

    @Test func missingArgs() {
        #expect(throws: ArgumentsError.self) {
            try Arguments.parse(["coreml-stt"])
        }
    }

    @Test func unknownEngine() {
        do {
            _ = try Arguments.parse(["coreml-stt", "--engine", "whisper", "/m"])
            Issue.record("expected error")
        } catch let error as ArgumentsError {
            #expect(error.description.contains("unknown engine: whisper"))
        } catch {
            Issue.record("wrong error: \(error)")
        }
    }

    @Test func missingFolder() {
        do {
            _ = try Arguments.parse(["coreml-stt", "--engine", "mini"])
            Issue.record("expected error")
        } catch let error as ArgumentsError {
            #expect(error.description.contains("missing model folder"))
        } catch {
            Issue.record("wrong error: \(error)")
        }
    }

    @Test func badPort() {
        for value in ["0", "65536", "-1", "abc", "12.5"] {
            do {
                _ = try Arguments.parse(["coreml-stt", "--engine", "fluidvoice", "--port", value])
                Issue.record("expected error for \(value)")
            } catch let error as ArgumentsError {
                #expect(error.description.contains("bad port"))
                #expect(error.description.contains("1...65535"))
            } catch {
                Issue.record("wrong error for \(value): \(error)")
            }
        }
    }

    @Test func missingPortValue() {
        do {
            _ = try Arguments.parse(["coreml-stt", "--engine", "fluidvoice", "--port"])
            Issue.record("expected error")
        } catch let error as ArgumentsError {
            #expect(error.description.contains("missing port value"))
        } catch {
            Issue.record("wrong error: \(error)")
        }
    }

    @Test func missingEngineName() {
        do {
            _ = try Arguments.parse(["coreml-stt", "--engine"])
            Issue.record("expected error")
        } catch let error as ArgumentsError {
            #expect(error.description.contains("missing engine name"))
        } catch {
            Issue.record("wrong error: \(error)")
        }
    }

    @Test func unexpectedArgument() {
        #expect(throws: ArgumentsError.self) {
            try Arguments.parse(["coreml-stt", "--engine", "mini", "/m", "extra"])
        }
        #expect(throws: ArgumentsError.self) {
            try Arguments.parse(["coreml-stt", "--engine", "fluidvoice", "extra"])
        }
    }

    @Test func unknownOption() {
        do {
            _ = try Arguments.parse(["coreml-stt", "--wat"])
            Issue.record("expected error")
        } catch let error as ArgumentsError {
            #expect(error.description.contains("unknown option"))
        } catch {
            Issue.record("wrong error: \(error)")
        }
    }
}
