import Foundation

/// Standard MCP response envelope
struct MCPResponse<T: Encodable>: Encodable {
    let ok: Bool
    let data: T?
    let error: MCPError?

    static func success(_ data: T) -> MCPResponse {
        MCPResponse(ok: true, data: data, error: nil)
    }

    static func failure(_ error: MCPError) -> MCPResponse<T> {
        MCPResponse(ok: false, data: nil, error: error)
    }
}

/// MCP error structure
struct MCPError: Codable {
    let code: String
    let message: String

    static let vmNotFound = MCPError(code: "VM_NOT_FOUND", message: "Virtual machine not found")
    static let vmNotRunning = MCPError(code: "VM_NOT_RUNNING", message: "Virtual machine is not running")
    static let vmAlreadyRunning = MCPError(code: "VM_ALREADY_RUNNING", message: "Virtual machine is already running")
    static let commandFailed = MCPError(code: "COMMAND_FAILED", message: "Command execution failed")
    static let timeout = MCPError(code: "TIMEOUT", message: "Operation timed out")
    static let invalidParameter = MCPError(code: "INVALID_PARAMETER", message: "Invalid parameter")

    static func custom(code: String, message: String) -> MCPError {
        MCPError(code: code, message: message)
    }
}

/// JSON-RPC 2.0 request (id is optional for notifications)
struct JSONRPCRequest: Decodable {
    let jsonrpc: String
    let id: RequestID?  // Optional for notifications
    let method: String
    let params: [String: AnyCodable]?

    enum RequestID: Codable, Hashable {
        case string(String)
        case int(Int)
        case null

        init(from decoder: Decoder) throws {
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

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .string(let value): try container.encode(value)
            case .int(let value): try container.encode(value)
            case .null: try container.encodeNil()
            }
        }
    }
}

/// JSON-RPC 2.0 response
struct JSONRPCResponse: Encodable {
    let jsonrpc: String = "2.0"
    let id: JSONRPCRequest.RequestID
    let result: AnyCodable?
    let error: JSONRPCError?

    static func success(id: JSONRPCRequest.RequestID, result: some Encodable) -> JSONRPCResponse {
        JSONRPCResponse(id: id, result: AnyCodable(result), error: nil)
    }

    static func error(id: JSONRPCRequest.RequestID, code: Int, message: String, data: (some Encodable)? = nil as String?) -> JSONRPCResponse {
        JSONRPCResponse(id: id, result: nil, error: JSONRPCError(code: code, message: message, data: data.map { AnyCodable($0) }))
    }
}

/// JSON-RPC 2.0 error
struct JSONRPCError: Encodable {
    let code: Int
    let message: String
    let data: AnyCodable?

    static let parseError = JSONRPCError(code: -32700, message: "Parse error", data: nil)
    static let invalidRequest = JSONRPCError(code: -32600, message: "Invalid Request", data: nil)
    static let methodNotFound = JSONRPCError(code: -32601, message: "Method not found", data: nil)
    static let invalidParams = JSONRPCError(code: -32602, message: "Invalid params", data: nil)
    static let internalError = JSONRPCError(code: -32603, message: "Internal error", data: nil)
}

/// Type-erased Codable wrapper for dynamic JSON
struct AnyCodable: Codable {
    let value: Any

    init(_ value: Any) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            value = NSNull()
        } else if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyCodable].self) {
            value = array.map { $0.value }
        } else if let dict = try? container.decode([String: AnyCodable].self) {
            value = dict.mapValues { $0.value }
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported type")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()

        switch value {
        case is NSNull:
            try container.encodeNil()
        case let bool as Bool:
            try container.encode(bool)
        case let int as Int:
            try container.encode(int)
        case let double as Double:
            try container.encode(double)
        case let string as String:
            try container.encode(string)
        case let array as [Any]:
            try container.encode(array.map { AnyCodable($0) })
        case let dict as [String: Any]:
            try container.encode(dict.mapValues { AnyCodable($0) })
        case let codable as AnyCodable:
            try codable.encode(to: encoder)
        default:
            // For other Encodable types, encode to JSON then back to Any
            if let encodable = value as? any Encodable {
                let jsonEncoder = JSONEncoder()
                let data = try jsonEncoder.encode(EncodableWrapper(encodable))
                let json = try JSONSerialization.jsonObject(with: data)
                try AnyCodable(json).encode(to: encoder)
            } else {
                throw EncodingError.invalidValue(value, EncodingError.Context(codingPath: encoder.codingPath, debugDescription: "Unsupported type: \(type(of: value))"))
            }
        }
    }

    func string() -> String? { value as? String }
    func int() -> Int? { value as? Int }
    func bool() -> Bool? { value as? Bool }
    func double() -> Double? { value as? Double }
    func array() -> [Any]? { value as? [Any] }
    func dict() -> [String: Any]? { value as? [String: Any] }
}

/// Helper to encode any Encodable type
private struct EncodableWrapper: Encodable {
    let wrapped: any Encodable

    init(_ value: any Encodable) {
        self.wrapped = value
    }

    func encode(to encoder: Encoder) throws {
        try wrapped.encode(to: encoder)
    }
}
