# Tart MCP Server: Implementation Plan v2

## Key Insight: No SSH Needed

Tart's guest agent (`tart exec`) + shared directories (`--dir`) eliminate the need for SSH entirely:

| Capability | Mechanism | Notes |
|------------|-----------|-------|
| Command execution | `tart exec` | Unix socket + gRPC, instant, no auth |
| Project files | `--dir` shared directories | Zero-copy, bidirectional |
| Get files out | `tart exec cp /vm/path "/Volumes/My Shared Files/out/"` | Via shared dir |
| Put files in | Host writes to shared dir | Already accessible in VM |
| Future | `tart cp` | Native file copy coming soon |

**Requirements:**
- Use non-vanilla Cirrus Labs images (guest agent pre-installed)

---

## Scope

**In scope for v1:**
- Swift MCP server wrapping Tart CLI + `tart exec`
- Atomic tools + `tart_workspace` convenience wrapper
- Concurrency-safe state + TTL leases + cleanup
- Host-run E2E tests

**Out of scope:**
- SSH/SCP (not needed!)
- Skills/slash commands (separate layer)
- Runner-VM E2E (nested virtualization)

---

## Phase 0 — Spec Alignment

### Tasks

- **T0.1** Update `docs/mcp-spec.md`:
  - Remove all SSH-related tools (`tart_ssh`, `tart_scp`)
  - Add `tart_exec` as primary command execution tool
  - Add `tart_wait_ready` for guest agent readiness
  - Rename file ops to `tart_read_file` / `tart_write_file` (via shared dirs)
  - Add `tart_screenshot` that uses `tart exec screencapture`
  - Document standard response envelope (`ok/data/error`)
  - Document stable error codes

- **T0.2** Define tool boundaries:
  - **Atomic**: `clone`, `run`, `stop`, `delete`, `list`, `get`, `set`, `ip`, `exec`, `wait_ready`
  - **Convenience**: `workspace` (clone→set→run→wait_ready), `cleanup` (stop→delete)

### Quality Gates

- **G0.1** Every tool has JSON schema for inputs, outputs, and error codes
- **G0.2** No tool references SSH or password auth

### Acceptance

- **A0** Spec is implementable without ambiguity

---

## Phase 1 — Swift MCP Skeleton

### Tasks

- **T1.1** Swift package under `mcp/`
  - **T1.1.1** Create SwiftPM project
  - **T1.1.2** Implement stdio MCP transport (JSON-RPC framing)
  - **T1.1.3** Implement tool registry + dispatch

- **T1.2** Tart CLI wrapper
  - **T1.2.1** `Process` runner: `{exitCode, stdout, stderr, durationMs}`
  - **T1.2.2** Env normalization (`TART_HOME`, `PATH`)
  - **T1.2.3** Error mapper: CLI errors → MCP `error.code`

### Quality Gates

- **G1.1** Stub tool (`ping`) works via MCP stdio
- **G1.2** CLI runner unit-tested with fixtures

### Acceptance

- **A1** Can invoke a stub tool over stdio and get valid JSON response

---

## Phase 2 — Core Tart Tools

### Tasks

- **T2.1** Lifecycle tools
  - **T2.1.1** `tart_clone` - Clone from registry/local
  - **T2.1.2** `tart_run` - Start VM with `--no-graphics` default, `--dir` support
  - **T2.1.3** `tart_stop` - Stop running VM
  - **T2.1.4** `tart_delete` - Delete VM

- **T2.2** Info/config tools
  - **T2.2.1** `tart_list` - List VMs with state
  - **T2.2.2** `tart_get` - Get VM config
  - **T2.2.3** `tart_set` - Configure CPU/memory/display
  - **T2.2.4** `tart_ip` - Get VM IP (for reference, not SSH)

### Quality Gates

- **G2.1** All tools return structured JSON
- **G2.2** Errors include `suggestion` field and preserve stderr
- **G2.3** Idempotent where sensible (delete missing → `VM_NOT_FOUND`)

### Acceptance

- **A2** Can clone→run→stop→delete a VM via MCP

---

## Phase 3 — State, Locking, TTL

### Tasks

- **T3.1** State store
  - **T3.1.1** VM record schema:
    ```json
    {
      "name": "ws-123",
      "ownerId": "session-abc",
      "createdAt": "2024-01-11T10:30:00Z",
      "ttlSeconds": 3600,
      "persist": false,
      "baseImage": "ghcr.io/...",
      "sharedDirs": {"project": "/host/path", "out": "/tmp/out"},
      "labels": {}
    }
    ```
  - **T3.1.2** Persist to `~/.tart-mcp/state.json`

- **T3.2** Locking
  - **T3.2.1** File lock on state mutations
  - **T3.2.2** Name allocator: `ws-{timestamp}` default, accept custom

- **T3.3** Convenience tools + GC
  - **T3.3.1** `tart_workspace` - Clone→set→run→wait_ready, returns connection info
  - **T3.3.2** `tart_cleanup` - Stop→delete (safe if partial)
  - **T3.3.3** TTL reaper on server start

### Quality Gates

- **G3.1** Concurrent workspace creation doesn't corrupt state or collide names
- **G3.2** TTL reaper never deletes `persist=true` VMs

### Acceptance

- **A3** Parallel MCP clients can create/manage VMs without races

---

## Phase 4 — Guest Agent Operations

### Tasks

- **T4.1** Readiness
  - **T4.1.1** `tart_wait_ready` - Poll `tart exec` until agent responds
    - Input: `{name, timeoutSeconds}`
    - Output: `{ready: true, bootTimeMs: 12000}`
    - Errors: `AGENT_NOT_READY`, `VM_NOT_RUNNING`

- **T4.2** Command execution
  - **T4.2.1** `tart_exec` - Run command via guest agent
    - Input: `{name, command: string | string[], timeoutSeconds?, cwd?}`
    - Output: `{exitCode, stdout, stderr, durationMs}`
    - Errors: `EXEC_FAILED`, `TIMEOUT`, `AGENT_NOT_READY`
  - **T4.2.2** `tart_exec_script` - Run multiline script (writes to temp file, executes)

- **T4.3** File operations (via shared dirs + exec)
  - **T4.3.1** `tart_screenshot` - Capture VM screen
    - Runs: `tart exec screencapture -x "/Volumes/My Shared Files/out/screen.png"`
    - Returns: `{path: "/host/out/screen.png", base64?: "..."}`
  - **T4.3.2** `tart_read_file` - Copy file from VM to shared dir, return contents
  - **T4.3.3** `tart_write_file` - Write content to shared dir (already accessible in VM)

### Quality Gates

- **G4.1** Primary path uses guest agent, not SSH
- **G4.2** `tart_wait_ready` distinguishes VM not running vs agent not ready
- **G4.3** Screenshot returns base64 inline for small images (<1MB)

### Acceptance

- **A4** Can exec commands and retrieve screenshots using guest agent

---

## Phase 4.5 — SSH Fallback with Auto Key Management

For edge cases: port forwarding, vanilla images, remote access.

### Tasks

- **T4.5.1** SSH Key Management
  - Generate Ed25519 keypair on first MCP server use
  - Store in `~/.tart-mcp/ssh/id_ed25519` (600 permissions)
  - Track key fingerprint in state

- **T4.5.2** Transparent Key Injection
  - **If guest agent available**: Use `tart exec` to inject pubkey
    ```bash
    tart exec vm -- bash -c 'mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys' < pubkey
    ```
  - **If vanilla image (no agent)**: One-time password SSH to inject
    ```bash
    sshpass -p admin ssh admin@$IP 'mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys' < pubkey
    ```
  - Mark VM as `sshReady: true` in state after injection
  - Injection is idempotent (check if key already present)

- **T4.5.3** SSH ControlMaster for Speed
  - Configure persistent socket per-VM: `~/.tart-mcp/ssh/sockets/%h.sock`
  - Auto-create on first SSH connection
  - Reuse for subsequent commands (near-instant)
  - Cleanup socket on VM stop/delete

- **T4.5.4** SSH Tools
  - `tart_ssh` - Run command via SSH (uses key + ControlMaster)
  - `tart_ssh_tunnel` - Port forwarding (returns tunnel info)
  - `tart_scp_upload` - Copy file to VM
  - `tart_scp_download` - Copy file from VM

### SSH Config Template
```
Host tart-*
  User admin
  IdentityFile ~/.tart-mcp/ssh/id_ed25519
  StrictHostKeyChecking no
  UserKnownHostsFile /dev/null
  ControlMaster auto
  ControlPath ~/.tart-mcp/ssh/sockets/%h.sock
  ControlPersist 600
```

### Quality Gates

- **G4.5.1** SSH key generated once, reused across all VMs
- **G4.5.2** Key injection works for both agent and vanilla images
- **G4.5.3** Second SSH command to same VM is < 100ms (ControlMaster)
- **G4.5.4** No password ever exposed in logs or tool responses

### Acceptance

- **A4.5** Can SSH into vanilla image VM after transparent key setup

---

## Phase 5 — E2E Test Harness

### Tasks

- **T5.1** E2E runner
  - **T5.1.1** Spawn MCP server as child process
  - **T5.1.2** Simple MCP client for tests

- **T5.2** Golden flow test
  - **T5.2.1** `workspace` → `wait_ready` → `exec echo hello` → `screenshot` → `cleanup`
  - **T5.2.2** Exponential backoff on readiness polling
  - **T5.2.3** Always cleanup via defer; `KEEP_VM_ON_FAILURE=1` escape hatch

- **T5.3** Artifacts
  - **T5.3.1** Per-run dir: requests, CLI output, timings, screenshot
  - **T5.3.2** On failure, print actionable summary

- **T5.4** Concurrency test
  - **T5.4.1** 2 parallel workspaces to validate locking

### Quality Gates

- **G5.1** Golden flow runs without manual intervention
- **G5.2** Artifacts sufficient to debug failures

### Acceptance

- **A5** E2E passes locally; failures never leave orphaned VMs

---

## Phase 6 — Documentation

### Tasks

- **T6.1** Update README with:
  - Quick start: install tart, run MCP, try workspace
  - Tool reference
- **T6.2** Troubleshooting:
  - Guest agent not responding
  - VM won't start (resources, keychain)
  - Shared dir not accessible

### Quality Gates

- **G6.1** New user can run E2E from scratch following docs

### Acceptance

- **A6** Day-1 reproducible setup

---

## Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│  Host                                                           │
│                                                                 │
│  ┌─────────────────┐     ┌─────────────────────────────────┐   │
│  │  Claude Code    │────▶│  Tart MCP Server                │   │
│  │                 │ MCP │                                  │   │
│  │  tart_workspace │     │  ┌─────────────────────────────┐│   │
│  │  tart_exec      │     │  │ State + SSH Keys            ││   │
│  │  tart_ssh       │     │  │ ~/.tart-mcp/                ││   │
│  │  tart_cleanup   │     │  └─────────────────────────────┘│   │
│  └─────────────────┘     └──────────────┬──────────────────┘   │
│                                         │                       │
│                          ┌──────────────┴──────────────┐       │
│                          │                             │       │
│                    ┌─────▼─────┐               ┌───────▼─────┐ │
│                    │ tart exec │               │ SSH + Keys  │ │
│                    │ (primary) │               │ (fallback)  │ │
│                    └─────┬─────┘               └───────┬─────┘ │
│                          │                             │       │
│                    Unix Socket                  ControlMaster  │
│                          │                             │       │
│  ┌───────────────────────┼─────────────────────────────┼──────┐│
│  │  Tart VM              ▼                             ▼      ││
│  │           ┌─────────────────────┐    ┌──────────────────┐  ││
│  │           │ Guest Agent (Go)    │    │ SSH Server       │  ││
│  │           │ - Command exec      │    │ - Auto key inject│  ││
│  │           │ - Clipboard         │    │ - Port forwarding│  ││
│  │           └─────────────────────┘    └──────────────────┘  ││
│  │                                                             ││
│  │  /Volumes/My Shared Files/                                 ││
│  │    ├── project/ ──────────▶ ~/MyApp (host)                 ││
│  │    └── out/ ──────────────▶ /tmp/tart-out (host)           ││
│  └─────────────────────────────────────────────────────────────┘│
└─────────────────────────────────────────────────────────────────┘
```

---

## Tool Summary

| Tool | Type | Description |
|------|------|-------------|
| `tart_clone` | Atomic | Clone VM from registry/local |
| `tart_run` | Atomic | Start VM (headless, with shared dirs) |
| `tart_stop` | Atomic | Stop VM |
| `tart_delete` | Atomic | Delete VM |
| `tart_list` | Atomic | List all VMs |
| `tart_get` | Atomic | Get VM config |
| `tart_set` | Atomic | Configure VM resources |
| `tart_ip` | Atomic | Get VM IP |
| `tart_wait_ready` | Atomic | Wait for guest agent |
| `tart_exec` | Atomic | Execute command via agent |
| `tart_exec_script` | Atomic | Execute multiline script |
| `tart_screenshot` | Atomic | Capture screen |
| `tart_read_file` | Atomic | Read file from VM |
| `tart_write_file` | Atomic | Write file to VM |
| `tart_ssh` | Fallback | Run command via SSH |
| `tart_ssh_tunnel` | Fallback | Create port forward tunnel |
| `tart_ssh_tunnel_close` | Fallback | Close tunnel |
| `tart_scp_upload` | Fallback | Copy file to VM via SCP |
| `tart_scp_download` | Fallback | Copy file from VM via SCP |
| `tart_workspace` | Convenience | Create ready-to-use workspace |
| `tart_cleanup` | Convenience | Stop and delete VM |
