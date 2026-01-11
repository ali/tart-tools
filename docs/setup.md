# Tart Setup Guide

## Prerequisites

- Apple Silicon Mac (M1/M2/M3/M4)
- macOS 13.0 (Ventura) or later
- At least 40GB free disk space per VM
- Homebrew installed

## Installation

### 1. Install Tart

```bash
brew install cirruslabs/cli/tart
```

Verify:
```bash
tart --version
```

### 2. Pull a Base Image

For development with Xcode:
```bash
tart clone ghcr.io/cirruslabs/macos-tahoe-xcode:latest dev-base
```

Available images:
| Image | Size | Contents |
|-------|------|----------|
| `macos-tahoe-base` | ~25GB | Base Tahoe, no Xcode |
| `macos-tahoe-xcode:16.3` | ~40GB | Tahoe + Xcode 16.3 |
| `macos-sequoia-xcode:16.3` | ~40GB | Sequoia + Xcode 16.3 |
| `macos-tahoe-vanilla:26.0` | ~20GB | Minimal Tahoe |

Registry: `ghcr.io/cirruslabs/`

### 3. Configure VM for Automation

```bash
# Set resources
tart set dev-base --cpu 4
tart set dev-base --memory 8192
tart set dev-base --display 1920x1080

# View config
tart get dev-base
```

### 4. First Boot

```bash
tart run dev-base
```

Login with:
- **Username:** `admin`
- **Password:** `admin`

### 5. Configure macOS for Automation

Inside the VM:

```bash
# Disable screen saver
sudo defaults write com.apple.screensaver idleTime 0

# Enable SSH
sudo systemsetup -setremotelogin on

# Enable auto-login (optional)
# System Settings → Users & Groups → Login Options → Automatic login
```

### 6. Test SSH Access

From host:
```bash
# Get VM IP
tart ip dev-base

# SSH in
ssh admin@$(tart ip dev-base)
# Password: admin
```

### 7. Headless Operation

Stop the GUI VM and restart headless:
```bash
tart stop dev-base
tart run dev-base --no-graphics &

# SSH still works
ssh admin@$(tart ip dev-base)
```

## Shared Directories

Mount host directories into VM:

```bash
tart run dev-base --dir=project:~/Developer/MyApp
```

Inside VM, access at:
```
/Volumes/My Shared Files/project/
```

## Screenshots in Headless Mode

Even headless, VMs have a display buffer:

```bash
# SSH in and capture
ssh admin@$(tart ip dev-base) "screencapture -x /tmp/screen.png"

# Copy to host
scp admin@$(tart ip dev-base):/tmp/screen.png ./screenshot.png
```

## Creating Custom Images

### Option 1: Manual Customization

```bash
# Clone base
tart clone ghcr.io/cirruslabs/macos-tahoe-xcode:latest my-custom

# Run and customize (install tools, configure, etc.)
tart run my-custom

# After customization, clone for reuse
tart clone my-custom my-custom-v2
```

### Option 2: Packer Automation

Install Packer:
```bash
brew tap hashicorp/tap
brew install hashicorp/tap/packer
```

Create `image.pkr.hcl`:
```hcl
packer {
  required_plugins {
    tart = {
      version = ">= 1.12.0"
      source  = "github.com/cirruslabs/tart"
    }
  }
}

source "tart-cli" "base" {
  vm_base_name = "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
  vm_name      = "my-automated-image"
  cpu_count    = 4
  memory_gb    = 8
  disk_size_gb = 80
  ssh_password = "admin"
  ssh_username = "admin"
}

build {
  sources = ["source.tart-cli.base"]

  provisioner "shell" {
    inline = [
      "brew install swiftlint",
      "brew install periphery",
      # Add more setup here
    ]
  }
}
```

Build:
```bash
packer init image.pkr.hcl
packer build image.pkr.hcl
```

## Resource Guidelines

| Use Case | CPU | Memory | Disk |
|----------|-----|--------|------|
| Basic macOS | 2 | 4GB | 40GB |
| Xcode builds | 4 | 8GB | 80GB |
| iOS Simulator | 4 | 8GB | 80GB |
| visionOS Simulator | 4 | 16GB | 100GB |
| Parallel testing | 2-4 | 8GB | 60GB each |

**Host requirements:**
- Each VM needs dedicated RAM (not shared)
- CPU cores are shared but limit concurrent VMs
- SSDs strongly recommended for disk performance

## Troubleshooting

### "Virtualization not supported"
- Ensure you're on Apple Silicon
- Check System Settings → General → About → Chip

### VM won't boot
```bash
tart delete broken-vm
tart clone ghcr.io/.../image new-vm
```

### SSH connection refused
```bash
# Wait for full boot
sleep 30
ssh admin@$(tart ip vm-name)

# Or check if SSH enabled
tart run vm-name  # GUI mode
# Enable Remote Login in System Settings
```

### Out of disk space
```bash
# List VMs
tart list

# Delete unused
tart delete old-vm-1 old-vm-2

# Check disk usage
du -sh ~/.tart/vms/*
```

### Slow performance
- Reduce concurrent VMs
- Increase memory allocation
- Use SSD storage
- Close host applications

## Registry Authentication

For private registries:
```bash
# Login (uses Docker credential helpers)
docker login ghcr.io

# Or set credentials directly
tart login ghcr.io --username USER --password TOKEN
```

## Tips

1. **Clone, don't create** - Cloning is fast, creating from IPSW is slow
2. **Keep base images** - Don't modify, clone first
3. **Use descriptive names** - `project-ios-test-2024` not `vm1`
4. **Cleanup regularly** - VMs take ~40GB each
5. **Snapshot before risky ops** - Clone VM before experiments
