import Foundation

/// Handles stdio JSON-RPC 2.0 transport
final class JSONRPCTransport {
    private let input: FileHandle
    private let output: FileHandle
    private let decoder = JSONDecoder()
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    init(input: FileHandle = .standardInput, output: FileHandle = .standardOutput) {
        self.input = input
        self.output = output
    }

    /// Read a single JSON-RPC request from input
    func readRequest() -> JSONRPCRequest? {
        guard let line = readLine() else { return nil }
        guard let data = line.data(using: .utf8) else { return nil }

        do {
            return try decoder.decode(JSONRPCRequest.self, from: data)
        } catch {
            // Log parse errors but continue
            FileHandle.standardError.write("Parse error: \(error)\n".data(using: .utf8)!)
            return nil
        }
    }

    /// Write a JSON-RPC response to output
    func writeResponse(_ response: JSONRPCResponse) {
        do {
            let data = try encoder.encode(response)
            output.write(data)
            output.write("\n".data(using: .utf8)!)
        } catch {
            FileHandle.standardError.write("Encode error: \(error)\n".data(using: .utf8)!)
        }
    }

    /// Write a success response
    func writeSuccess(id: JSONRPCRequest.RequestID, result: some Encodable) {
        writeResponse(.success(id: id, result: result))
    }

    /// Write an error response
    func writeError(id: JSONRPCRequest.RequestID, code: Int, message: String) {
        writeResponse(.error(id: id, code: code, message: message))
    }

    /// Write a parse error (used when we can't decode the request)
    func writeParseError() {
        writeResponse(.error(id: .null, code: -32700, message: "Parse error"))
    }
}

// MARK: - Reading helpers

private func readLine() -> String? {
    var line = ""
    while true {
        guard let data = try? FileHandle.standardInput.read(upToCount: 1),
              !data.isEmpty,
              let byte = data.first else {
            return line.isEmpty ? nil : line
        }
        let char = Character(UnicodeScalar(byte))
        if char == "\n" {
            return line
        }
        line.append(char)
    }
}
