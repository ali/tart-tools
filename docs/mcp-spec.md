# Tart MCP Server Specification

## Overview

An MCP server that wraps Tart CLI commands, enabling AI agents to manage macOS virtual machines.

## Tools

### VM Lifecycle

#### `tart_clone`
Clone a VM from a registry or local source.

```typescript
{
  name: "tart_clone",
  description: "Clone a macOS VM from registry or local source",
  parameters: {
    source: {
      type: "string",
      description: "Source image (e.g., 'ghcr.io/cirruslabs/macos-tahoe-xcode:16.3' or local VM name)",
      required: true
    },
    name: {
      type: "string",
      description: "Name for the new VM",
      required: true
    }
  }
}
```

#### `tart_run`
Start a VM.

```typescript
{
  name: "tart_run",
  description: "Start a Tart VM",
  parameters: {
    name: {
      type: "string",
      description: "VM name to start",
      required: true
    },
    headless: {
      type: "boolean",
      description: "Run without GUI window (default: true)",
      default: true
    },
    sharedDirs: {
      type: "array",
      items: {
        type: "object",
        properties: {
          name: { type: "string" },
          hostPath: { type: "string" }
        }
      },
      description: "Directories to share with VM"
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
  parameters: {
    name: {
      type: "string",
      description: "VM name to stop",
      required: true
    }
  }
}
```

#### `tart_delete`
Delete a VM.

```typescript
{
  name: "tart_delete",
  description: "Delete a Tart VM",
  parameters: {
    name: {
      type: "string",
      description: "VM name to delete",
      required: true
    }
  }
}
```

### VM Information

#### `tart_list`
List all VMs.

```typescript
{
  name: "tart_list",
  description: "List all Tart VMs with status",
  parameters: {}
}
```

Returns:
```json
{
  "vms": [
    {
      "name": "dev-vm",
      "state": "running",
      "cpu": 4,
      "memory": 8192,
      "disk": 80
    }
  ]
}
```

#### `tart_get`
Get VM configuration.

```typescript
{
  name: "tart_get",
  description: "Get Tart VM configuration",
  parameters: {
    name: {
      type: "string",
      description: "VM name",
      required: true
    }
  }
}
```

#### `tart_ip`
Get VM IP address.

```typescript
{
  name: "tart_ip",
  description: "Get IP address of a running VM",
  parameters: {
    name: {
      type: "string",
      description: "VM name",
      required: true
    }
  }
}
```

### VM Configuration

#### `tart_set`
Configure VM resources.

```typescript
{
  name: "tart_set",
  description: "Configure Tart VM resources",
  parameters: {
    name: {
      type: "string",
      description: "VM name",
      required: true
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
  }
}
```

### SSH Operations

#### `tart_ssh`
Execute command via SSH.

```typescript
{
  name: "tart_ssh",
  description: "Execute command in VM via SSH",
  parameters: {
    name: {
      type: "string",
      description: "VM name",
      required: true
    },
    command: {
      type: "string",
      description: "Command to execute",
      required: true
    },
    user: {
      type: "string",
      description: "SSH user (default: admin)",
      default: "admin"
    },
    password: {
      type: "string",
      description: "SSH password (default: admin)",
      default: "admin"
    },
    timeout: {
      type: "integer",
      description: "Command timeout in seconds",
      default: 300
    }
  }
}
```

#### `tart_scp`
Copy files to/from VM.

```typescript
{
  name: "tart_scp",
  description: "Copy files to/from VM via SCP",
  parameters: {
    name: {
      type: "string",
      description: "VM name",
      required: true
    },
    source: {
      type: "string",
      description: "Source path (prefix with 'vm:' for VM paths)",
      required: true
    },
    destination: {
      type: "string",
      description: "Destination path (prefix with 'vm:' for VM paths)",
      required: true
    }
  }
}

// Examples:
// Local to VM: source="/path/file", destination="vm:/path/file"
// VM to local: source="vm:/path/file", destination="/path/file"
```

### Visual Operations

#### `tart_screenshot`
Capture VM screenshot.

```typescript
{
  name: "tart_screenshot",
  description: "Capture screenshot from VM",
  parameters: {
    name: {
      type: "string",
      description: "VM name",
      required: true
    },
    outputPath: {
      type: "string",
      description: "Local path to save screenshot",
      required: true
    }
  }
}
```

Implementation:
```bash
# Inside VM via SSH
screencapture -x /tmp/screenshot.png
# Then SCP out
scp admin@$VM_IP:/tmp/screenshot.png $outputPath
```

### Registry Operations

#### `tart_pull`
Pull image from registry.

```typescript
{
  name: "tart_pull",
  description: "Pull VM image from OCI registry",
  parameters: {
    image: {
      type: "string",
      description: "Image reference (e.g., 'ghcr.io/cirruslabs/macos-tahoe-xcode:16.3')",
      required: true
    }
  }
}
```

#### `tart_push`
Push VM to registry.

```typescript
{
  name: "tart_push",
  description: "Push VM to OCI registry",
  parameters: {
    name: {
      type: "string",
      description: "Local VM name",
      required: true
    },
    image: {
      type: "string",
      description: "Target image reference",
      required: true
    }
  }
}
```

## Compound Operations

These are convenience tools that combine multiple operations:

#### `tart_workspace`
Create and start a ready-to-use workspace.

```typescript
{
  name: "tart_workspace",
  description: "Create ephemeral workspace VM from image",
  parameters: {
    image: {
      type: "string",
      description: "Base image",
      default: "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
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
    }
  }
}
```

Returns:
```json
{
  "name": "workspace-1736612345",
  "ip": "192.168.64.5",
  "ssh": "ssh admin@192.168.64.5",
  "projectPath": "/Volumes/My Shared Files/project"
}
```

#### `tart_cleanup`
Stop and delete a workspace.

```typescript
{
  name: "tart_cleanup",
  description: "Stop and delete a VM",
  parameters: {
    name: {
      type: "string",
      description: "VM name to cleanup",
      required: true
    }
  }
}
```

## Error Handling

All tools should return structured errors:

```json
{
  "error": {
    "code": "VM_NOT_FOUND",
    "message": "VM 'nonexistent' does not exist",
    "suggestion": "Use tart_list to see available VMs"
  }
}
```

Error codes:
- `VM_NOT_FOUND` - VM doesn't exist
- `VM_NOT_RUNNING` - VM is stopped (for operations requiring running VM)
- `VM_ALREADY_RUNNING` - VM already running (for start operations)
- `SSH_FAILED` - SSH connection failed
- `TIMEOUT` - Operation timed out
- `REGISTRY_ERROR` - Registry pull/push failed
- `RESOURCE_ERROR` - Not enough CPU/memory/disk

## Implementation Notes

### SSH Key Management

For seamless SSH, the MCP server should:
1. Generate an SSH key pair on first use
2. Inject public key into VMs on creation
3. Use key-based auth instead of password

### Async Operations

Long-running operations (clone, pull) should:
1. Return immediately with operation ID
2. Provide status polling mechanism
3. Support cancellation

### Resource Tracking

Track active VMs to:
1. Warn about resource pressure
2. Cleanup orphaned VMs
3. Prevent duplicate names
