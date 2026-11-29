#!/bin/bash
# Auto-Limit Load Manager - Installation Script
# Usage: sudo ./install.sh [install|uninstall|status]

set -e

PACKAGE_DIR="/opt/load-manager"
SERVICE_DIR="/etc/systemd/system"
BIN_DIR="/usr/local/bin"
SCRIPT_NAME="load-manager"

install() {
    echo "=== Installing Auto-Limit Load Manager ==="
    
    # Create directories
    sudo mkdir -p "$PACKAGE_DIR"
    sudo mkdir -p /var/log
    
    # Copy scripts
    echo "Installing scripts..."
    for script in load_governor.sh load_diagnose.sh service_limiter.sh load_manager.sh; do
        [ -f "$SCRIPT_NAME/$script" ] && continue  # skip if using different structure
        sudo cp "$SCRIPT_NAME/$script" "$PACKAGE_DIR/" 2>/dev/null || \
        sudo cp "$script" "$PACKAGE_DIR/" 2>/dev/null || \
        echo "Warning: $script not found"
    done
    
    # Make executable
    sudo chmod +x "$PACKAGE_DIR"/*.sh
    
    # Create symlinks
    sudo ln -sf "$PACKAGE_DIR/load_diagnose.sh" "$BIN_DIR/$SCRIPT_NAME-diagnose"
    sudo ln -sf "$PACKAGE_DIR/load_governor.sh" "$BIN_DIR/$SCRIPT_NAME-governor"
    sudo ln -sf "$PACKAGE_DIR/service_limiter.sh" "$BIN_DIR/$SCRIPT_NAME-limiter"
    
    # Create log files
    sudo touch /var/log/load-governor.log /var/log/service-limiter.log
    sudo chmod 666 /var/log/load-governor.log /var/log/service-limiter.log
    
    # Setup systemd timer (primary)
    setup_systemd
    
    echo ""
    echo "✅ Installation complete!"
    echo ""
    echo "Useful commands:"
    echo "  $SCRIPT_NAME-diagnose     # Interactive diagnosis"
    echo "  $SCRIPT_NAME-governor auto # Run auto load management once"
    echo "  $SCRIPT_NAME-limiter      # Auto service limiting"
    echo "  sudo systemctl start $SCRIPT_NAME.timer  # Start the timer"
    echo "  tail -f /var/log/load-governor.log  # Watch logs"
    echo ""
    echo "To uninstall: sudo ./install.sh uninstall"
}

setup_systemd() {
    echo "Setting up systemd timer..."
    
    # Remove old entries first
    (crontab -l 2>/dev/null | grep -v "$SCRIPT_NAME" || true) | crontab - 2>/dev/null || true
    
    # Install systemd service (replace paths to point to installed location)
    if [ -f "./load-monitor.service" ]; then
        sudo sed "s|/home/biplab/work/Fun/pc_hangs|$PACKAGE_DIR|g" ./load-monitor.service > /tmp/load-monitor.service
        sudo cp /tmp/load-monitor.service "$SERVICE_DIR/$SCRIPT_NAME.service"
        echo "✅ Systemd service installed"
    fi
    
    # Install/update systemd timer
    if [ -f "./load-monitor.timer" ]; then
        sudo cp ./load-monitor.timer "$SERVICE_DIR/$SCRIPT_NAME.timer"
        sudo systemctl daemon-reload
        sudo systemctl enable "$SCRIPT_NAME.timer" 2>/dev/null || sudo systemctl enable "$SCRIPT_NAME.service" 2>/dev/null || true
        echo "✅ Systemd timer enabled (30-second checks)"
    fi
}

setup_cron() {
    echo "Setting up cron jobs..."
    
    # Enable cron service to start on boot
    sudo systemctl enable cron 2>/dev/null || sudo systemctl enable crond 2>/dev/null || true
    
    # Add new entries
    local cron_entry1="*/1 * * * * $PACKAGE_DIR/load_governor.sh auto && $PACKAGE_DIR/service_limiter.sh stop-heavy >> /var/log/load-governor.log 2>&1"
    local cron_entry2="*/1 * * * * sleep 30; $PACKAGE_DIR/load_governor.sh auto && $PACKAGE_DIR/service_limiter.sh stop-heavy >> /var/log/load-governor.log 2>&1"
    local cron_entry3="*/1 * * * * $PACKAGE_DIR/service_limiter.sh start-essential 2>/dev/null"
    
    (crontab -l 2>/dev/null; echo "$cron_entry1"; echo "$cron_entry2"; echo "$cron_entry3") | crontab -
    
    echo "✅ Cron jobs configured (30-second checks)"
}

uninstall() {
    echo "=== Uninstalling Auto-Limit Load Manager ==="
    
    # Remove cron jobs
    (crontab -l 2>/dev/null | grep -v "$SCRIPT_NAME" || true) | crontab - 2>/dev/null || true
    echo "Removed cron jobs"
    
    # Remove systemd files
    sudo rm -f "$SERVICE_DIR"/load-monitor.service
    sudo rm -f "$SERVICE_DIR"/load-monitor.timer
    echo "Removed systemd files"
    
    # Remove symlinks
    sudo rm -f "$BIN_DIR/$SCRIPT_NAME-diagnose"
    sudo rm -f "$BIN_DIR/$SCRIPT_NAME-governor"
    sudo rm -f "$BIN_DIR/$SCRIPT_NAME-limiter"
    echo "Removed symlinks"
    
    # Remove package
    sudo rm -rf "$PACKAGE_DIR"
    echo "Removed package files"
    
    echo ""
    echo "✅ Uninstallation complete!"
}

status() {
    echo "=== Auto-Limit Load Manager Status ==="
    echo ""
    
    # Check if installed
    if [ -d "$PACKAGE_DIR" ]; then
        echo "✅ Installed to: $PACKAGE_DIR"
    else
        echo "❌ Not installed"
        return 1
    fi
    
    # Check cron
    echo ""
    echo "Cron jobs:"
    crontab -l 2>/dev/null | grep "$SCRIPT_NAME" || echo "  None configured"
    
    # Check current load
    echo ""
    echo "Current system load:"
    awk '{print "  Load: " $1 " (cores: " $2 ")"}' /proc/loadavg 2>/dev/null || echo "  Unable to read"
    
    # Check logs
    echo ""
    echo "Recent log entries:"
    tail -5 /var/log/load-governor.log 2>/dev/null | head -5 | sed 's/^/  /' || echo "  No logs yet"
}

usage() {
    echo "Usage: $0 {install|uninstall|status}"
    exit 1
}

# Main
case "${1:-install}" in
    install)
        install
        ;;
    uninstall)
        uninstall
        ;;
    status)
        status
        ;;
    *)
        usage
        ;;
esac