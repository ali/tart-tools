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
│  │  → Runs commands via guest agent                    │ │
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
│  │  macOS Sequoia + Xcode                              │ │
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

## Key Innovation: No SSH Required

Tart's guest agent (`tart exec`) enables command execution over Unix socket — no SSH setup, keys, or authentication needed:

```bash
# Old way (SSH)
ssh admin@$(tart ip vm) "xcodebuild build"  # Needs keys, auth, network

# New way (guest agent)
tart exec vm -- xcodebuild build  # Instant, no auth, Unix socket
```

Combined with shared directories for file access, agents get a zero-friction VM experience.

## Components

### MCP Server (`mcp/`)
Tool definitions for Tart VM management:
- `tart_workspace` - Create ready-to-use workspace VM
- `tart_exec` - Run commands via guest agent
- `tart_screenshot` - Capture VM screen
- `tart_cleanup` - Tear down VM
- And more atomic tools for fine-grained control

### Skills (`skills/`)
High-level workflows for agents:
- `/vm-workspace` - Bootstrap a development environment
- `/vm-test` - Run tests in isolated VM
- `/vm-build` - Build project in VM
- `/vm-screenshot` - Visual verification workflow

### Documentation (`docs/`)
- [Vision](docs/vision.md) - Full design rationale
- [MCP Specification](docs/mcp-spec.md) - Tool definitions
- [Workflows](docs/workflows.md) - Agent usage patterns
- [Setup Guide](docs/setup.md) - Getting Tart running
- [Implementation Plan](docs/plan-v2.md) - Build roadmap

## Quick Start

```bash
# Install Tart
brew install cirruslabs/cli/tart

# Pull a base image (has guest agent pre-installed)
tart clone ghcr.io/cirruslabs/macos-sequoia-xcode:latest dev-vm

# Configure for automation
tart set dev-vm --display 1920x1080
tart set dev-vm --cpu 4
tart set dev-vm --memory 8192

# Run headless with shared directory
tart run dev-vm --no-graphics --dir=project:~/MyApp &

# Execute commands (no SSH!)
tart exec dev-vm -- ls "/Volumes/My Shared Files/project"
tart exec dev-vm -- xcodebuild build -project "/Volumes/My Shared Files/project/MyApp.xcodeproj"

# Take screenshot
tart exec dev-vm -- screencapture -x "/Volumes/My Shared Files/project/screenshot.png"

# Cleanup
tart stop dev-vm
tart delete dev-vm
```

## Status

🚧 **Active development** - Building the MCP server and skill set. See `docs/plan-v2.md` for roadmap.

## Links

- [Tart](https://tart.run) - macOS/Linux VMs on Apple Silicon
- [Cirrus Labs Images](https://github.com/cirruslabs/macos-image-templates) - Pre-built VM images with guest agent
- [Tart Guest Agent](https://github.com/cirruslabs/tart-guest-agent) - Enables `tart exec`
- [Packer Plugin](https://developer.hashicorp.com/packer/integrations/cirruslabs/tart) - Build custom images
- [Tartelet](https://github.com/shapehq/tartelet) - GitHub Actions integration
