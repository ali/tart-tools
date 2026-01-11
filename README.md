# tart-tools

**Give AI agents their own Mac.**

This project provides MCP servers, skills, and tooling for AI agents (Claude, etc.) to work with [Tart](https://tart.run) macOS virtual machines. Instead of running commands on your host machine, agents get ephemeral, isolated macOS environments they can use freely.

## The Vision

```
┌─────────────────────────────────────────────────────────┐
│  Your Mac (Host)                                         │
│                                                          │
│  ┌────────────────────────────────────────────────────┐ │
│  │  Claude Code                                        │ │
│  │                                                      │ │
│  │  → Spins up Tart VM                                 │ │
│  │  → SSHes into its own macOS                         │ │
│  │  → Builds, tests, experiments freely                │ │
│  │  → Takes screenshots, automates UI                  │ │
│  │  → Tears down VM when done                          │ │
│  │                                                      │ │
│  └────────────────────────────────────────────────────┘ │
│                           │                              │
│                           ▼                              │
│  ┌────────────────────────────────────────────────────┐ │
│  │  Tart VM: claude-workspace                          │ │
│  │                                                      │ │
│  │  macOS Tahoe 26.2 + Xcode                           │ │
│  │  Full GUI (headless but present)                    │ │
│  │  Complete isolation from host                       │ │
│  │  Ephemeral - destroyed after session                │ │
│  └────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────┘
```

## Why macOS VMs for Agents?

| Capability | Benefit |
|------------|---------|
| **Isolation** | Agent can break things without affecting host |
| **Visual workspace** | Screenshots, UI automation, GUI debugging |
| **Clean state** | Fresh VM = no accumulated cruft |
| **Parallel agents** | Multiple VMs = multiple independent workspaces |
| **CI parity** | Same environment locally and in CI |
| **Pro app access** | Figma, Sketch, Logic, Final Cut automation |

A Linux VM makes an agent a CLI daemon. A macOS VM makes it a desktop user.

## Components

### MCP Server (`mcp/`)
Tool definitions for Tart VM management:
- `tart_clone` - Clone VM from registry
- `tart_run` - Start VM (headless or GUI)
- `tart_ssh` - Execute commands via SSH
- `tart_screenshot` - Capture VM screen
- `tart_stop` / `tart_delete` - Lifecycle management

### Skills (`skills/`)
High-level workflows for agents:
- `/vm-workspace` - Bootstrap a development environment
- `/vm-test` - Run tests in isolated VM
- `/vm-screenshot` - Visual verification workflow

### Documentation (`docs/`)
- [Vision](docs/vision.md) - Full design rationale
- [MCP Specification](docs/mcp-spec.md) - Tool definitions
- [Workflows](docs/workflows.md) - Agent usage patterns
- [Setup Guide](docs/setup.md) - Getting Tart running

## Quick Start

```bash
# Install Tart
brew install cirruslabs/cli/tart

# Pull a base image
tart clone ghcr.io/cirruslabs/macos-tahoe-xcode:latest dev-vm

# Configure for automation
tart set dev-vm --display 1920x1080
tart set dev-vm --cpu 4
tart set dev-vm --memory 8192

# Run headless
tart run dev-vm --no-graphics &

# SSH in
ssh admin@$(tart ip dev-vm)
```

## Status

🚧 **Early exploration** - We're designing the MCP server and skill set. See `docs/` for current thinking.

## Links

- [Tart](https://tart.run) - macOS/Linux VMs on Apple Silicon
- [Cirrus Labs Images](https://github.com/cirruslabs/macos-image-templates) - Pre-built VM images
- [Packer Plugin](https://developer.hashicorp.com/packer/integrations/cirruslabs/tart) - Build custom images
- [Tartelet](https://github.com/shapehq/tartelet) - GitHub Actions integration
