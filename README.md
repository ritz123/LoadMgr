# 🔧 Load Management Tools for Linux

## Problem
Your system becomes unresponsive with load averages spiking to 12 (on a 4-core system = 3x CPU capacity)

## Files Created

| Script | Purpose |
|--------|---------|
| `load_diagnose.sh` | Interactive diagnosis tool - run when system is slow |
| `load_governor.sh` | Automated load management (runs every 30 sec via cron) |
| `service_limiter.sh` | Auto-stops/start heavy services when load is high/normal |
| `load_manager.sh` | Lower-level monitoring script, logs to `/var/log/load_manager.log` |
| `load-monitor.service` | Systemd service unit |
| `load-monitor.timer` | Systemd timer (alternative to cron) |

## Quick Commands

```bash
# Diagnose current load issues (interactive)
./load_diagnose.sh

# Run in interactive mode
./load_governor.sh interactive

# Run a one-time manual check
./load_governor.sh check

# Check logs
tail -f /var/log/load_governor.log
```

## Understanding Load Average

On your 4-core system:
- **Load 1.0** = 1 core fully utilized
- **Load 4.0** = All cores fully utilized  
- **Load 12.0** = 3x your CPU capacity - serious overload!

Load components:
1. Processes in "R"unning state (on CPU)
2. Processes in "D"isk sleep (waiting for I/O)
3. Recent CPU usage average

## Common Culprits to Look For

### 1. Stuck in Uninterruptible Sleep (D state)
```
ps -eo pid,stat,wchan,comm --sort=-wchan | head -10
```
These are usually waiting for disk I/O - check for:
- Bad disk sectors
- SSH/FTP/file transfers
- Database queries
- Swap thrashing

### 2. Runaway Processes
```
ps -eo pid,pcpu,pmem,comm --sort=-pcpu | head -10
```

### 3. Memory Pressure
```
free -h
swapon --show
```

## Immediate Actions When System is Unresponsive

### Option A: From another terminal (best)
```bash
# See what's using CPU
htop  # or: top -o %CPU

# Lower priority of a noisy process
renice 15 -p <PID>

# Kill if necessary
kill <PID>
kill -9 <PID>  # only if unresponsive
```

### Option B: From this toolkit
```bash
./load_governor.sh interactive
# Then choose option 4 to renice or 3 to kill
```

## Permanent Solutions

### 1. Adjust swappiness (reduce swap thrashing)
```bash
echo 'vm.swappiness=10' | sudo tee -a /etc/sysctl.conf
sudo sysctl -p
```

### 2. Increase swapiness if you have low RAM
Check if you need more swap or RAM.

### 3. Use systemd-run to limit services
```bash
# Example: Run Chrome with CPU limit
systemd-run --scope -p CPUQuota=50% -p MemoryLimit=2G google-chrome
```

### 4. Disable unnecessary services
```bash
systemctl list-unit-files --state=enabled | grep -E "snap|packagekit|bluetooth|avahi"
# Disable with: sudo systemctl disable <service>
```

## What the Automation Does (Every 30 Seconds)

`load_governor.sh` + `service_limiter.sh`:
1. Checks current load average every 30 seconds
2. Compares to threshold (based on your 4 cores)
3. Logs high CPU processes (>50%)
4. Logs memory hogs (>10%)
5. **Auto-stops heavy services** (snapd, packagekit, bluetooth, etc.) when load is high
6. **Auto-starts services** when load returns to normal
7. **Auto-renices user applications** (firefox, chrome, code, node, java, python) when load is high
8. Renices processes over 50% CPU (sets nice to 15)

**🎯 Load-Based Actions:**
- **Load > 1.5×cores (6.0)**: Light management - renice user apps
- **Load > 2×cores (8.0)**: Aggressive - stop services, renice apps  
- **Load > 3×cores (12.0)**: CRITICAL - system unresponsive, kill processes

**🎯 User Application Management (NEW)**
- Auto-renices heavy user apps (firefox, chrome, code, node, java, python)
- Interactive mode option 8: "Renice user applications"
- Configurable via `/etc/load-manager.conf`

## Check Logs

```bash
# Monitor load governor logs
tail -f /var/log/load_governor.log

# Check all logs
journalctl -u load-monitor.service -f
```

## ⚡ Automation Configuration

**30-second monitoring** - checks every 30 seconds and reacts fast enough to prevent system freeze.

**Services auto-controlled:**
- `snapd` - package updates
- `packagekit` - software updates
- `bluetooth` - can be stopped when not in use
- `avahi-daemon` - zeroconf/network discovery
- `cups` - printing service
- `colord` - color management
- `ModemManager` - mobile broadband
- `accounts-daemon` - user account management
- `udisks2` - disk management

**Essential services kept running:**
- ssh, network-manager, systemd-logind

## Next Steps to Diagnose the Root Cause

1. Run diagnosis when load is high:
   ```bash
   ./load_diagnose.sh
   ```

2. Save output for analysis:
   ```bash
   ./load_diagnose.sh > diagnosis_$(date +%Y%m%d_%H%M%S).txt
   ```

3. Look for patterns in `/var/log/load_governor.log`

4. Check if specific applications cause the issue

5. Consider hardware issues:
   - Disk health: `smartctl -a /dev/sda`
   - Memory: `sudo memtest86+`
   - CPU thermal throttling: `sensors` or `s-tui`

## 📦 Deploying as Package

### For Other Users / Distribution

1. **Install the Debian package**:
   ```bash
   sudo dpkg -i load-manager_1.0.0_all.deb
   ```

2. **Or use the install script**:
   ```bash
   sudo curl -O https://example.com/install.sh
   sudo chmod +x install.sh
   sudo ./install.sh install
   ```

3. **Uninstall**:
   ```bash
   sudo dpkg -r load-manager
   # or: sudo ./install.sh uninstall
   ```

### Post-Installation Commands

After installing, use these commands:

```bash
load-diagnose      # Interactive diagnosis when slow
load-limiter status  # Check service limiter status
load-governor      # Manual load check
tail -f /var/log/load-governor.log  # Watch real-time logs
```

## 🔁 Persistence After Reboot

**Yes! The tool runs automatically after reboot.**

Two backup mechanisms ensure it survives reboots:

1. **Cron daemon** (primary) - starts automatically
2. **Systemd timer** (backup) - if cron fails

The install script automatically:
- Enables the cron service
- Installs the systemd timer
- Sets up 30-second check intervals

**No manual setup needed after reboot!**

## 📁 Files in This Project