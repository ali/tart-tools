# tart-mcp

MCP (Model Context Protocol) server for Tart virtual machines. Enables AI agents to create, manage, and interact with macOS VMs.

## Features

- **Lifecycle Management**: Clone, run, stop, delete VMs
- **Guest Agent**: Execute commands, read/write files, take screenshots
- **SSH Fallback**: For vanilla images without guest agent
- **State Management**: Track VMs with TTL-based cleanup
- **Convenience Tools**: One-shot workspace creation

## Installation

```bash
cd mcp
swift build -c release
```

Binary will be at `.build/release/tart-mcp`.

## Usage

The server communicates via JSON-RPC 2.0 over stdio:

```bash
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | ./tart-mcp
```

## Tools

### Lifecycle
- `tart_clone` - Clone a VM from an image
- `tart_run` - Start a VM (headless by default)
- `tart_stop` - Stop a running VM
- `tart_delete` - Delete a VM

### Info
- `tart_list` - List all VMs
- `tart_get` - Get VM configuration
- `tart_set` - Set VM configuration (CPU, memory, display)
- `tart_ip` - Get VM IP address

### Guest Agent
- `tart_wait_ready` - Wait for guest agent to be ready
- `tart_exec` - Execute a command via guest agent
- `tart_exec_script` - Execute a shell script
- `tart_screenshot` - Take a screenshot
- `tart_read_file` - Read a file from VM
- `tart_write_file` - Write a file to VM

### SSH Fallback
- `tart_ssh_setup` - Generate and inject SSH keys
- `tart_ssh` - Execute command via SSH
- `tart_scp_upload` - Upload file via SCP
- `tart_scp_download` - Download file via SCP
- `tart_ssh_tunnel` - Create SSH tunnel

### Convenience
- `tart_workspace` - Create a ready-to-use VM (clone → configure → run → wait)
- `tart_cleanup` - Stop and delete a VM with state cleanup

## Development

```bash
# Build
swift build

# Test
swift test

# Run
swift run tart-mcp
```

## License

MIT
