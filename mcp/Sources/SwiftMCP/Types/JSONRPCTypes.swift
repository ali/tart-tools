import Foundation

/// JSON-RPC 2.0 request ID (can be string, int, or null)
public enum RequestID: Codable, Hashable, Sendable {
    case string(String)
    case int(Int)
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let intValue = try? container.decode(Int.self) {
            self = .int(intValue)
        } else if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else {
            throw DecodingError.typeMismatch(
                RequestID.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Expected String, Int, or null"
                )
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}

/// JSON-RPC 2.0 request (id is optional for notifications)
public struct JSONRPCRequest: Decodable, Sendable {
    public let jsonrpc: String
    public let id: RequestID?
    public let method: String
    public let params: [String: AnyCodable]?
}

/// JSON-RPC 2.0 response
public struct JSONRPCResponse: Encodable {
    public let jsonrpc: String = "2.0"
    public let id: RequestID
    public let result: AnyCodable?
    public let error: JSONRPCError?

    public static func success(id: RequestID, result: some Encodable) -> JSONRPCResponse {
        JSONRPCResponse(id: id, result: AnyCodable(result), error: nil)
    }

    public static func error(id: RequestID, code: Int, message: String, data: (some Encodable)? = nil as String?) -> JSONRPCResponse {
        JSONRPCResponse(id: id, result: nil, error: JSONRPCError(code: code, message: message, data: data.map { AnyCodable($0) }))
    }
}

/// JSON-RPC 2.0 error
public struct JSONRPCError: Encodable, Sendable {
    public let code: Int
    public let message: String
    public let data: AnyCodable?

    public init(code: Int, message: String, data: AnyCodable? = nil) {
        self.code = code
        self.message = message
        self.data = data
    }

    // Standard JSON-RPC error codes
    public static let parseError = JSONRPCError(code: -32700, message: "Parse error")
    public static let invalidRequest = JSONRPCError(code: -32600, message: "Invalid Request")
    public static let methodNotFound = JSONRPCError(code: -32601, message: "Method not found")
    public static let invalidParams = JSONRPCError(code: -32602, message: "Invalid params")
    public static let internalError = JSONRPCError(code: -32603, message: "Internal error")
}
