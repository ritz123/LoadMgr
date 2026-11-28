#!/bin/bash
# Load Governor - Automatic load management and process control
# Uses hybrid approach: RENICE -> SIGSTOP -> SIGKILL

CORES=$(nproc)
LOG="/var/log/load-governor.log"

# ============================================================================
# LOAD THRESHOLDS (Adjusted for earlier intervention)
# For 4-core system:
#   Load > 4.0 (1×cores): Light monitoring
#   Load > 6.0 (1.5×cores): Start managing
#   Load > 8.0 (2×cores): Aggressive management
#   Load > 12.0 (3×cores): CRITICAL - already unresponsive!
# ============================================================================
THRESHOLD_HIGH=$(echo "$CORES * 1.5" | bc -l)  # 6.0 for 4 cores
THRESHOLD_CRITICAL=$(echo "$CORES * 2.0" | bc -l)  # 8.0 for 4 cores
THRESHOLD_MAX=12.0  # Absolute maximum load to tolerate

# Track stopped processes for later resumption
STOPPED_TRACKER="/tmp/load_manager_stopped_pids"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG"
}

get_load() {
    awk '{print $1}' /proc/loadavg
}

# Find processes that are using CPU excessively
find_culprits() {
    ps -eo pid,pcpu,pmem,comm,user --no-headers | awk '$2 > 50 {print $1, $2, $3, $4, $5}'
}

# Find I/O heavy processes (using iotop-like detection)
find_io_hogs() {
    ps -eo pid,stat,wchan,comm --no-headers | awk '$2 ~ /^D/ && $3 != "-" {print $1, $3, $4}'
}

# Stop background services
stop_services() {
    local services=("snapd" "packagekit" "colord" "cups" "bluetooth" "whoopsie" "saned" "avahi-daemon" "ModemManager" "accounts-daemon" "udisks2" "upower")
    
    for svc in "${services[@]}"; do
        if systemctl is-active --quiet "$svc"; then
            log "⚠️  STOPPING service: $svc"
            sudo systemctl stop "$svc" 2>/dev/null
        fi
    done
}

# Start services back up
start_services() {
    local services=("snapd" "packagekit" "colord" "cups" "bluetooth" "whoopsie" "saned" "avahi-daemon" "ModemManager" "accounts-daemon" "udisks2" "upower")
    
    for svc in "${services[@]}"; do
        if ! systemctl is-active --quiet "$svc" 2>/dev/null; then
            log "🔁 STARTING service: $svc"
            sudo systemctl start "$svc" 2>/dev/null
        fi
    done
    
    # Resume any SIGSTOP'd processes
    resume_stopped_processes
}

# SIGSTOP: Suspend processes temporarily
emergency_suspend() {
    local threshold=${1:-95}
    
    log "🔴 SUSPENDING processes with CPU > ${threshold}%"
    
    ps -eo pid,pcpu,comm,user --no-headers | awk -v thresh=$threshold '$2 >= thresh && $4 != "root" {print $1, $2, $3}' | while read pid cpu comm; do
        local name=$(ps -p $pid -o comm= 2>/dev/null)
        
        # Check if already stopped
        if [ -f "$STOPPED_TRACKER" ] && grep -q "^$pid " "$STOPPED_TRACKER" 2>/dev/null; then
            log "⏭️  Already stopped: $name (PID: $pid)"
            continue
        fi
        
        log "⏸️  SUSPENDING user app '$name' (PID: $pid, CPU: ${cpu}%)"
        
        # Record for later resumption
        echo "$pid $(date +%s) $name $cpu" >> "$STOPPED_TRACKER"
        
        # SIGSTOP
        kill -STOP $pid 2>/dev/null || log "❌ Failed to stop $pid"
    done
}

# SIGKILL: Force kill unresponsive processes
emergency_kill() {
    local threshold=${1:-80}
    
    log "🟣 KILLING processes with CPU > ${threshold}%"
    
    ps -eo pid,pcpu,comm,user --no-headers | awk -v thresh=$threshold '$2 >= thresh && $4 != "root" {print $1, $2, $3}' | while read pid cpu comm; do
        # Skip if we tried to stop it first
        if [ -f "$STOPPED_TRACKER" ] && grep -q "^$pid " "$STOPPED_TRACKER" 2>/dev/null; then
            log "⏭️  Will skip kill for $comm - already suspended"
            continue
        fi
        
        local name=$(ps -p $pid -o comm= 2>/dev/null)
        if [ -n "$name" ]; then
            log "💀 KILLING $name (PID: $pid, CPU: ${cpu}%)"
            kill -9 $pid 2>/dev/null
        fi
    done
}

# Renice high CPU processes
emergency_renice() {
    local threshold=${1:-50}
    local target_nice=${2:-19}  # Default to 19 (lowest priority)
    
    log "🟡 RENICING processes with CPU > ${threshold}% to nice $target_nice"
    
    ps -eo pid,pcpu,comm,ni,user --no-headers | awk -v thresh=$threshold '$2 >= thresh && $5 != "root" {print $1, $2, $3, $4}' | while read pid cpu comm ni; do
        # Skip if already at target nice
        [ "$ni" -ge "$target_nice" ] && continue
        
        log "🔧 RENICING $comm (PID: $pid, CPU: ${cpu}%, nice: $ni) -> $target_nice"
        renice $target_nice -p $pid 2>/dev/null
    done
}

# Resume suspended processes (when load is low)
resume_stopped_processes() {
    if [ ! -f "$STOPPED_TRACKER" ]; then
        return 0
    fi
    
    local current_load=$(get_load)
    local load_threshold=$(echo "$CORES * 1.2" | bc -l)  # Resume at 1.2× cores
    
    if (( $(echo "$current_load < $load_threshold" | bc -l) )); then
        log "▶️  RESUMING suspended processes (load=$current_load < $load_threshold)"
        
        while read -r pid timestamp name cpu; do
            log "▶️  RESUMING $name (PID: $pid)"
            kill -CONT $pid 2>/dev/null
        done < "$STOPPED_TRACKER"
        
        rm -f "$STOPPED_TRACKER"
    fi
}

# Clear stopped processes tracker
clear_stopped_tracker() {
    if [ -f "$STOPPED_TRACKER" ]; then
        log "🧹 Clearing stopped processes tracker"
        rm -f "$STOPPED_TRACKER"
    fi
}

# Check for runaway processes
check_runaway() {
    log "Checking for runaway processes..."
    
    # Processes in uninterruptible sleep (D state)
    local d_state=$(ps -eo pid,stat,wchan,comm --no-headers | awk '$2 ~ /^D/ && $3 != "-" {print $1, $3, $4}')
    if [ -n "$d_state" ]; then
        log "🔍 Processes in D state (I/O wait):"
        echo "$d_state" | while read line; do
            log "  $line"
        done
    fi
    
    # Processes with high memory
    local mem_hogs=$(ps -eo pid,pmem,comm --no-headers | awk '$2 > 10 {print $1, $2, $3}')
    if [ -n "$mem_hogs" ]; then
        log "Memory consumers (>10%):"
        echo "$mem_hogs" | head -5 | while read line; do
            log "  $line"
        done
    fi
    
    # User applications using high CPU
    log "User apps with high CPU:"
    ps -eo pid,pcpu,comm,user --no-headers | awk '$2 >= 30 && $5 != "root" {print $1, $2, $3, $4}' | while read line; do
        log "  $line"
    done
}

# Interactive mode
interactive_mode() {
    echo "=== LOAD GOVERNOR - INTERACTIVE MODE ==="
    echo "Current load: $(get_load) (Cores: $CORES)"
    echo "Thresholds: HIGH=$THRESHOLD_HIGH, CRITICAL=$THRESHOLD_CRITICAL, MAX=$THRESHOLD_MAX"
    echo ""
    echo "Actions:"
    echo "1) Show top CPU consumers"
    echo "2) Show top memory consumers"
    echo "3) Kill high CPU process (>80%)"
    echo "4) Renice high CPU process (>50% to nice 19)"
    echo "5) Suspend high CPU processes (>95% via SIGSTOP)"
    echo "6) Check for I/O hogs (D state)"
    echo "7) Show systemd services that can be stopped"
    echo "8) Run full check"
    echo "9) Resume suspended processes"
    echo "10) Exit"
    echo ""
    read -p "Choose [1-10]: " choice
    
    case $choice in
        1)
            ps -eo pid,pcpu,pmem,comm,user --sort=-pcpu | head -10
            ;;
        2)
            ps -eo pid,pcpu,pmem,comm,user --sort=-pmem | head -10
            ;;
        3)
            emergency_kill 80
            ;;
        4)
            emergency_renice 50 19
            ;;
        5)
            emergency_suspend 95
            ;;
        6)
            find_io_hogs
            ;;
        7)
            stop_services
            ;;
        8)
            check_runaway
            ;;
        9)
            resume_stopped_processes
            clear_stopped_tracker
            ;;
        10)
            exit 0
            ;;
        *)
            echo "Invalid choice"
            ;;
    esac
}

# Automatic mode
auto_mode() {
    local load=$(get_load)
    log "Auto mode: load=$load (THRESHOLDS: HIGH=$THRESHOLD_HIGH, CRITICAL=$THRESHOLD_CRITICAL)"
    
    if (( $(echo "$load > $THRESHOLD_MAX" | bc -l) )); then
        log "🚨 CRITICAL: Load $load exceeds maximum $THRESHOLD_MAX - SYSTEM UNRESPONSIVE!"
        # Emergency: kill first, then renice, then stop services
        emergency_kill 90
        emergency_renice 80 19
        stop_services
        clear_stopped_tracker
    elif (( $(echo "$load > $THRESHOLD_CRITICAL" | bc -l) )); then
        log "⚠️  CRITICAL: Load $load exceeds $THRESHOLD_CRITICAL (2× cores)"
        # Try suspending first, then kill if needed
        emergency_suspend 95
        emergency_kill 85
        emergency_renice 70 19
        stop_services
    elif (( $(echo "$load > $THRESHOLD_HIGH" | bc -l) )) then
        log "⚠️  HIGH: Load $load exceeds $THRESHOLD_HIGH (1.5× cores)"
        # Suspend high CPU, renice medium, resume low
        emergency_suspend 90
        emergency_renice 60 19
        start_services
        resume_stopped_processes
    elif (( $(echo "$load > $CORES" | bc -l) )) then
        log "ℹ️  ELEVATED: Load $load exceeds 1× cores ($CORES)"
        # Just manage suspended processes
        emergency_renice 40 15
        resume_stopped_processes
    else
        log "✅ Normal load: $load"
        # Resume anything we suspended
        resume_stopped_processes
    fi
}

# Main
case "${1:-auto}" in
    interactive|-i|--interactive)
        interactive_mode
        ;;
    auto|--auto)
        auto_mode
        ;;
    check|--check)
        check_runaway
        ;;
    stop-svc|--stop-services)
        stop_services
        ;;
    start-svc|--start-services)
        start_services
        ;;
    renice-apps)
        emergency_renice 50 19
        ;;
    suspend-apps)
        emergency_suspend 90
        ;;
    kill-apps)
        emergency_kill 80
        ;;
    resume-apps)
        resume_stopped_processes
        clear_stopped_tracker
        ;;
    *)
        auto_mode
        ;;
esac