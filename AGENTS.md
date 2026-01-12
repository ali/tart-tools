# Agent Guide for tart-tools

## Project Context

This project enables AI agents to have their own isolated macOS virtual machines via Tart. Instead of running on the host, agents get ephemeral VMs they can use freely - building, testing, experimenting, even breaking things without consequences.

## Current Status

**Phase: MCP Server Implemented**

The MCP server is fully functional with 22 tools and 41 passing tests.

- `mcp/` - Swift-based MCP server
  - SwiftMCP: Generic MCP protocol library (JSON-RPC 2.0, tool registry)
  - TartMCP: Tart-specific tools (VM lifecycle, guest agent, SSH fallback)
  - Swift 6 with strict concurrency checking enabled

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
- **Commands**: `tart exec <vm-name> -- <command>` (primary - uses guest agent)
- **SSH**: Available as fallback when guest agent isn't suitable
- **Files**: Shared directories via `--dir=name:/host/path`
- **Inside VM**: `/Volumes/My Shared Files/name/`

## Design Principles

1. **Ephemeral by default** - VMs are disposable, clone fresh for each task
2. **Headless-first** - Design for `--no-graphics`, GUI is optional
3. **Guest agent primary** - Use `tart exec`, not SSH (instant, no auth needed)
4. **Shared dirs for files** - Zero-copy bidirectional file access
5. **Screenshot for visual** - Use `screencapture` inside VM, output to shared dir

## Architecture

### MCP Server Structure
```
mcp/
├── Package.swift           # Swift 6, macOS 14+
├── Sources/
│   ├── SwiftMCP/           # Generic MCP library (reusable)
│   │   ├── Types/          # AnyCodable, JSONRPC, MCPTypes
│   │   ├── Transport/      # StdioTransport (JSON-RPC over stdio)
│   │   └── Server/         # MCPServer, ToolRegistry (actor)
│   └── TartMCP/            # Tart-specific server
│       ├── Tools/          # 5 tool categories (22 tools total)
│       ├── CLI/            # ProcessRunner, ErrorMapper
│       ├── SSH/            # Key management (fallback)
│       └── State/          # StateStore, NameAllocator, TTLReaper
├── Tests/
│   ├── SwiftMCPTests/      # Protocol tests
│   └── TartMCPTests/       # Tool and integration tests
├── .swiftlint.yml          # Lint config
└── .swiftformat            # Format config
```

### Tool Categories
- **Lifecycle** (4): clone, run, stop, delete
- **Info** (4): list, get, set, ip
- **Guest Agent** (6): wait_ready, exec, exec_script, screenshot, read_file, write_file
- **SSH Fallback** (5): ssh, ssh_setup, scp_upload, scp_download, ssh_tunnel
- **Convenience** (2): workspace (all-in-one setup), cleanup

## Swift Development

### Version & Toolchain
- Swift 6.0 with strict concurrency
- macOS 14+ deployment target
- Run: `swift build` / `swift test`

### Concurrency Model
- **ToolRegistry**: Actor-based for thread-safe tool registration
- **StateStore**: `@unchecked Sendable` with file locking (flock)
- **ProcessRunner**: Sendable (immutable after init)
- **TTLReaper**: Actor for mutable state management

### Code Style
```bash
# Lint
cd mcp && swiftlint

# Format
cd mcp && swiftformat .
```

### Adding New Tools
1. Create in `Sources/TartMCP/Tools/`
2. Register via `server.registry.register*Tools()`
3. Use `TartError` for domain errors
4. Add tests in `Tests/TartMCPTests/`

## CI/CD

GitHub Actions runs on every push/PR:
- Build with Swift 6
- Run all 41 tests
- SwiftPM caching for fast builds

Note: Tart VMs cannot run in CI (no nested virtualization). Tests must be unit tests or mock ProcessRunner.

## Documentation

- `docs/mcp-spec.md` - MCP server tool definitions
- `docs/workflows.md` - Agent usage patterns
- `docs/skills.md` - Skill definitions
- `docs/vision.md` - Design rationale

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

## Session Completion Protocol

When ending a work session, complete ALL steps:

1. **Run quality gates** (if code changed):
   ```bash
   cd mcp && swift build && swift test
   cd mcp && swiftlint  # optional
   ```

2. **Commit and push**:
   ```bash
   git add -A
   git commit -m "..."
   git push
   ```

3. **Verify**: `git status` shows "up to date with origin"

**Critical**: Work is NOT complete until `git push` succeeds.
