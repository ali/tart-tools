# Agent Workflows with Tart

## Core Patterns

### Pattern 1: Ephemeral Workspace

The most common pattern - spin up a fresh VM for a task, tear it down when done.

```
┌─────────────────────────────────────────────────────────┐
│  1. Clone fresh VM                                       │
│     tart_clone("ghcr.io/.../macos-tahoe-xcode", "ws-1") │
│                                                          │
│  2. Configure resources                                  │
│     tart_set("ws-1", cpu=4, memory=8192)                │
│                                                          │
│  3. Start with shared directory                          │
│     tart_run("ws-1", sharedDirs=[{project: "/repo"}])   │
│                                                          │
│  4. Do work via SSH                                      │
│     tart_ssh("ws-1", "cd /Volumes/.../project && ...")  │
│                                                          │
│  5. Capture results                                      │
│     tart_screenshot("ws-1", "./result.png")             │
│     tart_scp("ws-1", "vm:/path/output", "./output")     │
│                                                          │
│  6. Cleanup                                              │
│     tart_cleanup("ws-1")                                │
└─────────────────────────────────────────────────────────┘
```

### Pattern 2: Build & Test Isolation

Run builds and tests in VM to avoid host pollution.

```
Agent receives: "Build and test the iOS app"

1. tart_workspace(image="macos-tahoe-xcode:16.3", projectDir="~/MyApp")
   → Returns: {name: "ws-123", ip: "192.168.64.5", projectPath: "/Volumes/..."}

2. tart_ssh("ws-123", """
   cd /Volumes/My\ Shared\ Files/project
   xcodebuild build -scheme MyApp -destination 'platform=iOS Simulator,name=iPhone 16'
   """)

3. tart_ssh("ws-123", """
   xcodebuild test -scheme MyApp -destination 'platform=iOS Simulator,name=iPhone 16'
   """)

4. tart_screenshot("ws-123", "./test-results.png")

5. tart_cleanup("ws-123")
```

### Pattern 3: Visual Verification

Use screenshots to verify UI state.

```
Agent receives: "Check if the login screen looks correct"

1. tart_workspace(projectDir="~/MyApp")

2. tart_ssh("ws", """
   cd /Volumes/.../project
   xcodebuild build -scheme MyApp
   xcrun simctl boot "iPhone 16 Pro"
   xcrun simctl install booted ./build/MyApp.app
   xcrun simctl launch booted com.example.MyApp
   sleep 3
   xcrun simctl io booted screenshot /tmp/login.png
   """)

3. tart_scp("ws", "vm:/tmp/login.png", "./login-screenshot.png")

4. # Agent views screenshot, analyzes UI
   Read("./login-screenshot.png")

5. tart_cleanup("ws")
```

### Pattern 4: Parallel Test Execution

Multiple VMs for parallel workloads.

```
Agent receives: "Run tests on iOS, macOS, and visionOS"

# Start 3 VMs in parallel
1. tart_workspace(name="ios-tests", projectDir="~/MyApp")
   tart_workspace(name="macos-tests", projectDir="~/MyApp")
   tart_workspace(name="vision-tests", projectDir="~/MyApp")

# Run tests in parallel
2. tart_ssh("ios-tests", "xcodebuild test -destination 'iOS Simulator'")
   tart_ssh("macos-tests", "xcodebuild test -destination 'macOS'")
   tart_ssh("vision-tests", "xcodebuild test -destination 'visionOS Simulator'")

# Collect results
3. tart_scp("ios-tests", "vm:results.xcresult", "./ios-results.xcresult")
   tart_scp("macos-tests", "vm:results.xcresult", "./macos-results.xcresult")
   tart_scp("vision-tests", "vm:results.xcresult", "./vision-results.xcresult")

# Cleanup all
4. tart_cleanup("ios-tests")
   tart_cleanup("macos-tests")
   tart_cleanup("vision-tests")
```

### Pattern 5: Safe Experimentation

Try risky operations without fear.

```
Agent receives: "Try upgrading to the new Swift version and see what breaks"

1. tart_workspace(name="experiment")

2. tart_ssh("experiment", """
   # Install Swift 6.2 toolchain
   # Modify Package.swift
   # Try building
   swift build 2>&1 | tee /tmp/build-output.txt
   """)

3. tart_scp("experiment", "vm:/tmp/build-output.txt", "./swift6-migration.txt")

4. # Analyze results, report to user
   # VM contains all the experimental changes
   # User's actual project is untouched

5. tart_cleanup("experiment")  # All changes discarded
```

### Pattern 6: GUI App Automation

Automate macOS applications via AppleScript.

```
Agent receives: "Export all artboards from the Sketch file"

1. tart_workspace(name="design-export")

2. tart_scp("design-export", "./design.sketch", "vm:/tmp/design.sketch")

3. tart_ssh("design-export", """
   osascript <<'EOF'
   tell application "Sketch"
     open "/tmp/design.sketch"
     export document 1 to "/tmp/exports" as "PNG"
   end tell
   EOF
   """)

4. tart_scp("design-export", "vm:/tmp/exports/*", "./exports/")

5. tart_cleanup("design-export")
```

## Integration with xcodebuild MCP

The existing xcodebuild MCP could run inside a Tart VM:

```
┌─────────────────────────────────────────────────────────┐
│  Host: Claude Code                                       │
│                                                          │
│  1. tart_workspace() → Start VM                         │
│                                                          │
│  2. Inside VM, xcodebuild MCP tools work:               │
│     - build_sim                                          │
│     - test_sim                                           │
│     - describe_ui                                        │
│     - screenshot                                         │
│     - tap, swipe, type_text                             │
│                                                          │
│  3. tart_cleanup() → Tear down VM                       │
└─────────────────────────────────────────────────────────┘
```

This gives you isolated Xcode environments with full UI automation.

## Session Lifecycle

### Short-lived (Default)

```
Task Start → Clone VM → Work → Cleanup → Task End
```

Best for:
- CI/CD jobs
- One-off experiments
- Test runs

### Medium-lived

```
Session Start → Clone VM → Multiple Tasks → Session End → Cleanup
```

Best for:
- Development sessions
- Iterative work
- Debugging

### Long-lived

```
Create VM → Configure → Save as Image → Reuse
```

Best for:
- Custom toolchain setups
- Specific project environments
- Shared team images

## Error Recovery

### VM Won't Start

```
1. Check if VM exists: tart_list()
2. Check if already running: tart_get(name)
3. Try stopping first: tart_stop(name)
4. Delete and re-clone if corrupted: tart_delete(name), tart_clone(...)
```

### SSH Connection Failed

```
1. Verify VM is running: tart_list()
2. Get fresh IP: tart_ip(name)
3. Wait for boot: sleep, retry
4. Check VM logs for issues
```

### Out of Resources

```
1. List running VMs: tart_list()
2. Stop unused VMs: tart_stop(unused)
3. Delete old VMs: tart_delete(old)
4. Reduce resource allocation: tart_set(name, cpu=2, memory=4096)
```

## Best Practices

1. **Always cleanup** - Use try/finally patterns to ensure VMs are deleted
2. **Use shared directories** - Faster than SCP for large projects
3. **Minimize VM size** - Only install what's needed in custom images
4. **Parallelize wisely** - Each VM needs ~8GB RAM minimum
5. **Cache base images** - Pull once, clone many times
6. **Name VMs descriptively** - Include task/timestamp for debugging
