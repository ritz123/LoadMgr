# 📦 Auto-Limit Load Manager - Package Distribution

## Overview
A deployable Debian package that automatically monitors and controls system load on Linux.

## Installation

### Option 1: Install the Debian package
```bash
# Install (requires sudo)
sudo dpkg -i load-manager_1.0.0_all.deb

# Or with apt:
sudo apt install ./load-manager_1.0.0_all.deb
```

### Option 2: Use the install script
```bash
# Download and run install script
curl -O https://example.com/install.sh
sudo chmod +x install.sh
sudo ./install.sh install
```

## Available Commands

| Command | Purpose |
|---------|---------|
| `load-diagnose` | Interactive diagnosis tool |
| `load-governor` | Auto load management |
| `load-limiter` | Auto service limiting |

## Uninstallation

```bash
# Via dpkg
sudo dpkg -r load-manager

# Via install script
sudo ./install.sh uninstall
```

## How It Works

1. **Every 30 seconds**: Checks system load
2. **If load > CPU cores**: Stops heavy background services
3. **Services auto-restarted**: When load returns to normal

## Services Controlled

**Stopped when high load:**
- snapd (package updates)
- packagekit (software updates)
- bluetooth
- avahi-daemon (network discovery)
- cups (printing)
- colord (color management)
- ModemManager
- accounts-daemon
- udisks2 (disk management)

**Always running (safe):**
- ssh, network-manager, systemd-logind

## Logs

```bash
# Watch live logs
tail -f /var/log/load-governor.log

# Check last entries
grep -h "HIGH\|CRITICAL" /var/log/load-governor.log
```

## User Application Management

The package auto-manages user applications when load is high:

**Services AND Apps:**
- Auto-renices heavy apps: firefox, chrome, code, node, java, python
- Interactive mode: Option 8 = "Renice user applications"
- Configurable via `/etc/load-manager.conf`

**Example:**
```bash
# Manual renice of user apps
load-limiter status       # See current system state
load-governor renice-apps # Renice high-CPU user apps
```

## Troubleshooting

```bash
# Check if package is installed
dpkg -l | grep load-manager

# View current cron jobs
crontab -l | grep load-manager

# Manual test
load-limiter status
```

## Files Installed

| Location | Purpose |
|----------|---------|
| `/usr/local/bin/load-diagnose` | Diagnosis command |
| `/usr/local/bin/load-governor` | Load management script |
| `/usr/local/bin/load-limiter` | Service limiter command |
| `/usr/local/bin/load_governor.sh` | Main load management |
| `/usr/local/bin/service_limiter.sh` | Service limiter logic |
| `/usr/local/bin/load_diagnose.sh` | Interactive diagnosis |
| `/etc/systemd/system/load-manager.*` | Systemd service files |
| `/etc/load-manager.conf` | Configuration file |
| `/var/log/load-governor.log` | Activity log |

## Building from Source

```bash
# Clone and build
git clone https://github.com/example/load-manager.git
cd load-manager
dpkg-deb --build load-manager-debian load-manager.deb
```