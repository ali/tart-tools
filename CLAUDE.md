# Agent Guide for tart-tools

## Project Context

This project enables AI agents to have their own isolated macOS virtual machines via Tart. Instead of running on the host, agents get ephemeral VMs they can use freely - building, testing, experimenting, even breaking things without consequences.

## Current Status

**Phase: MCP Server Implemented**

- `mcp/` - Fully functional MCP server with SwiftMCP library
  - SwiftMCP: Generic MCP protocol library (JSON-RPC 2.0, tool registry)
  - TartMCP: Tart-specific tools (VM lifecycle, guest agent, SSH fallback)
  - 41 tests passing

Docs:
- `docs/mcp-spec.md` - MCP server tool definitions
- `docs/workflows.md` - Agent usage patterns
- `docs/skills.md` - Skill definitions
- `docs/vision.md` - Design rationale

## Key Insight: No SSH Required

We use Tart's guest agent (`tart exec`) instead of SSH:

```bash
# Guest agent - instant, no auth, Unix socket
tart exec vm-name -- xcodebuild build

# Shared directories for file access
tart run --dir=project:~/MyApp vm-name
# Inside VM: /Volumes/My Shared Files/project/
```

Benefits:
- Zero authentication setup
- Instant connection (Unix socket, not network)
- Works immediately after VM boots
- No SSH key management

## Key Concepts

### Tart Basics
```bash
tart clone <image> <name>     # Clone VM from registry
tart run <name> --no-graphics # Start headless
tart run <name> --dir=x:/path # With shared directory
tart exec <name> -- <cmd>     # Run command via guest agent
tart stop <name>              # Stop VM
tart delete <name>            # Remove VM
tart set <name> --cpu/--memory/--display  # Configure VM
```

### Pre-built Images (with guest agent)
```
ghcr.io/cirruslabs/macos-sequoia-base:latest    # Base Sequoia
ghcr.io/cirruslabs/macos-sequoia-xcode:latest   # With Xcode
```

### VM Access
- **Commands**: `tart exec <vm-name> -- <command>`
- **Files**: Shared directories via `--dir=name:/host/path`
- **Inside VM**: `/Volumes/My Shared Files/name/`

## Design Principles

1. **Ephemeral by default** - VMs are disposable, clone fresh for each task
2. **Headless-first** - Design for `--no-graphics`, GUI is optional
3. **Guest agent primary** - Use `tart exec`, not SSH
4. **Shared dirs for files** - Zero-copy bidirectional file access
5. **Screenshot for visual** - Use `screencapture` inside VM, output to shared dir

## File Structure

```
tart-tools/
├── README.md           # Project overview
├── CLAUDE.md           # This file
├── docs/
│   ├── mcp-spec.md     # MCP server tool definitions
│   ├── workflows.md    # How agents use this
│   ├── skills.md       # Skill definitions
│   ├── vision.md       # Why this exists
│   └── setup.md        # Getting Tart running
├── skills/             # Claude Code skills (TBD)
└── mcp/                # MCP server implementation
    ├── Package.swift
    ├── Sources/
    │   ├── SwiftMCP/   # Generic MCP protocol library
    │   └── TartMCP/    # Tart-specific MCP server
    └── Tests/
        ├── SwiftMCPTests/
        └── TartMCPTests/
```

## Development Guidelines

### MCP Server (Swift)
- Wrap Tart CLI commands
- Use `tart exec` for command execution (no SSH)
- Use shared directories for file I/O
- Return structured JSON with consistent envelope
- Handle VM lifecycle gracefully (cleanup on errors)
- Implement TTL-based auto-cleanup

### Skills
- High-level workflows using MCP tools
- `/vm-workspace` - Bootstrap environment
- `/vm-build`, `/vm-test` - Common tasks
- Include setup/teardown in the flow

## Swift Development (mcp/)

### Version & Toolchain
- **Swift 6.0** with strict concurrency enabled
- macOS 14+ deployment target
- Build: `swift build` / `swift test`

### Quality Gates
Before committing, run:
```bash
cd mcp
swift build           # Must pass
swift test            # 41 tests must pass
swiftlint             # Check style (optional)
swiftformat .         # Auto-format (optional)
```

### Architecture
```
mcp/Sources/
├── SwiftMCP/           # Generic MCP library (reusable)
│   ├── Types/          # AnyCodable, JSONRPC, MCPTypes
│   ├── Transport/      # StdioTransport (JSON-RPC over stdio)
│   └── Server/         # MCPServer, ToolRegistry (actor)
└── TartMCP/            # Tart-specific
    ├── Tools/          # VM lifecycle, guest agent, SSH, convenience
    ├── CLI/            # ProcessRunner, ErrorMapper
    ├── SSH/            # Key management
    └── State/          # StateStore, NameAllocator, TTLReaper
```

### Swift 6 Concurrency Model
- **ToolRegistry**: Actor-based for thread-safe tool registration
- **StateStore**: `@unchecked Sendable` with flock-based file locking
- **ProcessRunner**: Sendable (immutable after init, uses Task.detached)
- **NameAllocator, SSHKeyManager**: Sendable (immutable after init)
- **TTLReaper**: Actor for mutable state (isRunning, task)

### `@unchecked Sendable` Justifications
When using `@unchecked Sendable`, document why it's safe:
- `StateStore`: File locking via flock() provides mutual exclusion
- `AnyCodable`: Only stores JSON-compatible types (Bool, Int, Double, String, Array, Dict)
- `ToolResult`: Associated `any Encodable` is always Sendable in practice

### Code Safety
- No force unwraps (`!`) - use `guard let` or `if let`
- No force try (`try!`) except tests with known-good data
- Prefer throwing over optionals for recoverable errors

### Modern APIs (Swift 6)
- String: `.replacing()` over `replacingOccurrences(of:)`
- URL: `.appending(path:)` over `appendingPathComponent()`
- Task: `Task.sleep(for: .seconds(n))` over nanosecond variants
- Access: Use `package` for inter-target sharing (not public)

### CLI Entry Point
- Prefer `@main struct` with `static func main() async`
- Use `RunLoop.main.run()` only when needed for event sources
- Handle SIGINT/SIGTERM for graceful shutdown

### Adding New Tools
1. Create in `Sources/TartMCP/Tools/`
2. Register via `server.registry.register*Tools()`
3. Use `TartError` for domain errors (not generic MCPError)
4. Add tests in `Tests/TartMCPTests/`

### Testing
- One test target per source target (SwiftMCPTests, TartMCPTests)
- Mirror directory structure
- Use Swift Testing `@Suite` and `.tags()` for organization
- Note: Tart VM tests can't run in CI (no nested virtualization)

## CI/CD

GitHub Actions (`.github/workflows/ci.yml`) runs on every push/PR:
- Builds with Swift 6 on macOS 14 ARM64 runner
- Runs all 41 tests
- SwiftPM dependency caching for fast builds

## Open Questions

1. **Resource limits**: How to prevent runaway VM resource consumption?
2. **Multi-agent**: How do multiple agents share/coordinate VM resources?
3. **Image management**: How to handle custom images, Packer integration?
4. **Session persistence**: When should VMs survive across sessions?

## Related Projects

- `xcodebuild-mcp` - Xcode build/test automation (could run inside Tart VMs)
- `apple-docs-mcp` - Apple documentation lookup
- [Tart Guest Agent](https://github.com/cirruslabs/tart-guest-agent) - Enables `tart exec`
- Tartelet - GitHub Actions + Tart integration
