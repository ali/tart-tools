# Agent Guide for tart-tools

## Project Context

This project enables AI agents to have their own isolated macOS virtual machines via Tart. Instead of running on the host, agents get ephemeral VMs they can use freely - building, testing, experimenting, even breaking things without consequences.

## Current Status

**Phase: Design & Documentation**

We're designing:
1. An MCP server that wraps Tart CLI commands
2. Skills for common VM workflows
3. Integration patterns with existing tools (xcodebuild MCP, etc.)

## Key Concepts

### Tart Basics
```bash
tart clone <image> <name>     # Clone VM from registry
tart run <name>               # Start VM (GUI window)
tart run <name> --no-graphics # Start headless
tart ip <name>                # Get VM IP for SSH
tart stop <name>              # Stop VM
tart delete <name>            # Remove VM
tart set <name> --cpu/--memory/--display  # Configure VM
```

### Pre-built Images
```
ghcr.io/cirruslabs/macos-tahoe-base:latest      # Base Tahoe
ghcr.io/cirruslabs/macos-tahoe-xcode:16.3       # With Xcode
ghcr.io/cirruslabs/macos-sequoia-xcode:16.3     # Sequoia + Xcode
```

### VM Access
- Default credentials: `admin` / `admin`
- SSH: `ssh admin@$(tart ip <vm-name>)`
- Shared directories: `tart run --dir=name:/host/path <vm>` → `/Volumes/My Shared Files/name`

## Design Principles

1. **Ephemeral by default** - VMs are disposable, clone fresh for each task
2. **Headless-first** - Design for `--no-graphics`, GUI is optional
3. **SSH as primary interface** - All work happens via SSH into the VM
4. **Screenshot for visual verification** - Use `screencapture` inside VM
5. **Compose with existing MCPs** - xcodebuild MCP could work inside the VM too

## File Structure

```
tart-tools/
├── README.md           # Project overview
├── CLAUDE.md           # This file
├── docs/
│   ├── vision.md       # Why this exists, big picture
│   ├── mcp-spec.md     # MCP server tool definitions
│   ├── workflows.md    # How agents use this
│   ├── skills.md       # Skill definitions
│   └── setup.md        # Getting Tart running
├── skills/             # Claude Code skills
├── mcp/                # MCP server implementation
└── session.log         # Chat history that led here
```

## Development Guidelines

### When Building the MCP Server
- TypeScript or Swift (your choice based on what fits ecosystem)
- Follow MCP protocol spec exactly
- Each tool should be atomic and composable
- Return structured JSON, not just strings
- Handle VM lifecycle gracefully (cleanup on errors)

### When Writing Skills
- Skills should be high-level workflows, not raw Tart commands
- Assume the MCP server exists and use its tools
- Include setup/teardown in the skill flow
- Document when to use each skill

## Open Questions

1. **MCP location**: Should this be a standalone MCP server, or part of xcodebuild MCP?
2. **Session persistence**: Should VMs persist across Claude sessions, or always ephemeral?
3. **Multi-agent**: How do multiple agents share/coordinate VM resources?
4. **Image management**: How to handle custom images, Packer integration?
5. **Resource limits**: How to prevent runaway VM resource consumption?

## Related Projects

- `xcodebuild-mcp` - Xcode build/test automation (could run inside Tart VMs)
- `apple-docs-mcp` - Apple documentation lookup
- Tartelet - GitHub Actions + Tart integration

## Landing the Plane (Session Completion)

**When ending a work session**, you MUST complete ALL steps below. Work is NOT complete until `git push` succeeds.

**MANDATORY WORKFLOW:**

1. **File issues for remaining work** - Create issues for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **PUSH TO REMOTE** - This is MANDATORY:
   ```bash
   git pull --rebase
   bd sync
   git push
   git status  # MUST show "up to date with origin"
   ```
5. **Clean up** - Clear stashes, prune remote branches
6. **Verify** - All changes committed AND pushed
7. **Hand off** - Provide context for next session

**CRITICAL RULES:**
- Work is NOT complete until `git push` succeeds
- NEVER stop before pushing - that leaves work stranded locally
- NEVER say "ready to push when you are" - YOU must push
- If push fails, resolve and retry until it succeeds
