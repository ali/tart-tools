# Tart MCP Server Specification

## Overview

An MCP server that enables AI agents to manage macOS virtual machines via Tart. Uses `tart exec` (guest agent) for command execution and shared directories for file access — no SSH required.

## Design Principles

1. **No SSH** — All operations use `tart exec` (guest agent over Unix socket) or shared directories
2. **Structured responses** — Every tool returns JSON with consistent envelope
3. **Actionable errors** — Errors include codes, messages, and suggestions
4. **Idempotent where sensible** — Deleting a missing VM returns `VM_NOT_FOUND`, not crash

## Response Envelope

All tools return:

```typescript
// Success
{
  ok: true,
  data: { ... }  // Tool-specific response
}

// Error
{
  ok: false,
  error: {
    code: "VM_NOT_FOUND",
    message: "VM 'foo' does not exist",
    suggestion: "Use tart_list to see available VMs",
    details?: string  // CLI stderr if relevant
  }
}
```

## Error Codes

| Code | Description |
|------|-------------|
| `VM_NOT_FOUND` | VM doesn't exist |
| `VM_NOT_RUNNING` | VM is stopped (for ops requiring running VM) |
| `VM_ALREADY_RUNNING` | VM already running (for start ops) |
| `VM_ALREADY_EXISTS` | VM name already taken |
| `AGENT_NOT_READY` | Guest agent not responding |
| `EXEC_FAILED` | Command execution failed |
| `EXEC_TIMEOUT` | Command timed out |
| `CLONE_FAILED` | Clone operation failed |
| `REGISTRY_ERROR` | Registry pull/push failed |
| `RESOURCE_ERROR` | Not enough CPU/memory/disk |
| `STATE_ERROR` | State file corruption or lock failure |

---

## Tools

### VM Lifecycle

#### `tart_clone`

Clone a VM from registry or local source.

```typescript
{
  name: "tart_clone",
  description: "Clone a macOS VM from registry or local source",
  inputSchema: {
    type: "object",
    properties: {
      source: {
        type: "string",
        description: "Source image (e.g., 'ghcr.io/cirruslabs/macos-sequoia-xcode:latest')"
      },
      name: {
        type: "string",
        description: "Name for the new VM (auto-generated if omitted)"
      }
    },
    required: ["source"]
  }
}
```

Returns:
```json
{
  "ok": true,
  "data": {
    "name": "ws-1736612345",
    "source": "ghcr.io/cirruslabs/macos-sequoia-xcode:latest",
    "durationMs": 45000
  }
}
```

#### `tart_run`

Start a VM.

```typescript
{
  name: "tart_run",
  description: "Start a Tart VM",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name to start"
      },
      headless: {
        type: "boolean",
        description: "Run without GUI window",
        default: true
      },
      sharedDirs: {
        type: "object",
        description: "Directories to share: {mountName: hostPath}",
        additionalProperties: { type: "string" }
      }
    },
    required: ["name"]
  }
}
```

Returns:
```json
{
  "ok": true,
  "data": {
    "name": "ws-1736612345",
    "pid": 12345,
    "sharedDirs": {
      "project": "/Users/ali/MyApp",
      "out": "/tmp/tart-out"
    }
  }
}
```

#### `tart_stop`

Stop a running VM.

```typescript
{
  name: "tart_stop",
  description: "Stop a running Tart VM",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name to stop"
      }
    },
    required: ["name"]
  }
}
```

#### `tart_delete`

Delete a VM.

```typescript
{
  name: "tart_delete",
  description: "Delete a Tart VM",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name to delete"
      }
    },
    required: ["name"]
  }
}
```

---

### VM Information

#### `tart_list`

List all VMs.

```typescript
{
  name: "tart_list",
  description: "List all Tart VMs with status",
  inputSchema: {
    type: "object",
    properties: {}
  }
}
```

Returns:
```json
{
  "ok": true,
  "data": {
    "vms": [
      {
        "name": "ws-1736612345",
        "state": "running",
        "cpu": 4,
        "memory": 8192,
        "disk": 80
      },
      {
        "name": "dev-base",
        "state": "stopped",
        "cpu": 4,
        "memory": 8192,
        "disk": 50
      }
    ]
  }
}
```

#### `tart_get`

Get VM configuration.

```typescript
{
  name: "tart_get",
  description: "Get Tart VM configuration",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      }
    },
    required: ["name"]
  }
}
```

Returns:
```json
{
  "ok": true,
  "data": {
    "name": "ws-1736612345",
    "state": "running",
    "cpu": 4,
    "memory": 8192,
    "disk": 80,
    "display": "1920x1080",
    "os": "macOS",
    "macAddress": "..."
  }
}
```

#### `tart_set`

Configure VM resources. VM must be stopped.

```typescript
{
  name: "tart_set",
  description: "Configure Tart VM resources",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      cpu: {
        type: "integer",
        description: "Number of CPU cores"
      },
      memory: {
        type: "integer",
        description: "Memory in MB"
      },
      display: {
        type: "string",
        description: "Display resolution (e.g., '1920x1080')"
      }
    },
    required: ["name"]
  }
}
```

#### `tart_ip`

Get VM IP address.

```typescript
{
  name: "tart_ip",
  description: "Get IP address of a running VM",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      }
    },
    required: ["name"]
  }
}
```

Returns:
```json
{
  "ok": true,
  "data": {
    "ip": "192.168.64.5"
  }
}
```

---

### Guest Agent Operations

#### `tart_wait_ready`

Wait for guest agent to be ready. Polls until agent responds or timeout.

```typescript
{
  name: "tart_wait_ready",
  description: "Wait for VM guest agent to be ready",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      timeoutSeconds: {
        type: "integer",
        description: "Max time to wait",
        default: 120
      }
    },
    required: ["name"]
  }
}
```

Returns:
```json
{
  "ok": true,
  "data": {
    "ready": true,
    "bootTimeMs": 45000
  }
}
```

#### `tart_exec`

Execute command in VM via guest agent.

```typescript
{
  name: "tart_exec",
  description: "Execute command in VM via guest agent (no SSH)",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      command: {
        oneOf: [
          { type: "string", description: "Command string" },
          { type: "array", items: { type: "string" }, description: "Command + args array" }
        ]
      },
      timeoutSeconds: {
        type: "integer",
        description: "Command timeout",
        default: 300
      }
    },
    required: ["name", "command"]
  }
}
```

Returns:
```json
{
  "ok": true,
  "data": {
    "exitCode": 0,
    "stdout": "Hello from VM!\n",
    "stderr": "",
    "durationMs": 150
  }
}
```

#### `tart_exec_script`

Execute a multiline script in VM. Writes script to temp file and executes.

```typescript
{
  name: "tart_exec_script",
  description: "Execute multiline script in VM",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      script: {
        type: "string",
        description: "Script contents (bash by default)"
      },
      interpreter: {
        type: "string",
        description: "Interpreter path",
        default: "/bin/bash"
      },
      timeoutSeconds: {
        type: "integer",
        default: 300
      }
    },
    required: ["name", "script"]
  }
}
```

---

### File Operations

All file operations use shared directories. The VM mounts host directories at `/Volumes/My Shared Files/`.

#### `tart_screenshot`

Capture VM screenshot.

```typescript
{
  name: "tart_screenshot",
  description: "Capture screenshot from VM desktop",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      display: {
        type: "integer",
        description: "Display number (for multi-monitor)",
        default: 1
      }
    },
    required: ["name"]
  }
}
```

Implementation: Runs `screencapture -x` via `tart exec`, saves to shared `out` directory.

Returns:
```json
{
  "ok": true,
  "data": {
    "path": "/tmp/tart-out/ws-123/screenshot-1736612345.png",
    "width": 1920,
    "height": 1080,
    "base64": "iVBORw0KGgo..."  // Included if < 1MB
  }
}
```

#### `tart_read_file`

Read file from VM by copying to shared directory.

```typescript
{
  name: "tart_read_file",
  description: "Read file contents from VM",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      path: {
        type: "string",
        description: "Path inside VM"
      },
      encoding: {
        type: "string",
        enum: ["utf8", "base64"],
        default: "utf8"
      }
    },
    required: ["name", "path"]
  }
}
```

Implementation: Runs `cp <path> "/Volumes/My Shared Files/out/"` via `tart exec`, reads from host.

Returns:
```json
{
  "ok": true,
  "data": {
    "path": "/var/log/system.log",
    "content": "...",
    "size": 4096,
    "encoding": "utf8"
  }
}
```

#### `tart_write_file`

Write file to VM via shared directory.

```typescript
{
  name: "tart_write_file",
  description: "Write file to VM",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      path: {
        type: "string",
        description: "Destination path inside VM"
      },
      content: {
        type: "string",
        description: "File content"
      },
      encoding: {
        type: "string",
        enum: ["utf8", "base64"],
        default: "utf8"
      }
    },
    required: ["name", "path", "content"]
  }
}
```

Implementation: Writes to shared `in` directory on host, then `cp` inside VM.

---

### SSH Operations (Fallback)

For edge cases where guest agent isn't available or SSH-specific features are needed (port forwarding, vanilla images). SSH keys are auto-generated and injected transparently.

#### SSH Key Management

On first use, the MCP server:
1. Generates Ed25519 keypair at `~/.tart-mcp/ssh/id_ed25519`
2. Sets 600 permissions on private key
3. Tracks key fingerprint in state

Key injection happens automatically when SSH tools are first used on a VM:
- **If guest agent available**: Injects via `tart exec`
- **If vanilla image**: One-time password auth to inject key

All subsequent SSH uses key auth with ControlMaster for speed.

#### `tart_ssh`

Run command via SSH. Auto-injects key if needed.

```typescript
{
  name: "tart_ssh",
  description: "Run command in VM via SSH (fallback for vanilla images or port forwarding)",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      command: {
        type: "string",
        description: "Command to run"
      },
      timeoutSeconds: {
        type: "integer",
        default: 300
      }
    },
    required: ["name", "command"]
  }
}
```

Returns:
```json
{
  "ok": true,
  "data": {
    "exitCode": 0,
    "stdout": "...",
    "stderr": "",
    "durationMs": 150,
    "method": "ssh"  // Indicates SSH was used, not guest agent
  }
}
```

#### `tart_ssh_tunnel`

Create SSH port forward tunnel.

```typescript
{
  name: "tart_ssh_tunnel",
  description: "Create SSH tunnel for port forwarding",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      localPort: {
        type: "integer",
        description: "Port on host to listen on"
      },
      remotePort: {
        type: "integer",
        description: "Port in VM to forward to"
      },
      remoteHost: {
        type: "string",
        description: "Host in VM to forward to",
        default: "localhost"
      }
    },
    required: ["name", "localPort", "remotePort"]
  }
}
```

Returns:
```json
{
  "ok": true,
  "data": {
    "tunnelId": "tunnel-abc123",
    "localPort": 8080,
    "remotePort": 8080,
    "remoteHost": "localhost",
    "url": "http://localhost:8080"
  }
}
```

#### `tart_ssh_tunnel_close`

Close an SSH tunnel.

```typescript
{
  name: "tart_ssh_tunnel_close",
  description: "Close an SSH tunnel",
  inputSchema: {
    type: "object",
    properties: {
      tunnelId: {
        type: "string",
        description: "Tunnel ID from tart_ssh_tunnel"
      }
    },
    required: ["tunnelId"]
  }
}
```

#### `tart_scp_upload`

Copy file to VM via SCP.

```typescript
{
  name: "tart_scp_upload",
  description: "Copy file from host to VM via SCP",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      localPath: {
        type: "string",
        description: "Path on host"
      },
      remotePath: {
        type: "string",
        description: "Destination path in VM"
      }
    },
    required: ["name", "localPath", "remotePath"]
  }
}
```

#### `tart_scp_download`

Copy file from VM via SCP.

```typescript
{
  name: "tart_scp_download",
  description: "Copy file from VM to host via SCP",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name"
      },
      remotePath: {
        type: "string",
        description: "Path in VM"
      },
      localPath: {
        type: "string",
        description: "Destination path on host"
      }
    },
    required: ["name", "remotePath", "localPath"]
  }
}
```

---

### Convenience Operations

These combine multiple atomic operations for common workflows.

#### `tart_workspace`

Create and start a ready-to-use workspace VM.

```typescript
{
  name: "tart_workspace",
  description: "Create ephemeral workspace VM from image",
  inputSchema: {
    type: "object",
    properties: {
      image: {
        type: "string",
        description: "Base image",
        default: "ghcr.io/cirruslabs/macos-sequoia-xcode:latest"
      },
      name: {
        type: "string",
        description: "VM name (auto-generated if omitted)"
      },
      projectDir: {
        type: "string",
        description: "Host directory to mount as project"
      },
      cpu: {
        type: "integer",
        default: 4
      },
      memory: {
        type: "integer",
        default: 8192
      },
      display: {
        type: "string",
        default: "1920x1080"
      },
      ttlSeconds: {
        type: "integer",
        description: "Auto-cleanup after this many seconds (0 = no TTL)",
        default: 3600
      }
    }
  }
}
```

Implementation:
1. Clone from image (or reuse if exists)
2. Set CPU/memory/display
3. Run with shared dirs: `project` → projectDir, `out` → temp output dir
4. Wait for guest agent ready

Returns:
```json
{
  "ok": true,
  "data": {
    "name": "ws-1736612345",
    "image": "ghcr.io/cirruslabs/macos-sequoia-xcode:latest",
    "projectPath": "/Volumes/My Shared Files/project",
    "outPath": "/tmp/tart-out/ws-1736612345",
    "bootTimeMs": 45000,
    "ready": true
  }
}
```

#### `tart_cleanup`

Stop and delete a VM. Safe to call even if VM is already stopped/deleted.

```typescript
{
  name: "tart_cleanup",
  description: "Stop and delete a VM",
  inputSchema: {
    type: "object",
    properties: {
      name: {
        type: "string",
        description: "VM name to cleanup"
      }
    },
    required: ["name"]
  }
}
```

Returns:
```json
{
  "ok": true,
  "data": {
    "name": "ws-1736612345",
    "wasStopped": true,
    "wasDeleted": true
  }
}
```

---

## State Management

The MCP server maintains state in `~/.tart-mcp/state.json`:

```json
{
  "version": 1,
  "ssh": {
    "keyFingerprint": "SHA256:abc123...",
    "keyPath": "~/.tart-mcp/ssh/id_ed25519"
  },
  "vms": {
    "ws-1736612345": {
      "name": "ws-1736612345",
      "ownerId": "session-abc",
      "createdAt": "2024-01-11T10:30:00Z",
      "ttlSeconds": 3600,
      "persist": false,
      "baseImage": "ghcr.io/cirruslabs/macos-sequoia-xcode:latest",
      "sharedDirs": {
        "project": "/Users/ali/MyApp",
        "out": "/tmp/tart-out/ws-1736612345"
      },
      "sshReady": true,
      "labels": {}
    }
  },
  "tunnels": {
    "tunnel-abc123": {
      "vmName": "ws-1736612345",
      "localPort": 8080,
      "remotePort": 8080,
      "pid": 12345
    }
  }
}
```

### TTL & Cleanup

- VMs with `ttlSeconds > 0` are cleaned up after expiry
- TTL reaper runs on server start
- `persist: true` VMs are never auto-deleted
- Manual `tart_cleanup` always works regardless of TTL/persist

### Concurrency

- File lock on `state.json` for all mutations
- Name allocator ensures unique names across concurrent clients
