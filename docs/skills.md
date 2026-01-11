# Tart Skills for Claude Code

Skills that wrap Tart MCP operations into high-level workflows.

## Skill: `/vm`

Umbrella skill for VM operations. Asks what you want to do.

### Usage
```
/vm
/vm status
/vm cleanup
```

### Workflow
```
1. If no args: Ask user what they want to do
   - Create workspace
   - List VMs
   - Cleanup all
   - Screenshot

2. If "status": Show all VMs and their state

3. If "cleanup": Cleanup all workspace VMs (ws-*)
```

---

## Skill: `/vm-workspace`

Bootstrap an ephemeral development workspace.

### Description
Creates a fresh macOS VM, mounts your project, and waits until ready. The VM is destroyed when the session ends or when explicitly cleaned up.

### Usage
```
/vm-workspace [project-path] [--image <image>] [--keep]
```

### Workflow
```
1. Call tart_workspace with:
   - projectDir: provided path or current directory
   - image: provided or default (macos-sequoia-xcode:latest)
   - ttlSeconds: 3600 (or 0 if --keep)

2. Return connection info:
   Workspace: ws-1736612345
   Project:   /Volumes/My Shared Files/project
   Output:    /tmp/tart-out/ws-1736612345

   Run `/vm-cleanup ws-1736612345` when done.
```

### Flags
- `--image <image>` — Base image (default: macos-sequoia-xcode:latest)
- `--keep` — Don't auto-cleanup via TTL

---

## Skill: `/vm-cleanup`

Tear down workspace VM(s).

### Usage
```
/vm-cleanup <workspace-name>
/vm-cleanup --all  # Cleanup all ws-* VMs
```

### Workflow
```
1. If --all: List VMs, filter ws-*, cleanup each
2. Else: Call tart_cleanup(name)
3. Report what was cleaned up
```

---

## Skill: `/vm-build`

Build project in isolated VM.

### Usage
```
/vm-build [--scheme <scheme>] [--destination <dest>] [--keep]
```

### Workflow
```
1. Create workspace VM with project mounted
2. Run xcodebuild via guest agent:
   xcodebuild build -scheme <scheme> -destination <dest>
3. Capture build output
4. Report success/failure with key errors
5. Cleanup VM (unless --keep)
```

---

## Skill: `/vm-test`

Run tests in isolated VM.

### Usage
```
/vm-test [--scheme <scheme>] [--platform ios|macos|visionos] [--keep]
```

### Workflow
```
1. Create workspace VM
2. Build project
3. Run tests with appropriate destination:
   - ios: 'platform=iOS Simulator,name=iPhone 16'
   - macos: 'platform=macOS'
   - visionos: 'platform=visionOS Simulator,name=Apple Vision Pro'
4. Capture test results
5. Take screenshot of final state
6. Report results (pass/fail counts, failures)
7. Cleanup VM (unless --keep)
```

---

## Skill: `/vm-screenshot`

Capture screenshot from VM.

### Usage
```
/vm-screenshot <vm-name>
```

### Workflow
```
1. Call tart_screenshot(name)
2. Display image inline (base64)
3. Report path for reference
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
  ws-1736612345  4 CPU, 8GB RAM
  dev-test       4 CPU, 8GB RAM

Stopped:
  dev-base       4 CPU, 8GB RAM
  custom-xcode   4 CPU, 16GB RAM

Total: 4 VMs, 2 running
```

---

## Skill: `/vm-run`

Run a command in an existing VM.

### Usage
```
/vm-run <vm-name> <command>
/vm-run ws-123 "ls -la"
```

### Workflow
```
1. Check VM is running
2. Run command via guest agent
3. Return stdout/stderr and exit code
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
2. Run tests in parallel across all VMs
3. Collect results from all VMs
4. Aggregate and report:
   - Per-platform pass/fail
   - Overall summary
   - Screenshots from each
5. Cleanup all VMs
```

---

## Implementation Notes

### Skill File Structure

```
skills/
├── vm/
│   └── SKILL.md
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
tools: [tart_workspace, tart_screenshot, tart_cleanup, ...]
---

# Skill Name

[Full instructions for Claude to follow]
[Step-by-step workflow]
[Error handling]
[Examples]
```

### MCP Integration

Skills use MCP tools directly:

```
1. Check tart-mcp is available
2. Use: tart_workspace, tart_screenshot, tart_cleanup, etc.
3. All operations go through MCP — no direct CLI calls
```

### Session State

Skills can track active VMs via MCP state:

```yaml
# Tracked by MCP server in ~/.tart-mcp/state.json
# Skills query via tart_list and filter by labels/ownerId
```

This enables:
- Auto-cleanup on session end (TTL)
- `/vm-list` shows current session's VMs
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

### `/vm-bench`
Run performance benchmarks in isolated environment.
