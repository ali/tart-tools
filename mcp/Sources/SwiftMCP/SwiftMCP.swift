// SwiftMCP - A Swift MCP (Model Context Protocol) Server Library
//
// Provides a reusable foundation for building MCP servers in Swift.
// Handles JSON-RPC 2.0 transport, tool registration, and protocol negotiation.
//
// Usage:
//   import SwiftMCP
//
//   let server = MCPServer(name: "my-server", version: "1.0.0")
//   server.registerTool(name: "ping", description: "Test connectivity") { _ in
//       .success(["pong": true])
//   }
//   try await server.run()

import Foundation

// This file serves as the module entry point.
// All public types are defined in their respective files:
// - Types/AnyCodable.swift
// - Types/JSONRPCTypes.swift
// - Types/MCPTypes.swift
// - Transport/StdioTransport.swift
// - Server/ToolRegistry.swift
// - Server/MCPServer.swift
