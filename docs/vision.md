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
│  │ - SSH in     │    │  - Xcode, simulators         │   │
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
4. SSH into VM
5. Execute work (build, test, screenshot, etc.)
6. Copy results out
7. Destroy VM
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
- Parallel execution trivial (just clone more)
- Storage is the only constraint

### 2. SSH as Primary Interface

All interaction via SSH, not VM console.

Benefits:
- Headless operation
- Scriptable
- Composable with existing tools
- No GUI dependency for basic ops

### 3. Screenshots for Visual Verification

Use `screencapture` inside VM, transfer out.

```bash
ssh admin@vm "screencapture -x /tmp/screen.png"
scp admin@vm:/tmp/screen.png ./screenshot.png
```

### 4. Shared Directories for Data Exchange

```bash
tart run --dir=project:/path/to/repo vm-name
# Inside VM: /Volumes/My Shared Files/project/
```

### 5. Pre-built Images for Speed

Don't install Xcode every time. Use registry images:

```
ghcr.io/cirruslabs/macos-tahoe-xcode:16.3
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
- Parallel test execution
- Consistent environment across local/CI

## Open Questions

1. **Resource Management**: How to limit concurrent VMs? Memory pressure?
2. **Image Versioning**: How to manage multiple Xcode versions?
3. **Credential Handling**: How to pass secrets into VMs securely?
4. **Session Persistence**: When should VMs survive across sessions?
5. **Network**: How to handle VM networking, proxies, VPNs?

## Success Criteria

1. Agent can spin up VM in < 30 seconds (clone, not create)
2. Agent can execute arbitrary commands via SSH
3. Agent can capture and view screenshots
4. Agent can share files bidirectionally with VM
5. Agent can tear down VM cleanly
6. Multiple agents can run VMs in parallel
7. CI/CD integration works with GitHub Actions
