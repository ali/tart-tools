# Vision: Agents with Their Own Macs

## The Problem

AI agents running on a host machine face fundamental constraints:

1. **Sandboxing** - Agents are (rightfully) restricted from dangerous operations
2. **State pollution** - Host accumulates cruft from agent experiments
3. **Risk** - A mistake could affect the user's real environment
4. **Limited GUI** - Most agent work is CLI-only, missing visual capabilities

## The Solution

Give agents their own ephemeral macOS virtual machines.

```
┌─────────────────────────────────────────────────────────┐
│  Host Machine                                            │
│                                                          │
│  ┌──────────────┐    ┌──────────────────────────────┐   │
│  │ Claude Code  │───▶│  Tart VM                     │   │
│  │              │    │                              │   │
│  │ - Orchestrate│    │  - Full macOS                │   │
│  │ - tart exec  │    │  - Xcode, simulators         │   │
│  │ - Screenshot │    │  - Break things freely       │   │
│  │ - Tear down  │    │  - Ephemeral, disposable     │   │
│  └──────────────┘    └──────────────────────────────┘   │
└─────────────────────────────────────────────────────────┘
```

## Why macOS VMs Specifically?

### Beyond Apple Development

A Debian VM makes an agent a CLI daemon. A macOS VM makes it a **desktop user**.

| Dimension | Linux VM | macOS VM |
|-----------|----------|----------|
| Primary mode | CLI-first, headless | GUI-first, visual |
| Screenshot value | Terminal text | Rich desktop state |
| UI automation | Fragmented (X11/Wayland) | Unified Accessibility API |
| App ecosystem | FOSS CLI tools | Pro creative apps |
| Consistency | 1000 distros | One macOS |

### Multimodal Advantage

Claude is multimodal - it can *see*. A macOS VM provides:

- **Meaningful screenshots** - UI state, not just logs
- **Universal app control** - AppleScript works on everything
- **Visual debugging** - See the bug, don't just read about it
- **Screen recording** - Documentation, demos, user education

### Professional App Automation

macOS unlocks automation of apps that don't exist elsewhere:

```
Figma        → Export assets programmatically
Sketch       → Design automation
Logic Pro    → Audio rendering pipelines
Final Cut    → Video compilation
Affinity     → Batch image processing
Preview      → PDF manipulation
```

## Architecture

### Single-Agent Flow

```
1. Agent receives task
2. Clone fresh VM from registry
3. Mount project directory into VM
4. Run commands via guest agent (tart exec)
5. Results available via shared directories
6. Destroy VM
```

### Multi-Agent Orchestration

```
┌─────────────────────────────────────────────────────────┐
│  Orchestrator (Main Claude)                              │
│                                                          │
│  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐        │
│  │ Agent 1     │ │ Agent 2     │ │ Agent 3     │        │
│  │ VM: test-1  │ │ VM: test-2  │ │ VM: build-1 │        │
│  │ iOS tests   │ │ macOS tests │ │ visionOS    │        │
│  └─────────────┘ └─────────────┘ └─────────────┘        │
└─────────────────────────────────────────────────────────┘
```

### CI/CD Integration

```
Developer Push
      │
      ▼
┌─────────────────┐
│ GitHub Actions  │
│ (self-hosted)   │
└────────┬────────┘
         │
         ▼
┌─────────────────┐     ┌─────────────────┐
│ Tartelet        │────▶│ Tart VM         │
│ (orchestrator)  │     │ (ephemeral)     │
└─────────────────┘     └─────────────────┘
         │
         ▼
    Test Results
```

## Key Design Decisions

### 1. Ephemeral by Default

VMs should be disposable. Clone → Use → Destroy.

Benefits:
- Clean state every time
- No debugging "works on my VM" issues
- Parallel runs trivial (just clone more)
- Storage is the only constraint

### 2. Guest Agent as Primary Interface

All interaction via `tart exec` (guest agent), not SSH.

```bash
# Run command in VM - instant, no auth needed
tart exec vm-name -- xcodebuild build

# No SSH keys, no passwords, no network config
```

Benefits:
- Zero authentication setup
- Instant connection (Unix socket, not network)
- Works immediately after VM boots
- No SSH key management

### 3. Shared Directories for Data Exchange

```bash
tart run --dir=project:/path/to/repo --dir=out:/tmp/output vm-name
# Inside VM: /Volumes/My Shared Files/project/
# Inside VM: /Volumes/My Shared Files/out/
```

Benefits:
- Zero-copy file access
- Bidirectional (read project, write results)
- No SCP/transfer overhead
- Changes visible instantly

### 4. Screenshots via Guest Agent

```bash
# Inside VM via tart exec
tart exec vm -- screencapture -x "/Volumes/My Shared Files/out/screen.png"
# File instantly available on host at /tmp/output/screen.png
```

### 5. Pre-built Images for Speed

Don't install Xcode every time. Use registry images:

```
ghcr.io/cirruslabs/macos-sequoia-xcode:latest
```

Custom images via Packer for specific needs.

## Use Cases

### Apple Platform Development
- Build iOS/macOS/visionOS apps
- Run simulator tests
- UI automation with XCTest
- Screenshot-based visual verification

### Professional App Automation
- Design asset export (Figma, Sketch)
- Audio/video rendering pipelines
- Batch document processing
- Any GUI-based workflow

### Safe Experimentation
- Try new frameworks/tools without host pollution
- Debug risky code in isolation
- Reproduce user-reported issues
- Test destructive operations

### CI/CD Pipeline
- Self-hosted runners with Tartelet
- Ephemeral build/test environments
- Parallel test runs
- Consistent environment across local/CI

## Open Questions

1. **Resource Management**: How to limit concurrent VMs? Memory pressure?
2. **Image Versioning**: How to manage multiple Xcode versions?
3. **Credential Handling**: How to pass secrets into VMs securely?
4. **Session Persistence**: When should VMs survive across sessions?
5. **Network**: How to handle VM networking, proxies, VPNs?

## Success Criteria

1. Agent can spin up VM in < 30 seconds (clone, not create)
2. Agent can run arbitrary commands via guest agent
3. Agent can capture and view screenshots
4. Agent can share files bidirectionally with VM
5. Agent can tear down VM cleanly
6. Multiple agents can run VMs in parallel
7. CI/CD integration works with GitHub Actions
