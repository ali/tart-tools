# tart-tools Roadmap

## Phase 1: Foundation

- [ ] **Install Tart locally** and verify it works
- [ ] **Pull base images** - macos-tahoe-xcode, macos-sequoia-xcode
- [ ] **Test basic workflow** - clone, run, SSH, stop, delete
- [ ] **Document gotchas** - anything that doesn't work as expected

## Phase 2: MCP Server

- [ ] **Choose implementation language** - TypeScript vs Swift
- [ ] **Scaffold MCP server** - basic structure, tool registration
- [ ] **Implement core tools:**
  - [ ] `tart_list` - List VMs
  - [ ] `tart_clone` - Clone from registry/local
  - [ ] `tart_run` - Start VM (headless)
  - [ ] `tart_stop` - Stop VM
  - [ ] `tart_delete` - Delete VM
  - [ ] `tart_ip` - Get VM IP
  - [ ] `tart_ssh` - Execute command via SSH
  - [ ] `tart_scp` - Copy files
  - [ ] `tart_screenshot` - Capture screen
- [ ] **Add compound tools:**
  - [ ] `tart_workspace` - Full workspace setup
  - [ ] `tart_cleanup` - Stop + delete
- [ ] **Error handling** - Structured errors, recovery suggestions
- [ ] **Test with Claude Code** - Verify tools work end-to-end

## Phase 3: Skills

- [ ] **`/vm-workspace`** - Bootstrap workspace
- [ ] **`/vm-cleanup`** - Tear down workspace
- [ ] **`/vm-list`** - Show VMs
- [ ] **`/vm-ssh`** - SSH connection helper
- [ ] **`/vm-screenshot`** - Visual verification
- [ ] **`/vm-build`** - Build in VM
- [ ] **`/vm-test`** - Test in VM

## Phase 4: Integration

- [ ] **xcodebuild MCP inside VM** - Can we run xcodebuild MCP tools via SSH?
- [ ] **Parallel execution** - Multiple VMs for multi-platform testing
- [ ] **CI/CD integration** - GitHub Actions with Tartelet
- [ ] **Custom images** - Packer templates for project-specific VMs

## Phase 5: Advanced

- [ ] **Session persistence** - Optional long-lived VMs
- [ ] **Image caching** - Pre-pull images, version management
- [ ] **Resource management** - Limit concurrent VMs, memory pressure handling
- [ ] **Credential injection** - Secure secrets into VMs
- [ ] **Network configuration** - Proxy, VPN support

## Open Questions

1. **MCP or Claude Code skill?**
   - MCP = any MCP client can use it
   - Skill = Claude Code specific but simpler

2. **Standalone or extend xcodebuild MCP?**
   - Standalone = cleaner separation
   - Extend = tighter integration, one less MCP to configure

3. **State management?**
   - Where to track active VMs?
   - How to handle orphaned VMs?
   - Cleanup on session end?

4. **Image strategy?**
   - Always use latest?
   - Pin specific versions?
   - Custom image registry?

## Notes

- Tart requires Apple Silicon
- VMs need ~8GB RAM minimum for Xcode
- ~40GB disk per VM image
- SSH default: admin/admin
- Headless VMs still have display buffer (screenshots work)
