# The Ultimate Guide to Vibe Coding Native Apple Apps

This document captures the broader context from which tart-tools emerged.

## The Original Question

> "If there was an 'ultimate guide to vibe coding native Mac/iOS/iPad/VisionPro apps', what would that look like?"

## The Full Ecosystem

### MCP Servers

| Server | Purpose | Status |
|--------|---------|--------|
| `xcodebuild` | Build, test, UI automation, screenshots | ✅ Exists |
| `apple-docs` | Documentation, WWDC, sample code | ✅ Exists |
| `tart` | macOS VM management | 🚧 This project |
| `swift-package-index` | Package discovery | 💭 Idea |
| `testflight` | Build uploads, tester management | 💭 Idea |
| `app-store-connect` | Metadata, releases | 💭 Idea |
| `instruments` | Performance profiling | 💭 Idea |

### Specialized Subagents

| Agent | Purpose | Model |
|-------|---------|-------|
| `swift-architect` | API design, protocols, modules | opus |
| `swiftui-designer` | View composition, animation | sonnet |
| `swift-concurrency` | Actor isolation, sendability | opus |
| `performance-analyst` | Instruments analysis | sonnet |
| `hig-reviewer` | Human Interface Guidelines | sonnet |
| `app-review-prep` | Predict rejection reasons | opus |
| `accessibility-auditor` | VoiceOver, Dynamic Type | sonnet |

### Skills Library

**Development:**
- `/scaffold-feature` - Generate feature folder structure
- `/add-model` - SwiftData model with migrations
- `/add-intent` - App Intents for Shortcuts/Siri
- `/add-widget` - Widget extension scaffold
- `/add-watch` - watchOS companion app

**Debug:**
- `/diagnose-crash` - Crash log analysis
- `/profile-memory` - Memory graph analysis
- `/audit-concurrency` - Find data races

**Release:**
- `/prepare-release` - Version bump, changelog
- `/submit-review` - Pre-flight checks
- `/hotfix` - Cherry-pick workflow

**VM (this project):**
- `/vm-workspace` - Bootstrap dev environment
- `/vm-test` - Isolated test execution
- `/vm-build` - Isolated builds
- `/vm-screenshot` - Visual verification

### Tooling Stack

```yaml
swift: 6.2+
xcode: 16.3+

quality:
  - swiftlint      # Style enforcement
  - swiftformat    # Auto-formatting
  - periphery      # Dead code detection

testing:
  - swift-testing  # Modern test framework
  - xcresultparser # Parse test results

ci:
  - tart           # macOS VMs
  - tartelet       # GitHub Actions integration
  - packer         # Image automation
```

### Git Hooks

```bash
pre-commit:
  - swiftlint --strict
  - swiftformat --lint
  - secret detection
  - force unwrap check

pre-push:
  - make test
  - make build
  - periphery scan
```

### CI/CD

```yaml
# GitHub Actions with self-hosted runners
strategy:
  matrix:
    destination:
      - "iOS Simulator"
      - "macOS"
      - "visionOS Simulator"

# Powered by Tartelet + Tart VMs
```

## The Key Insight: Agents Need Macs

The discussion led to a realization:

> "wait does this also mean i can give you your own mac"

Yes. Instead of:
- Sandboxed commands on host
- Risk of affecting user environment
- CLI-only interaction

Agents get:
- Ephemeral macOS VMs
- Full isolation
- Visual workspace (screenshots, UI automation)
- Pro app access (Figma, Sketch, Logic, etc.)

### Why macOS VMs > Linux VMs

| Dimension | Linux VM | macOS VM |
|-----------|----------|----------|
| Primary mode | CLI-first | GUI-first |
| Screenshots | Terminal text | Rich desktop |
| UI automation | Fragmented | Unified Accessibility API |
| Pro apps | FOSS tools | Creative suite |
| Consistency | 1000 distros | One macOS |

**For a multimodal AI that can see, a macOS VM is a fundamentally different capability than a headless Linux box.**

## Project Scope

This project (tart-tools) focuses specifically on:

1. **MCP Server** - Wrap Tart CLI for Claude tool use
2. **Skills** - High-level workflows for common tasks
3. **Documentation** - Setup, patterns, best practices

It's one component of the larger "ultimate guide" vision, but a foundational one - it enables agents to work in isolated macOS environments.

## Resources

### Tart
- [tart.run](https://tart.run) - Official site
- [GitHub](https://github.com/cirruslabs/tart) - Source code
- [Packer Plugin](https://developer.hashicorp.com/packer/integrations/cirruslabs/tart) - Image automation

### Cirrus Labs Images
- [macos-image-templates](https://github.com/cirruslabs/macos-image-templates) - Image definitions
- [ghcr.io/cirruslabs](https://github.com/orgs/cirruslabs/packages) - Pre-built images

### Integration
- [Tartelet](https://github.com/shapehq/tartelet) - GitHub Actions on Tart
- [Cirrus Runners](https://cirrus-runners.app) - Managed solution

### Tutorials
- [OSXDaily: macOS Tahoe VM](https://osxdaily.com/2025/10/06/create-a-macos-tahoe-vm-with-tart/)
- [grumpygus: Tart + Packer](https://grumpygus.uk/using-tart-and-packer-to-deploy-macos-26-tahoe-to-a-virtual-machine/)
