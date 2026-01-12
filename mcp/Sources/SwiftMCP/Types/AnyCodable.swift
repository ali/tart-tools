import Foundation

/// Type-erased Codable wrapper for dynamic JSON
/// Note: Marked @unchecked Sendable because in practice we only store JSON-compatible types
/// (Bool, Int, Double, String, Array, Dictionary, NSNull) which are all Sendable.
/// The decoder only produces these types, and the encoder validates against them.
public struct AnyCodable: Codable, @unchecked Sendable {
    public let value: Any

    public init(_ value: Any) {
        self.value = value
    }

    public init(from decoder: Decoder) throws {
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

    public func encode(to encoder: Encoder) throws {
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

    // MARK: - Convenience accessors

    public func string() -> String? { value as? String }
    public func int() -> Int? { value as? Int }
    public func bool() -> Bool? { value as? Bool }
    public func double() -> Double? { value as? Double }
    public func array() -> [Any]? { value as? [Any] }
    public func dict() -> [String: Any]? { value as? [String: Any] }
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
