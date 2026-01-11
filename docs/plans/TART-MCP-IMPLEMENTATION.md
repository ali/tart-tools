# Plan: Tart MCP Server Implementation

## Goal

Build a Swift MCP server that enables AI agents to manage macOS VMs via Tart. Uses `tart exec` (guest agent) as primary, SSH as fallback. Gives agents their own ephemeral Mac environments for building, testing, and visual automation.

## User Stories

When this ships, agents can:
- **Create workspace**: Spin up a ready-to-use macOS VM with project files mounted
- **Execute commands**: Run builds, tests, and scripts inside the VM (no SSH setup)
- **Visual verification**: Take screenshots of the VM desktop for debugging
- **File transfer**: Read/write files between host and VM
- **Port forwarding**: Access VM services from host (via SSH fallback)
- **Clean teardown**: Delete VMs when done, automatic TTL cleanup

## Safety Invariants

1. **No orphaned VMs**: Crashes/failures never leave VMs running without tracking
2. **No name collisions**: Concurrent workspace creation always produces unique names
3. **No secret exposure**: SSH passwords never appear in logs/responses
4. **TTL enforcement**: `persist=false` VMs are always cleaned up
5. **State consistency**: State file is never corrupted by concurrent access

## Development Environment

```bash
# Prerequisites
brew install cirruslabs/cli/tart
brew install swiftformat  # For code formatting

# Clone a test VM (one-time)
tart clone ghcr.io/cirruslabs/macos-sequoia-base:latest test-vm

# Build
cd mcp && swift build

# Test
swift test

# Run MCP server
swift run tart-mcp

# Manual testing
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | swift run tart-mcp
```

## Architecture

```
┌───────────────────────────────────────────────────────────────────────┐
│  Host                                                                  │
│                                                                        │
│  ┌──────────────────┐     ┌────────────────────────────────────────┐  │
│  │  Claude Code     │────▶│  tart-mcp (Swift)                      │  │
│  │                  │ MCP │                                         │  │
│  │  stdio transport │     │  ┌────────────────────────────────────┐│  │
│  └──────────────────┘     │  │ MCPServer (JSON-RPC)               ││  │
│                           │  │   ├─ ToolRegistry                  ││  │
│                           │  │   │    └─ tool definitions         ││  │
│                           │  │   ├─ ToolDispatcher                ││  │
│                           │  │   │    └─ routes to handlers       ││  │
│                           │  │   └─ ResponseEncoder               ││  │
│                           │  └────────────────────────────────────┘│  │
│                           │                                         │  │
│                           │  ┌────────────────────────────────────┐│  │
│                           │  │ TartCLI                            ││  │
│                           │  │   ├─ ProcessRunner                 ││  │
│                           │  │   │    └─ spawn, capture output    ││  │
│                           │  │   ├─ ErrorMapper                   ││  │
│                           │  │   │    └─ CLI errors → MCP codes   ││  │
│                           │  │   └─ EnvNormalizer                 ││  │
│                           │  │        └─ PATH, TART_HOME          ││  │
│                           │  └────────────────────────────────────┘│  │
│                           │                                         │  │
│                           │  ┌────────────────────────────────────┐│  │
│                           │  │ StateStore                         ││  │
│                           │  │   ├─ VMRecords (JSON file)         ││  │
│                           │  │   ├─ FileLock (mutex)              ││  │
│                           │  │   ├─ NameAllocator                 ││  │
│                           │  │   └─ TTLReaper                     ││  │
│                           │  └────────────────────────────────────┘│  │
│                           │                                         │  │
│                           │  ┌────────────────────────────────────┐│  │
│                           │  │ SSHManager (fallback)              ││  │
│                           │  │   ├─ KeyGenerator                  ││  │
│                           │  │   ├─ KeyInjector                   ││  │
│                           │  │   ├─ ControlMaster                 ││  │
│                           │  │   └─ TunnelManager                 ││  │
│                           │  └────────────────────────────────────┘│  │
│                           └────────────────────────────────────────┘  │
│                                         │                              │
│                           ┌─────────────┴─────────────┐               │
│                           │                           │               │
│                     ┌─────▼─────┐             ┌───────▼─────┐         │
│                     │ tart exec │             │ ssh + keys  │         │
│                     │ (primary) │             │ (fallback)  │         │
│                     └─────┬─────┘             └───────┬─────┘         │
│                           │                           │               │
│  ┌────────────────────────┼───────────────────────────┼──────────────┐│
│  │  Tart VM               ▼                           ▼              ││
│  │             ┌────────────────────┐   ┌──────────────────────┐     ││
│  │             │ Guest Agent        │   │ SSH Server           │     ││
│  │             └────────────────────┘   └──────────────────────┘     ││
│  │  /Volumes/My Shared Files/{project,out}                           ││
│  └───────────────────────────────────────────────────────────────────┘│
└───────────────────────────────────────────────────────────────────────┘
```

## Files to Create

| Path | Description |
|------|-------------|
| `mcp/Package.swift` | SwiftPM manifest |
| `mcp/Sources/TartMCP/main.swift` | Entry point |
| `mcp/Sources/TartMCP/MCP/MCPServer.swift` | MCP protocol handler |
| `mcp/Sources/TartMCP/MCP/JSONRPCTransport.swift` | stdio JSON-RPC framing |
| `mcp/Sources/TartMCP/MCP/ToolRegistry.swift` | Tool definitions & dispatch |
| `mcp/Sources/TartMCP/MCP/Response.swift` | Response envelope types |
| `mcp/Sources/TartMCP/CLI/TartCLI.swift` | Tart CLI wrapper |
| `mcp/Sources/TartMCP/CLI/ProcessRunner.swift` | Process execution |
| `mcp/Sources/TartMCP/CLI/ErrorMapper.swift` | CLI → MCP error codes |
| `mcp/Sources/TartMCP/State/StateStore.swift` | State persistence |
| `mcp/Sources/TartMCP/State/VMRecord.swift` | VM record model |
| `mcp/Sources/TartMCP/State/FileLock.swift` | File-based mutex |
| `mcp/Sources/TartMCP/State/NameAllocator.swift` | Unique name generation |
| `mcp/Sources/TartMCP/SSH/SSHManager.swift` | SSH operations (fallback) |
| `mcp/Sources/TartMCP/SSH/KeyManager.swift` | Key generation/injection |
| `mcp/Sources/TartMCP/SSH/TunnelManager.swift` | Port forward management |
| `mcp/Sources/TartMCP/Tools/Lifecycle.swift` | clone/run/stop/delete tools |
| `mcp/Sources/TartMCP/Tools/Info.swift` | list/get/set/ip tools |
| `mcp/Sources/TartMCP/Tools/GuestAgent.swift` | exec/wait_ready/screenshot tools |
| `mcp/Sources/TartMCP/Tools/Files.swift` | read_file/write_file tools |
| `mcp/Sources/TartMCP/Tools/Convenience.swift` | workspace/cleanup tools |
| `mcp/Sources/TartMCP/Tools/SSH.swift` | SSH fallback tools |
| `mcp/Tests/TartMCPTests/` | Test files |

## Files to Modify

| Path | Change |
|------|--------|
| `docs/mcp-spec.md` | Mark as "implemented" as tools are built |
| `README.md` | Add installation/usage instructions |

---

## Beads Structure

```
TART-MCP (Epic)
├── MOL-1: Foundation (Epic)
│   ├── T1-001: Create SwiftPM project structure
│   ├── T1-002: Implement JSON-RPC framing (stdio transport)
│   ├── T1-003: Implement tool registry + dispatch skeleton
│   ├── T1-004: Add ping stub tool for testing
│   ├── T1-005: Implement ProcessRunner wrapper
│   ├── T1-006: Implement ErrorMapper (CLI → MCP codes)
│   └── GATE-1: Ping tool responds over stdio
│
├── MOL-2: Core Lifecycle Tools (Epic)
│   ├── T2-001: Implement tart_clone tool
│   ├── T2-002: Implement tart_run tool
│   ├── T2-003: Implement tart_stop tool
│   ├── T2-004: Implement tart_delete tool
│   ├── T2-005: Unit tests for lifecycle tools
│   └── GATE-2: clone→run→stop→delete works via MCP
│
├── MOL-3: Info Tools (Epic)
│   ├── T3-001: Implement tart_list tool
│   ├── T3-002: Implement tart_get tool
│   ├── T3-003: Implement tart_set tool
│   ├── T3-004: Implement tart_ip tool
│   ├── T3-005: Unit tests for info tools
│   └── GATE-3: Can query VM state via MCP
│
├── MOL-4: State Management (Epic)
│   ├── T4-001: Define VMRecord model
│   ├── T4-002: Implement StateStore (JSON persistence)
│   ├── T4-003: Implement FileLock
│   ├── T4-004: Implement NameAllocator
│   ├── T4-005: Implement TTLReaper
│   ├── T4-006: Integrate state with lifecycle tools
│   ├── T4-007: Concurrency tests
│   └── GATE-4: Parallel workspaces don't collide
│
├── MOL-5: Guest Agent Operations (Epic)
│   ├── T5-001: Implement tart_wait_ready tool
│   ├── T5-002: Implement tart_exec tool
│   ├── T5-003: Implement tart_exec_script tool
│   ├── T5-004: Implement tart_screenshot tool
│   ├── T5-005: Implement tart_read_file tool
│   ├── T5-006: Implement tart_write_file tool
│   ├── T5-007: Integration tests with real VM
│   └── GATE-5: exec commands + screenshot works
│
├── MOL-6: Convenience Tools (Epic)
│   ├── T6-001: Implement tart_workspace tool
│   ├── T6-002: Implement tart_cleanup tool
│   ├── T6-003: Golden flow E2E test
│   └── GATE-6: workspace→exec→screenshot→cleanup flow
│
├── MOL-7: SSH Fallback (Epic)
│   ├── T7-001: Implement KeyManager (generate Ed25519)
│   ├── T7-002: Implement key injection (via exec or password)
│   ├── T7-003: Implement ControlMaster setup
│   ├── T7-004: Implement tart_ssh tool
│   ├── T7-005: Implement TunnelManager
│   ├── T7-006: Implement tart_ssh_tunnel tool
│   ├── T7-007: Implement tart_ssh_tunnel_close tool
│   ├── T7-008: Implement tart_scp_upload tool
│   ├── T7-009: Implement tart_scp_download tool
│   ├── T7-010: SSH integration tests
│   └── GATE-7: SSH fallback works for vanilla images
│
├── MOL-8: E2E Test Harness (Epic)
│   ├── T8-001: Create test harness runner
│   ├── T8-002: Implement golden flow test
│   ├── T8-003: Implement parallel workspace test
│   ├── T8-004: Implement SSH fallback test
│   ├── T8-005: Add test artifacts capture
│   └── GATE-8: E2E passes, no orphaned VMs
│
└── MOL-9: Documentation & Polish (Epic)
    ├── T9-001: Update README with installation
    ├── T9-002: Add troubleshooting guide
    ├── T9-003: Add Claude Code MCP config example
    ├── T9-004: Code review pass
    ├── T9-005: Final QA testing
    └── GATE-9: New user can run E2E from docs
```

---

## Task Details

### Molecule 1: Foundation

| Bead | Description | Acceptance Criteria |
|------|-------------|---------------------|
| T1-001 | Create `mcp/Package.swift` with targets: TartMCP (executable), TartMCPTests | `swift build` succeeds |
| T1-002 | Implement stdio JSON-RPC framing in `JSONRPCTransport.swift` - read lines, parse JSON-RPC, write responses | Unit test: parse request → dispatch → encode response |
| T1-003 | Create `ToolRegistry.swift` with tool definitions and `dispatch(method, params)` | Test: registry contains tools, dispatches by name |
| T1-004 | Add `ping` stub tool returning `{ok: true, data: {pong: true}}` | Integration: `echo '{"jsonrpc":"2.0","id":1,"method":"ping"}' \| swift run tart-mcp` returns pong |
| T1-005 | Implement `ProcessRunner.swift` - spawn process, capture stdout/stderr, timeout | Test: run `echo hello` returns output |
| T1-006 | Implement `ErrorMapper.swift` - map CLI exit codes/stderr to MCP error codes | Test: "VM not found" stderr → `VM_NOT_FOUND` code |

**Quality Gate GATE-1:**
- [ ] `swift build` succeeds
- [ ] `swift test` passes
- [ ] `echo '{"jsonrpc":"2.0","id":1,"method":"ping"}' | swift run tart-mcp` returns valid JSON-RPC response

### Molecule 2: Core Lifecycle Tools

| Bead | Description | Acceptance Criteria |
|------|-------------|---------------------|
| T2-001 | Implement `tart_clone` in `Tools/Lifecycle.swift` - wraps `tart clone <source> <name>` | Returns `{name, source, durationMs}` |
| T2-002 | Implement `tart_run` - wraps `tart run --no-graphics [--dir=...]`, returns PID | Returns `{name, pid, sharedDirs}` |
| T2-003 | Implement `tart_stop` - wraps `tart stop <name>` | Returns `{stopped: true}` or `VM_NOT_RUNNING` |
| T2-004 | Implement `tart_delete` - wraps `tart delete <name>` | Returns `{deleted: true}` or `VM_NOT_FOUND` |
| T2-005 | Unit tests with mock CLI runner | All tools tested with success/failure cases |

**Quality Gate GATE-2:**
- [ ] With a pre-cloned VM: `tart_run` → `tart_stop` → `tart_delete` works
- [ ] Error codes are correct (VM_NOT_FOUND, etc.)

### Molecule 3: Info Tools

| Bead | Description | Acceptance Criteria |
|------|-------------|---------------------|
| T3-001 | Implement `tart_list` - parses `tart list` output | Returns `{vms: [{name, state, cpu, memory}]}` |
| T3-002 | Implement `tart_get` - parses `tart get <name>` | Returns full VM config |
| T3-003 | Implement `tart_set` - wraps `tart set <name> --cpu/--memory/--display` | Returns `{updated: true}` |
| T3-004 | Implement `tart_ip` - parses `tart ip <name>` | Returns `{ip: "..."}` or `VM_NOT_RUNNING` |
| T3-005 | Unit tests for output parsing | Handles all Tart output formats |

**Quality Gate GATE-3:**
- [ ] `tart_list` returns accurate VM info
- [ ] `tart_get` and `tart_set` work correctly

### Molecule 4: State Management

| Bead | Description | Acceptance Criteria |
|------|-------------|---------------------|
| T4-001 | Define `VMRecord` struct in `State/VMRecord.swift` | Codable, matches state schema |
| T4-002 | Implement `StateStore.swift` - load/save `~/.tart-mcp/state.json` | Persists across restarts |
| T4-003 | Implement `FileLock.swift` - file-based mutex for state access | Prevents concurrent writes |
| T4-004 | Implement `NameAllocator.swift` - `ws-{timestamp}` with collision check | Always unique names |
| T4-005 | Implement `TTLReaper` - cleanup expired VMs on server start | Expired VMs deleted |
| T4-006 | Integrate state tracking into lifecycle tools (record on create, remove on delete) | State reflects actual VMs |
| T4-007 | Concurrency test: 2 parallel clients creating workspaces | No name collision or state corruption |

**Quality Gate GATE-4:**
- [ ] State persists across MCP server restarts
- [ ] Two parallel `tart_workspace` calls produce unique names
- [ ] `TTLReaper` cleans up expired VMs on startup

### Molecule 5: Guest Agent Operations

| Bead | Description | Acceptance Criteria |
|------|-------------|---------------------|
| T5-001 | Implement `tart_wait_ready` - poll `tart exec <name> -- echo ready` until success | Returns `{ready: true, bootTimeMs}` |
| T5-002 | Implement `tart_exec` - wraps `tart exec <name> -- <cmd>` | Returns `{exitCode, stdout, stderr, durationMs}` |
| T5-003 | Implement `tart_exec_script` - write script to temp, exec it | Returns same as exec |
| T5-004 | Implement `tart_screenshot` - `tart exec screencapture -x` to shared dir | Returns `{path, base64?}` |
| T5-005 | Implement `tart_read_file` - `tart exec cp` to shared dir, read from host | Returns `{content, size}` |
| T5-006 | Implement `tart_write_file` - write to shared dir on host, `cp` inside VM | Returns `{written: true, size}` |
| T5-007 | Integration tests with real VM (requires `tart` installed) | All tools work against live VM |

**Quality Gate GATE-5:**
- [ ] `tart_exec echo hello` returns "hello"
- [ ] `tart_screenshot` produces a valid PNG file
- [ ] `tart_read_file` and `tart_write_file` round-trip content

### Molecule 6: Convenience Tools

| Bead | Description | Acceptance Criteria |
|------|-------------|---------------------|
| T6-001 | Implement `tart_workspace` - clone→set→run→wait_ready, track in state | Returns `{name, projectPath, ready: true}` |
| T6-002 | Implement `tart_cleanup` - stop→delete, safe if partial | Returns `{wasStopped, wasDeleted}` |
| T6-003 | Golden flow E2E test: workspace→exec→screenshot→cleanup | Full cycle completes successfully |

**Quality Gate GATE-6:**
- [ ] `tart_workspace` creates ready VM with mounted project
- [ ] `tart_cleanup` leaves no orphaned resources
- [ ] Golden flow test passes

### Molecule 7: SSH Fallback

| Bead | Description | Acceptance Criteria |
|------|-------------|---------------------|
| T7-001 | Implement `KeyManager.swift` - generate Ed25519 at `~/.tart-mcp/ssh/id_ed25519` | Key exists with 600 perms |
| T7-002 | Implement key injection - via `tart exec` (preferred) or `sshpass` (vanilla) | `sshReady: true` in state after injection |
| T7-003 | Implement ControlMaster setup - write SSH config, manage socket | SSH reuses connection |
| T7-004 | Implement `tart_ssh` - run command via SSH with key auth | Returns `{exitCode, stdout, stderr, method: "ssh"}` |
| T7-005 | Implement `TunnelManager.swift` - track SSH tunnels, cleanup on stop | Tunnels tracked in state |
| T7-006 | Implement `tart_ssh_tunnel` - create port forward | Returns `{tunnelId, localPort, url}` |
| T7-007 | Implement `tart_ssh_tunnel_close` - close tunnel by ID | Tunnel removed |
| T7-008 | Implement `tart_scp_upload` - `scp` file to VM | File appears in VM |
| T7-009 | Implement `tart_scp_download` - `scp` file from VM | File appears on host |
| T7-010 | SSH integration tests (can skip in CI without sshpass) | SSH path works |

**Quality Gate GATE-7:**
- [ ] SSH key generated once, reused
- [ ] Second SSH command to same VM is fast (ControlMaster)
- [ ] Port forwarding works

### Molecule 8: E2E Test Harness

| Bead | Description | Acceptance Criteria |
|------|-------------|---------------------|
| T8-001 | Create `Tests/E2E/TestRunner.swift` - spawns MCP server, sends requests | Can invoke any tool |
| T8-002 | Implement golden flow test with defer cleanup | workspace→exec→screenshot→cleanup |
| T8-003 | Implement parallel workspace test | 2 concurrent workspaces succeed |
| T8-004 | Implement SSH fallback test (optional, skip without sshpass) | SSH path exercised |
| T8-005 | Add artifact capture - save requests, responses, screenshots, timings | Artifacts in test output dir |

**Quality Gate GATE-8:**
- [ ] `swift test` passes all E2E tests
- [ ] No orphaned VMs after test failures
- [ ] Artifacts captured for debugging

### Molecule 9: Documentation & Polish

| Bead | Description | Acceptance Criteria |
|------|-------------|---------------------|
| T9-001 | Update `README.md` with installation and quick start | curl-to-run works |
| T9-002 | Add `docs/troubleshooting.md` | Common issues documented |
| T9-003 | Add Claude Code MCP config example to README | Users can paste config |
| T9-004 | Code review pass - style, error handling, edge cases | Clean code |
| T9-005 | Final QA testing - fresh machine test | Works from scratch |

**Quality Gate GATE-9:**
- [ ] New user can run E2E following only README
- [ ] No warnings from `swift build`
- [ ] `swiftformat` clean

---

## Dependency Graph

```
T1-001 ─► T1-002 ─► T1-003 ─► T1-004 ─────────────────────────────────────────────┐
              │                                                                     │
              └─► T1-005 ─► T1-006 ─────────────────────────────────────────────────┤
                                                                                    │
                                                         GATE-1 ◄──────────────────┘
                                                            │
                    ┌───────────────────────────────────────┼───────────────────────┐
                    │                                       │                       │
                    ▼                                       ▼                       ▼
              T2-001 ─► T2-002 ─► T2-003 ─► T2-004 ─► T2-005         T3-001 ─┬─► T3-005
                                                         │            T3-002 ─┤
                                                         │            T3-003 ─┤
                                                         ▼            T3-004 ─┘
                                                      GATE-2              │
                                                         │                ▼
                                                         │             GATE-3
                                                         │                │
                    ┌────────────────────────────────────┴────────────────┘
                    ▼
              T4-001 ─► T4-002 ─► T4-003 ─┬─► T4-005
                                          │
                                          └─► T4-004 ─► T4-006 ─► T4-007
                                                                     │
                                                                     ▼
                                                                  GATE-4
                                                                     │
              ┌──────────────────────────────────────────────────────┘
              ▼
        T5-001 ─► T5-002 ─► T5-003 ─┬─► T5-007
                       │            │
                       └─► T5-004 ──┤
                       └─► T5-005 ──┤
                       └─► T5-006 ──┘
                                │
                                ▼
                             GATE-5
                                │
              ┌─────────────────┴─────────────────┐
              ▼                                   ▼
        T6-001 ─► T6-002 ─► T6-003          T7-001 ─► T7-002 ─► T7-003
                       │                                │
                       ▼                          T7-004 ─► T7-005 ─► T7-006 ─► T7-007
                    GATE-6                              │
                       │                          T7-008 ─► T7-009 ─► T7-010
                       │                                              │
                       │                                              ▼
                       │                                           GATE-7
                       │                                              │
              ┌────────┴──────────────────────────────────────────────┘
              ▼
        T8-001 ─► T8-002 ─┬─► T8-005
                          ├─► T8-003
                          └─► T8-004
                                │
                                ▼
                             GATE-8
                                │
                                ▼
        T9-001 ─┬─► T9-003 ─► T9-004 ─► T9-005
        T9-002 ─┘                           │
                                            ▼
                                         GATE-9
```

---

## Quality Gates

### GATE-1: Foundation Ready
```bash
cd mcp
swift build
swift test --filter Foundation
echo '{"jsonrpc":"2.0","id":1,"method":"ping"}' | swift run tart-mcp
# Should return: {"jsonrpc":"2.0","id":1,"result":{"ok":true,"data":{"pong":true}}}
```

### GATE-2: Lifecycle Tools Ready
```bash
swift test --filter Lifecycle
# Manual: create test VM, run lifecycle via MCP
```

### GATE-3: Info Tools Ready
```bash
swift test --filter Info
```

### GATE-4: State Management Ready
```bash
swift test --filter State
swift test --filter Concurrency
```

### GATE-5: Guest Agent Ready
```bash
swift test --filter GuestAgent
# Requires running VM
```

### GATE-6: Convenience Tools Ready
```bash
swift test --filter Convenience
swift test --filter GoldenFlow
```

### GATE-7: SSH Fallback Ready
```bash
swift test --filter SSH
# May require sshpass for vanilla image test
```

### GATE-8: E2E Ready
```bash
swift test --filter E2E
ls test-artifacts/  # Should have logs, screenshots
```

### GATE-9: Documentation Ready
```bash
# Fresh machine test
git clone <repo>
cd tart-tools
cat README.md  # Follow instructions
swift test     # All pass
```

---

## Acceptance Criteria

The implementation is complete when:

1. **All tools implemented**: Every tool in `docs/mcp-spec.md` works
2. **E2E passes**: Golden flow test completes without manual intervention
3. **No orphans**: Test failures never leave VMs running
4. **Concurrent safe**: Parallel workspace creation works
5. **Documented**: New user can run E2E following README only
6. **Claude Code integration**: MCP config example works

---

## Scope

### In Scope
- Swift MCP server with stdio transport
- All tools from `docs/mcp-spec.md`
- State management with TTL
- Guest agent as primary execution path
- SSH fallback for edge cases
- E2E test harness

### Out of Scope
- Skills/slash commands (separate repo/phase)
- Runner-VM E2E (requires nested virt)
- Custom image building (Packer integration)
- Multi-host VM management
- GUI/TUI for MCP server

---

## Dispatch Prompt

```markdown
# Mission: Build Tart MCP Server

You are the Mayor orchestrating implementation of the Tart MCP Server - a Swift MCP server enabling AI agents to manage macOS VMs via Tart.

## Development Environment

All workers must run these before starting:
```bash
brew install cirruslabs/cli/tart swiftformat
cd ~/Developer/tart-tools/mcp
swift build  # Verify environment
```

## Execution Strategy

Work through molecules in order. Each molecule has a quality gate that must pass before proceeding.

### Phase 1: Foundation (MOL-1)
Establish MCP skeleton and CLI wrapper. Workers can parallelize T1-001/T1-002/T1-005.

### Phase 2: Core Tools (MOL-2 + MOL-3)
Lifecycle and info tools can be parallelized. Gate requires lifecycle flow.

### Phase 3: State (MOL-4)
State management is sequential - must complete before convenience tools.

### Phase 4: Guest Agent (MOL-5)
Core functionality - exec, screenshot, files. Requires live VM for integration tests.

### Phase 5: Convenience + SSH (MOL-6 || MOL-7)
These can parallelize. Workspace builds on exec; SSH is independent path.

### Phase 6: E2E + Docs (MOL-8 → MOL-9)
Final validation. E2E must pass before docs can claim "it works."

## Worker Instructions Template

```
Task: {bead description}
Files: {specific files to create/modify}
Context: {what's already done, what this enables}

Acceptance:
- {specific test command}
- {expected output}

Notes:
- Build: `swift build`
- Test: `swift test --filter {relevant}`
- Format: `swiftformat mcp/`
```

## Failure Handling

1. Build failures → Fix before continuing
2. Test failures → Debug, don't skip
3. VM issues → Check `tart list`, cleanup orphans
4. Gate failures → Don't proceed until fixed

## Completion Criteria

All gates pass. Final verification:
```bash
swift test                                    # All pass
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | swift run tart-mcp  # Returns all tools
```
```

---

## Notes

- **Swift choice**: Native macOS, good Process API, matches Tart ecosystem
- **No dependencies initially**: Use Foundation only, add packages if needed
- **Test VM**: Workers should pre-clone `ghcr.io/cirruslabs/macos-sequoia-base:latest` as `test-vm`
- **SSH fallback complexity**: Phase 4.5 is optional, can ship v1 without it
