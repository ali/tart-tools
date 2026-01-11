# Agent Workflows with Tart

## Core Patterns

### Pattern 1: Ephemeral Workspace

The most common pattern — spin up a fresh VM for a task, tear it down when done.

```
┌─────────────────────────────────────────────────────────────────┐
│  1. Create workspace (clone + configure + start + wait ready)   │
│     tart_workspace(projectDir: "~/MyApp")                       │
│     → {name: "ws-123", projectPath: "/Volumes/.../project"}     │
│                                                                 │
│  2. Run commands via guest agent                                │
│     tart_exec("ws-123", "cd /Volumes/.../project && make")      │
│                                                                 │
│  3. Capture results                                             │
│     tart_screenshot("ws-123")                                   │
│     tart_read_file("ws-123", "/tmp/build.log")                  │
│                                                                 │
│  4. Cleanup                                                     │
│     tart_cleanup("ws-123")                                      │
└─────────────────────────────────────────────────────────────────┘
```

### Pattern 2: Build & Test Isolation

Run builds and tests in VM to avoid host pollution.

```
Agent receives: "Build and test the iOS app"

1. tart_workspace(image: "macos-sequoia-xcode:latest", projectDir: "~/MyApp")
   → {name: "ws-123", projectPath: "/Volumes/My Shared Files/project"}

2. tart_exec("ws-123", """
   cd "/Volumes/My Shared Files/project"
   xcodebuild build -scheme MyApp -destination 'platform=iOS Simulator,name=iPhone 16'
   """)

3. tart_exec("ws-123", """
   xcodebuild test -scheme MyApp -destination 'platform=iOS Simulator,name=iPhone 16'
   """)

4. tart_screenshot("ws-123")
   → {path: "/tmp/tart-out/ws-123/screenshot.png", base64: "..."}

5. tart_cleanup("ws-123")
```

### Pattern 3: Visual Verification

Use screenshots to verify UI state.

```
Agent receives: "Check if the login screen looks correct"

1. tart_workspace(projectDir: "~/MyApp")

2. tart_exec_script("ws", """
   cd "/Volumes/My Shared Files/project"
   xcodebuild build -scheme MyApp -destination 'platform=iOS Simulator,name=iPhone 16 Pro'
   xcrun simctl boot "iPhone 16 Pro"
   xcrun simctl install booted ./build/MyApp.app
   xcrun simctl launch booted com.example.MyApp
   sleep 3
   xcrun simctl io booted screenshot /tmp/login.png
   """)

3. tart_read_file("ws", "/tmp/login.png", encoding: "base64")
   → Agent views screenshot, analyzes UI

4. tart_cleanup("ws")
```

### Pattern 4: Parallel Test Runs

Multiple VMs for parallel workloads.

```
Agent receives: "Run tests on iOS, macOS, and visionOS"

# Start 3 workspaces in parallel
1. tart_workspace(name: "ios-tests", projectDir: "~/MyApp")
   tart_workspace(name: "macos-tests", projectDir: "~/MyApp")
   tart_workspace(name: "vision-tests", projectDir: "~/MyApp")

# Run tests in parallel
2. tart_exec("ios-tests", "xcodebuild test -destination 'iOS Simulator'")
   tart_exec("macos-tests", "xcodebuild test -destination 'macOS'")
   tart_exec("vision-tests", "xcodebuild test -destination 'visionOS Simulator'")

# Collect results (files already in shared dir, or copy out)
3. tart_read_file("ios-tests", "~/Library/...xcresult")
   tart_read_file("macos-tests", "~/Library/...xcresult")
   tart_read_file("vision-tests", "~/Library/...xcresult")

# Cleanup all
4. tart_cleanup("ios-tests")
   tart_cleanup("macos-tests")
   tart_cleanup("vision-tests")
```

### Pattern 5: Safe Experimentation

Try risky operations without fear.

```
Agent receives: "Try upgrading to the new Swift version and see what breaks"

1. tart_workspace(name: "experiment", projectDir: "~/MyApp")

2. tart_exec_script("experiment", """
   # Install Swift 6.2 toolchain
   # Modify Package.swift
   cd "/Volumes/My Shared Files/project"
   swift build 2>&1 | tee /tmp/build-output.txt
   """)

3. tart_read_file("experiment", "/tmp/build-output.txt")
   → Analyze results, report to user
   → VM contains all the experimental changes
   → User's actual project is untouched

4. tart_cleanup("experiment")  # All changes discarded
```

### Pattern 6: GUI App Automation

Automate macOS applications via AppleScript.

```
Agent receives: "Export all artboards from the Sketch file"

1. tart_workspace(name: "design-export")

2. tart_write_file("design-export", "/tmp/design.sketch", content: <base64>, encoding: "base64")

3. tart_exec_script("design-export", """
   osascript <<'EOF'
   tell application "Sketch"
     open "/tmp/design.sketch"
     export document 1 to "/Volumes/My Shared Files/out/exports" as "PNG"
   end tell
   EOF
   """)

4. # Files are now at /tmp/tart-out/design-export/exports/ on host
   # Agent reads them directly

5. tart_cleanup("design-export")
```

---

## Integration with xcodebuild MCP

The existing xcodebuild MCP could run inside a Tart VM:

```
┌─────────────────────────────────────────────────────────────────┐
│  Host: Claude Code                                               │
│                                                                  │
│  1. tart_workspace() → Start VM                                  │
│                                                                  │
│  2. Inside VM, xcodebuild MCP tools work:                        │
│     - build_sim                                                  │
│     - test_sim                                                   │
│     - describe_ui                                                │
│     - screenshot                                                 │
│     - tap, swipe, type_text                                      │
│                                                                  │
│  3. tart_cleanup() → Tear down VM                                │
└─────────────────────────────────────────────────────────────────┘
```

This gives you isolated Xcode environments with full UI automation.

---

## Session Lifecycle

### Short-lived (Default)

```
Task Start → tart_workspace → Work → tart_cleanup → Task End
```

Best for:
- CI/CD jobs
- One-off experiments
- Test runs

### Medium-lived

```
Session Start → tart_workspace → Multiple Tasks → Session End → tart_cleanup
```

Best for:
- Development sessions
- Iterative work
- Debugging

### Long-lived

```
Create VM → Configure → tart push (save to registry) → Reuse
```

Best for:
- Custom toolchain setups
- Specific project environments
- Shared team images

---

## Error Recovery

### VM Won't Start

```
1. Check if VM exists: tart_list()
2. Check if already running: tart_get(name)
3. Try stopping first: tart_stop(name)
4. Delete and re-clone if corrupted: tart_cleanup(name), tart_workspace(...)
```

### Guest Agent Not Responding

```
1. Verify VM is running: tart_list()
2. Wait longer: tart_wait_ready(name, timeoutSeconds: 180)
3. Check if using vanilla image (no guest agent)
4. Restart VM: tart_stop + tart_run
```

### Out of Resources

```
1. List running VMs: tart_list()
2. Cleanup unused VMs: tart_cleanup(old)
3. Reduce resource allocation: tart_set(name, cpu: 2, memory: 4096)
```

---

## Best Practices

1. **Always cleanup** — Use tart_cleanup in finally/defer patterns
2. **Use shared directories** — Project files via `--dir`, instant access
3. **Minimize VM size** — Only install what's needed in custom images
4. **Parallelize wisely** — Each VM needs ~8GB RAM minimum
5. **Cache base images** — Pull once, clone many times
6. **Name VMs descriptively** — Include task/timestamp for debugging
7. **Use tart_exec_script** — For multiline commands, avoids quote escaping
8. **Set TTL** — Auto-cleanup prevents orphaned VMs
