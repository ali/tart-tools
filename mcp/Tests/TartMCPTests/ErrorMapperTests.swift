import XCTest
import SwiftMCP
@testable import TartMCP

final class ErrorMapperTests: XCTestCase {
    func testSuccessfulResultReturnsNil() {
        let result = ProcessResult(exitCode: 0, stdout: "success", stderr: "", durationMs: 100)
        XCTAssertNil(ErrorMapper.mapError(result))
    }

    func testVMNotFound() {
        let result = ProcessResult(exitCode: 1, stdout: "", stderr: "Error: VM 'test-vm' does not exist", durationMs: 50)
        let error = ErrorMapper.mapError(result)
        XCTAssertEqual(error?.mcpError.code, "VM_NOT_FOUND")
    }

    func testVMNotRunning() {
        let result = ProcessResult(exitCode: 1, stdout: "", stderr: "Error: VM 'test-vm' is not running", durationMs: 50)
        let error = ErrorMapper.mapError(result)
        XCTAssertEqual(error?.mcpError.code, "VM_NOT_RUNNING")
    }

    func testVMAlreadyRunning() {
        let result = ProcessResult(exitCode: 1, stdout: "", stderr: "Error: VM 'test-vm' is already running", durationMs: 50)
        let error = ErrorMapper.mapError(result)
        XCTAssertEqual(error?.mcpError.code, "VM_ALREADY_RUNNING")
    }

    func testGenericFailure() {
        let result = ProcessResult(exitCode: 1, stdout: "", stderr: "Some unknown error", durationMs: 50)
        let error = ErrorMapper.mapError(result)
        XCTAssertEqual(error?.mcpError.code, "COMMAND_FAILED")
        XCTAssertEqual(error?.mcpError.message, "Some unknown error")
    }

    func testTimeoutError() {
        let result = ProcessResult(exitCode: 1, stdout: "", stderr: "Error: operation timed out", durationMs: 120000)
        let error = ErrorMapper.mapError(result)
        XCTAssertEqual(error?.mcpError.code, "TIMEOUT")
    }
}
