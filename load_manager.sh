#!/bin/bash
# Load Manager - Monitors and manages system load

LOGFILE="/var/log/load_manager.log"
THRESHOLD=6.0  # Trigger action when load exceeds 6.0 (1.5x cores for 4-core system)
CORES=$(nproc)

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOGFILE"
}

get_load() {
    awk '{print $1}' /proc/loadavg
}

get_top_process() {
    ps -eo pid,ppid,cmd,%cpu,%mem --sort=-%cpu | head -6
}

get_io_hogs() {
    iostat -o 5 2 2>/dev/null || echo "iostat not available"
}

take_action() {
    local load=$(get_load)
    log "HIGH LOAD DETECTED: $load (threshold: $THRESHOLD)"
    
    # Log top CPU consumers
    log "--- TOP CPU PROCESSES ---"
    ps -eo pid,ppid,cmd,%cpu,%mem,ni --sort=-%cpu | head -10 >> "$LOGFILE"
    
    # Log top memory consumers
    log "--- TOP MEMORY PROCESSES ---"
    ps -eo pid,ppid,cmd,%cpu,%mem,ni --sort=-%mem | head -10 >> "$LOGFILE"
    
    # Check for zombie processes
    local zombies=$(ps aux | awk '$8 ~ /^Z/ {count++} END {print count+0}')
    log "Zombie processes: $zombies"
    
    # List processes in uninterruptible sleep (D state)
    local d_state=$(ps aux | awk '$8 ~ /^D/ {count++} END {print count+0}')
    log "Processes in D state (uninterruptible sleep): $d_state"
    
    # Try to identify the problematic process
    log "--- PROCESSES WITH HIGH CPU OR MEMORY ---"
    ps -eo pid,ppid,cmd,%cpu,%mem,ni,psr --sort=-%cpu | head -15 >> "$LOGFILE"
    
    # Check for runaway processes (CPU > 80%)
    local high_cpu=$(ps -eo pid,%cpu,cmd --no-headers | awk '$2 > 80 {print $1, $2, $3}' | head -5)
    if [ -n "$high_cpu" ]; then
        log "High CPU processes (>80%):"
        echo "$high_cpu" >> "$LOGFILE"
    fi
    
    # Auto-kill obvious culprits (memory hogs > 50% RAM)
    ps -eo pid,%mem,cmd --no-headers | awk '$2 > 50 {print $1}' | while read pid; do
        local name=$(ps -p $pid -o comm= 2>/dev/null)
        if [ -n "$name" ]; then
            log "WARNING: Large memory process $(pid) $name ($(( $(echo "$name" | xargs ps -o %mem= -p $pid 2>/dev/null || echo 0) ))% MEM)"
        fi
    done
}

check_systemd() {
    log "--- SYSTEMD SERVICE USAGE ---"
    systemctl list-units --type=service --state=running --no-pager | head -20 >> "$LOGFILE"
}

main() {
    local current_load=$(get_load)
    local one_min=$(echo $current_load | awk '{printf "%.2f", $1}')
    
    log "Load check: $one_min (cores: $CORES, threshold: $THRESHOLD)"
    
    # If load is critically high, take immediate action
    if (( $(echo "$current_load > $THRESHOLD" | bc -l) )); then
        take_action
        check_systemd
    fi
    
    # If load is very high, suggest intervention
    if (( $(echo "$current_load > $(echo "$CORES * 2" | bc -l)" | bc -l) )); then
        echo "CRITICAL_LOAD_ALERT: Load is ${current_load}, which is high for ${CORES} cores"
    fi
}

main "$@"