import Foundation

/// One JSON-RPC 2.0 message, one line on the wire. MCP over stdio and the
/// link between `buchhalter-mcp` and the app both send newline-delimited
/// messages; a message never contains a raw newline, because JSON escapes it.
public enum JSONRPCMessage: Sendable, Equatable {
    case request(id: JSONValue, method: String, params: JSONValue?)
    case notification(method: String, params: JSONValue?)
    case response(id: JSONValue, result: JSONValue)
    case error(id: JSONValue?, code: Int, message: String)

    // MARK: Codes

    public static let parseError = -32700
    public static let invalidRequest = -32600
    public static let methodNotFound = -32601
    public static let invalidParams = -32602
    public static let internalError = -32603

    // MARK: Decoding

    public enum DecodingError: Error, Equatable {
        /// Not JSON at all, such as an HTTP request line.
        case notJSON
        /// JSON, but not a JSON-RPC 2.0 message.
        case notJSONRPC
    }

    public static func decode(_ line: String) throws -> JSONRPCMessage {
        try decode(Data(line.utf8))
    }

    public static func decode(_ data: Data) throws -> JSONRPCMessage {
        guard let value = try? JSONValue.decode(data) else { throw DecodingError.notJSON }
        guard value["jsonrpc"]?.string == "2.0" else { throw DecodingError.notJSONRPC }
        let id = value["id"]
        if let method = value["method"]?.string {
            if let id, !id.isNull { return .request(id: id, method: method, params: value["params"]) }
            return .notification(method: method, params: value["params"])
        }
        if let error = value["error"] {
            return .error(
                id: id.flatMap { $0.isNull ? nil : $0 },
                code: error["code"]?.int ?? internalError,
                message: error["message"]?.string ?? ""
            )
        }
        if let id, let result = value["result"] { return .response(id: id, result: result) }
        throw DecodingError.notJSONRPC
    }

    // MARK: Encoding

    public var json: JSONValue {
        switch self {
        case .request(let id, let method, let params):
            .fields([("jsonrpc", .string("2.0")), ("id", id), ("method", .string(method)), ("params", params)])
        case .notification(let method, let params):
            .fields([("jsonrpc", .string("2.0")), ("method", .string(method)), ("params", params)])
        case .response(let id, let result):
            .fields([("jsonrpc", .string("2.0")), ("id", id), ("result", result)])
        case .error(let id, let code, let message):
            .fields([
                ("jsonrpc", .string("2.0")), ("id", id ?? .null),
                ("error", .fields([("code", .number(Double(code))), ("message", .string(message))])),
            ])
        }
    }

    /// The message and its newline, ready to write.
    public var line: Data {
        var data = json.encodedData()
        data.append(0x0A)
        return data
    }
}

/// Splits a byte stream into lines. Bytes after the last newline wait for more.
public struct LineBuffer: Sendable {
    private var pending = Data()

    public init() {}

    public mutating func append(_ data: Data) -> [Data] {
        pending.append(data)
        var lines: [Data] = []
        while let index = pending.firstIndex(of: 0x0A) {
            var line = pending[pending.startIndex..<index]
            if line.last == 0x0D { line = line.dropLast() }
            if !line.isEmpty { lines.append(Data(line)) }
            pending = Data(pending[pending.index(after: index)...])
        }
        return lines
    }
}
