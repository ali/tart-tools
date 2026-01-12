import Foundation

/// Handles stdio JSON-RPC 2.0 transport
public final class StdioTransport: Sendable {
    private let input: FileHandle
    private let output: FileHandle

    public init(input: FileHandle = .standardInput, output: FileHandle = .standardOutput) {
        self.input = input
        self.output = output
    }

    /// Read a single JSON-RPC request from input
    public func readRequest() -> JSONRPCRequest? {
        guard let line = readLine() else { return nil }
        guard let data = line.data(using: .utf8) else { return nil }

        do {
            return try JSONDecoder().decode(JSONRPCRequest.self, from: data)
        } catch {
            FileHandle.standardError.write("Parse error: \(error)\n".data(using: .utf8)!)
            return nil
        }
    }

    /// Write a JSON-RPC response to output
    public func writeResponse(_ response: JSONRPCResponse) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]

        do {
            let data = try encoder.encode(response)
            output.write(data)
            output.write("\n".data(using: .utf8)!)
        } catch {
            FileHandle.standardError.write("Encode error: \(error)\n".data(using: .utf8)!)
        }
    }

    /// Write a success response
    public func writeSuccess(id: RequestID, result: some Encodable) {
        writeResponse(.success(id: id, result: result))
    }

    /// Write an error response
    public func writeError(id: RequestID, code: Int, message: String) {
        writeResponse(.error(id: id, code: code, message: message))
    }

    /// Write a parse error (used when we can't decode the request)
    public func writeParseError() {
        writeResponse(.error(id: .null, code: -32700, message: "Parse error"))
    }

    // MARK: - Private

    private func readLine() -> String? {
        var buffer = Data()
        while true {
            guard let data = try? input.read(upToCount: 1),
                  !data.isEmpty,
                  let byte = data.first else {
                // EOF or error - return buffered content if any
                return buffer.isEmpty ? nil : String(data: buffer, encoding: .utf8)
            }
            if byte == UInt8(ascii: "\n") {
                return String(data: buffer, encoding: .utf8)
            }
            buffer.append(byte)
        }
    }
}
