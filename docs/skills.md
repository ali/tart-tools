# Tart Skills for Claude Code

Skills that wrap Tart operations into high-level workflows.

## Skill: `/vm-workspace`

Bootstrap an ephemeral development workspace.

### Description
Creates a fresh macOS VM, mounts your project, and provides SSH access. The VM is destroyed when the session ends or when explicitly cleaned up.

### Usage
```
/vm-workspace [project-path] [--image <image>] [--keep]
```

### Workflow
```
1. Generate unique workspace name (ws-{timestamp})
2. Clone from base image
3. Configure resources (4 CPU, 8GB RAM, 1920x1080)
4. Start headless with project directory mounted
5. Wait for SSH availability
6. Return connection info

Output:
  Workspace: ws-1736612345
  SSH: ssh admin@192.168.64.5
  Project: /Volumes/My Shared Files/project

  Run `/vm-cleanup ws-1736612345` when done.
```

### Flags
- `--image <image>` - Base image (default: macos-tahoe-xcode:latest)
- `--keep` - Don't auto-cleanup on session end

---

## Skill: `/vm-cleanup`

Tear down a workspace VM.

### Usage
```
/vm-cleanup <workspace-name>
/vm-cleanup --all  # Cleanup all ws-* VMs
```

### Workflow
```
1. Stop VM if running
2. Delete VM
3. Confirm cleanup
```

---

## Skill: `/vm-build`

Build project in isolated VM.

### Usage
```
/vm-build [--scheme <scheme>] [--destination <dest>]
```

### Workflow
```
1. Create workspace VM with project mounted
2. SSH in and run xcodebuild
3. Capture build output
4. Report success/failure
5. Cleanup VM (unless --keep)
```

---

## Skill: `/vm-test`

Run tests in isolated VM.

### Usage
```
/vm-test [--scheme <scheme>] [--platform ios|macos|visionos]
```

### Workflow
```
1. Create workspace VM
2. Build project
3. Run tests with appropriate destination
4. Capture test results
5. Screenshot final state (for UI tests)
6. Report results
7. Cleanup VM
```

---

## Skill: `/vm-screenshot`

Capture screenshot from VM.

### Usage
```
/vm-screenshot <vm-name> [output-path]
```

### Workflow
```
1. SSH into VM
2. Run screencapture
3. SCP image to host
4. Display in conversation
```

---

## Skill: `/vm-list`

Show all Tart VMs.

### Usage
```
/vm-list [--running] [--stopped]
```

### Output
```
Running:
  ws-1736612345  4 CPU, 8GB RAM  192.168.64.5
  dev-test       4 CPU, 8GB RAM  192.168.64.6

Stopped:
  dev-base       4 CPU, 8GB RAM
  custom-xcode   4 CPU, 16GB RAM

Total: 4 VMs, 2 running
Disk usage: 180GB
```

---

## Skill: `/vm-ssh`

Interactive SSH session hint.

### Usage
```
/vm-ssh <vm-name>
```

### Output
```
To SSH into 'ws-1736612345':

  ssh admin@192.168.64.5
  Password: admin

Or run commands directly:
  ssh admin@192.168.64.5 "your command here"
```

---

## Skill: `/vm-parallel-test`

Run tests across multiple platforms in parallel.

### Usage
```
/vm-parallel-test --platforms ios,macos,visionos
```

### Workflow
```
1. Create N workspace VMs (one per platform)
2. Start all VMs in parallel
3. Run tests in parallel across all VMs
4. Collect results from all VMs
5. Aggregate and report
6. Cleanup all VMs
```

---

## Implementation Notes

### Skill File Structure

```
skills/
├── vm-workspace/
│   └── SKILL.md
├── vm-cleanup/
│   └── SKILL.md
├── vm-build/
│   └── SKILL.md
├── vm-test/
│   └── SKILL.md
└── ...
```

### Each SKILL.md Contains

```markdown
---
description: Short description for skill discovery
tools: [tart_clone, tart_run, tart_ssh, ...]
---

# Skill Name

[Full instructions for Claude to follow]
[Step-by-step workflow]
[Error handling]
[Examples]
```

### Integration with MCP

Skills should use MCP tools when available:

```
If tart-mcp is available:
  Use: tart_workspace, tart_ssh, tart_cleanup
Else:
  Fall back to: Bash with tart CLI commands
```

### Session State

Skills should track active VMs:

```yaml
# .claude/tart-state.yaml
active_workspaces:
  - name: ws-1736612345
    created: 2024-01-11T10:30:00Z
    project: /Users/ali/MyApp
    ip: 192.168.64.5
```

This enables:
- Auto-cleanup on session end
- `/vm-list` without calling tart
- Resume workspace between tasks

---

## Future Skills

### `/vm-profile`
Run Instruments profiling in VM, return analysis.

### `/vm-export`
Export design assets using Sketch/Figma in VM.

### `/vm-record`
Screen record a workflow, return video.

### `/vm-demo`
Build and run app, capture demo video.

### `/vm-deploy`
Build, sign, and upload to TestFlight.
