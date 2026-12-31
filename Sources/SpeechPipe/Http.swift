import Foundation

/// The little of HTTP that a speech request needs.
public struct HttpRequest: Equatable, Sendable {
    public var method = ""
    public var path = ""
    public var headers: [String: String] = [:]
    public var body = Data()

    public enum Progress: Equatable, Sendable {
        case needsMore(continueFirst: Bool)
        case complete(HttpRequest)
        case refused(Int, String)
    }

    static let maxBody = 40 * 1024 * 1024 // about 20 minutes of sound
    private static let maxHead = 32 * 1024

    public static func read(_ data: Data) -> Progress {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count > maxHead ? .refused(431, "the request's head is too long") : .needsMore(continueFirst: false)
        }
        var lines = String(decoding: data[data.startIndex..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let first = lines.removeFirst().split(separator: " ")
        guard first.count == 3 else { return .refused(400, "not an HTTP request") }
        var request = HttpRequest()
        request.method = String(first[0])
        request.path = String(first[1].split(separator: "?", omittingEmptySubsequences: false)[0])
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            request.headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        if request.headers["transfer-encoding"] != nil { return .refused(411, "send a Content-Length") }
        guard let length = Int(request.headers["content-length"] ?? "0"), length >= 0 else {
            return .refused(400, "bad Content-Length")
        }
        guard length <= maxBody else { return .refused(413, "the sound is too long") }
        let body = data[end.upperBound...]
        guard body.count >= length else {
            return .needsMore(continueFirst: body.isEmpty && request.headers["expect"]?.lowercased() == "100-continue")
        }
        request.body = Data(body.prefix(length))
        return .complete(request)
    }

    /// The bytes of one field of a multipart form.
    public func formField(_ name: String) -> Data? {
        guard let type = headers["content-type"], type.lowercased().hasPrefix("multipart/form-data"),
              let mark = type.range(of: "boundary=")
        else { return nil }
        let boundary = type[mark.upperBound...].prefix { $0 != ";" }.trimmingCharacters(in: ["\"", " "])
        let edge = Data("--\(boundary)".utf8), blank = Data("\r\n\r\n".utf8)
        guard !boundary.isEmpty, var start = body.range(of: edge)?.upperBound else { return nil }
        while let next = body.range(of: Data("\r\n".utf8) + edge, in: start..<body.endIndex) {
            let part = body[start..<next.lowerBound]
            start = next.upperBound
            guard let gap = part.range(of: blank) else { continue }
            let head = String(decoding: part[part.startIndex..<gap.lowerBound], as: UTF8.self)
            if head.contains("; name=\"\(name)\"") { return Data(part[gap.upperBound...]) }
        }
        return nil
    }

    public static func response(_ status: Int, _ object: [String: Any]) -> Data {
        let body = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
        let head = "HTTP/1.1 \(status) \(status == 200 ? "OK" : "Error")\r\nContent-Type: application/json\r\n"
            + "Content-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        return Data(head.utf8) + body
    }
}
