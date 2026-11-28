# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-11-28

### Released

- Initial stable release of Auto-Limit Load Manager

### Added

- **Hybrid SIGSTOP/SIGKILL approach**:
  - SIGSTOP user apps to preserve work when load is elevated
  - SIGKILL only during critical emergencies
  - Automatic resume of suspended apps when load drops

- **30-second monitoring**:
  - Two cron jobs for precise 30-second intervals
  - Faster reaction than previous 2-minute checks

- **Service auto-management**:
  - Stops: snapd, packagekit, bluetooth, avahi, cups, colord, ModemManager, accounts-daemon, udisks2, upower
  - Restarts when load returns to normal

- **Interactive mode** (`load-diagnose`):
  - 10 options including SIGSTOP/SIGCONT control
  - Manual process management

- **Configurable thresholds**:
  - HIGH: 1.5× CPU cores (start managing)
  - CRITICAL: 2× CPU cores (aggressive management)
  - MAX: 3× CPU cores (emergency kill)

- **Debian package**:
  - Ready-to-install `.deb` package
  - Automatic cron setup on install
  - Systemd timer as backup

- **Installation methods**:
  - `sudo dpkg -i load-manager_*.deb`
  - `sudo ./install.sh install`

- **Configuration file**:
  - `/etc/load-manager.conf` for custom thresholds
  - Control which apps/services are managed

### Changed

- Improved load thresholds (earlier intervention before system freeze)
- Better process state tracking for auto-resume
- Enhanced logging with timestamps

### Fixed

- Cron job persistence after reboot
- Proper cleanup of log files
- Signal handling for suspended processes

### Security

- Added .gitignore for build artifacts
- Secure log file permissions (666)