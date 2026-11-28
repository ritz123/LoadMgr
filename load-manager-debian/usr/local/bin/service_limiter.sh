#!/bin/bash
# Service Limiter - Automatically stops heavy services when load is high
# Also manages user applications with hybrid SIGSTOP/SIGKILL approach

LOG="/var/log/service-limiter.log"
CORES=$(nproc)
LOAD=$(awk '{print $1}' /proc/loadavg)

# ============================================================================
# LOAD THRESHOLDS
# ============================================================================
THRESHOLD_HIGH=$(echo "$CORES * 1.5" | bc -l)  # 6.0 for 4 cores
THRESHOLD_CRITICAL=$(echo "$CORES * 2.0" | bc -l)  # 8.0 for 4 cores

# ============================================================================
# SERVICES TO AUTO-CONTROL (can be safely stopped/restarted)
# ============================================================================
HEAVY_SERVICES=(
    "snapd"
    "packagekit"
    "colord"
    "cups"
    "bluetooth"
    "whoopsie"
    "saned"
    "avahi-daemon"
    "ModemManager"
    "accounts-daemon"
    "udisks2"
    "upower"
)

# ============================================================================
# USER APPLICATIONS TO AUTO-MANAGE
# ============================================================================
USER_APPS_CPU=(
    "firefox"
    "google-chrome"
    "chromium"
    "code"
    "jetbrains"
    "node"
    "npm"
    "docker"
    "java"
    "python"
)

USER_APPS_MEM=(
    "firefox"
    "google-chrome"
    "chromium"
    "code"
    "java"
    "python"
    "npm"
    "node"
)

# ============================================================================
# SERVICES THAT SHOULD ALWAYS RUN
# ============================================================================
ESSENTIAL_SERVICES=(
    "ssh"
    "network-manager"
    "systemd-logind"
)

# Track stopped processes
STOPPED_TRACKER="/tmp/load_manager_stopped_pids"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG"
}

get_service_status() {
    systemctl is-active "$1" 2>/dev/null || echo "unknown"
}

stop_service() {
    local svc=$1
    if [ "$(get_service_status "$svc")" = "active" ]; then
        log "🛑 STOPPING $svc (high load: $LOAD)"
        sudo systemctl stop "$svc" 2>/dev/null
        sudo systemctl mask "$svc" 2>/dev/null
        echo "$svc" >> /tmp/autostopped_services
    fi
}

start_service() {
    local svc=$1
    if [ ! -f /tmp/autostopped_services ] || ! grep -q "^${svc}$" /tmp/autostopped_services 2>/dev/null; then
        local status=$(get_service_status "$svc")
        if [ "$status" != "active" ] && [ "$status" != "inactive" ]; then
            log "🔁 STARTING $svc (load normal: $LOAD)"
            sudo systemctl unmask "$svc" 2>/dev/null
            sudo systemctl start "$svc" 2>/dev/null
        fi
    fi
}

# Find user processes matching a pattern
find_user_processes() {
    local pattern=$1
    ps -eo pid,pcpu,pmem,comm,user --no-headers 2>/dev/null | \
        grep -i "$pattern" | grep -v "grep" | \
        awk '$3 > 10 {print $1, $2, $3, $4, $5}'
}

# SIGSTOP: Suspend user processes
suspend_user_processes() {
    local threshold=${1:-50}
    local count=0
    
    for pattern in "${USER_APPS_CPU[@]}"; do
        while IFS=' ' read -r pid pcpu pmem comm user; do
            [ -z "$pid" ] && continue
            
            # Skip root processes
            [ "$user" = "root" ] && continue
            
            # Check if already stopped
            if [ "$pcpu" -ge "$threshold" ]; then
                log "⏸️  SUSPENDING user app '$comm' (PID: $pid, CPU: ${pcpu}%)"
                kill -STOP "$pid" 2>/dev/null && {
                    echo "$pid $(date +%s) $comm $pcpu" >> "$STOPPED_TRACKER"
                    count=$((count + 1))
                }
            fi
        done < <(find_user_processes "$pattern")
    done
    return $count
}

# Resume suspended user processes
resume_user_processes() {
    if [ ! -f "$STOPPED_TRACKER" ]; then
        return 0
    fi
    
    while read -r pid timestamp name cpu; do
        log "▶️  RESUMING $name (PID: $pid)"
        kill -CONT "$pid" 2>/dev/null
    done < "$STOPPED_TRACKER"
    
    rm -f "$STOPPED_TRACKER"
}

# Check if load is critical
is_critical() {
    (( $(echo "$LOAD > $THRESHOLD_CRITICAL" | bc -l) ))
}

# Check if load is high
is_high() {
    (( $(echo "$LOAD > $THRESHOLD_HIGH" | bc -l) ))
}

# Check if load is normal
is_normal() {
    (( $(echo "$LOAD < $THRESHOLD_HIGH" | bc -l) ))
}

# Main logic
case "${1:-check}" in
    stop-heavy)
        if is_critical || is_high; then
            log "=== HIGH LOAD DETECTED: $LOAD ==="
            
            # Stop heavy services first
            for svc in "${HEAVY_SERVICES[@]}"; do
                stop_service "$svc"
            done
            
            # Suspend user apps (SIGSTOP)
            log "=== MANAGING USER APPLICATIONS ==="
            suspend_user_processes 60
        fi
        ;;
    start-essential)
        if is_normal; then
            log "=== NORMAL LOAD: $LOAD - Restoring services ==="
            for svc in "${HEAVY_SERVICES[@]}"; do
                start_service "$svc"
            done
            
            # Resume suspended user processes
            resume_user_processes
        fi
        ;;
    status)
        log "Service Limiter Status:"
        log "Current load: $LOAD (cores: $CORES)"
        log ""
        log "=== HEAVY SERVICES ==="
        for svc in "${HEAVY_SERVICES[@]}"; do
            status=$(get_service_status "$svc")
            log "  $svc: $status"
        done
        log ""
        log "=== TOP USER PROCESSES ==="
        ps -eo pid,user,pcpu,pmem,comm --sort=-pcpu | head -10 | tail -9 | while read line; do
            log "  $line"
        done
        log ""
        log "=== SUSPENDED PROCESSES ==="
        if [ -f "$STOPPED_TRACKER" ]; then
            cat "$STOPPED_TRACKER" | while read line; do
                log "  $line"
            done
        else
            log "  None suspended"
        fi
        ;;
    suspend-apps)
        log "Manually suspending high-CPU user apps..."
        suspend_user_processes 50
        ;;
    resume-apps)
        log "Manually resuming user apps..."
        resume_user_processes
        ;;
    kill-apps)
        log "WARNING: Manually killing high-CPU user apps..."
        # Only kill processes that are NOT in the stopped tracker
        ps -eo pid,pcpu,comm,user --no-headers | awk '$2 >= 80 && $5 != "root" {print $1, $2, $3}' | while read pid cpu comm; do
            # Skip if it's in our tracker (we want to resume, not kill)
            if [ -f "$STOPPED_TRACKER" ] && grep -q "^$pid " "$STOPPED_TRACKER" 2>/dev/null; then
                log "⏭️  Skipping $comm - will resume instead"
                continue
            fi
            log "💀 KILLING $comm (PID: $pid, CPU: ${cpu}%)"
            kill -9 "$pid" 2>/dev/null
        done
        ;;
    *)
        # Default: adaptive behavior
        if is_critical; then
            ./service_limiter.sh stop-heavy
        elif is_normal; then
            rm -f /tmp/autostopped_services
            ./service_limiter.sh start-essential
        fi
        ;;
esac