# 📦 Auto-Limit Load Manager v1.0.0

## 🚀 Quick Install

```bash
# Install via Debian package
wget https://github.com/yourusername/load-manager/releases/latest/download/load-manager_1.0.0_all.deb
sudo dpkg -i load-manager_1.0.0_all.deb

# Or use the install script
curl -O https://raw.githubusercontent.com/yourusername/load-manager/main/install.sh
sudo chmod +x install.sh
sudo ./install.sh install
```

## 📋 What It Does

Auto-monitors and manages system load on Linux to prevent freezes.

### 🔧 Hybrid Approach

1. **Stops heavy services** (snapd, packagekit, bluetooth, etc.) when load is high
2. **Suspends user apps** (firefox, chrome, code) via SIGSTOP to preserve work
3. **Kills unresponsive processes** only as emergency last resort
4. **Auto-resumes suspended apps** when system load returns to normal

### 🎯 30-Second Monitoring

- Checks system load every 30 seconds
- Reacts fast enough to prevent system freeze at load=12
- Works on any Linux system with cron/systemd

## 📦 Available Packages

| Package | Size | Description |
|---------|------|-------------|
| `load-manager_1.0.0_all.deb` | 8.0K | Debian/Ubuntu package |
| `load-manager_1.0.0.tar.gz` | ~15K | Source tarball |
| `install.sh` | 4.3K | Self-installation script |

## 💻 Commands

```bash
load-diagnose      # Interactive diagnosis when slow
load-limiter status  # Check system state
load-governor      # Manual load check
tail -f /var/log/load-governor.log  # Watch real-time logs
```

## ⚙️ Configuration

Edit `/etc/load-manager.conf` to customize:
- Load thresholds
- Which services/apps to manage
- Check intervals

## 🔧 How It Works

| Load | Action |
|------|--------|
| > 1.0×cores | Light monitoring |
| > 1.5×cores (6.0) | Suspend user apps |
| > 2×cores (8.0) | Stop services |
| > 3×cores (12.0) | Kill unresponsive |

## 🛠️ Manual Control

```bash
# Resume suspended processes
load-governor  # Select option 9

# Or command line
./load-governor.sh resume-apps
```

## 🐛 Troubleshooting

```bash
# Check if package is installed
dpkg -l | grep load-manager

# View current cron jobs
crontab -l | grep load-manager

# Check logs
tail -f /var/log/load-governor.log
```

## 📝 License

MIT License

## 🤝 Contributing

Pull requests welcome! See issues for bugs and feature requests.