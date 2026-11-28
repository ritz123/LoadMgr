#!/bin/bash
# Interactive Load Diagnosis Tool

CORES=$(nproc)
LOAD=$(awk '{print $1}' /proc/loadavg)

echo "=========================================="
echo "       SYSTEM LOAD DIAGNOSIS REPORT       "
echo "=========================================="
echo "CPU Cores: $CORES"
echo "Current Load: $LOAD"
echo "Load Ratio: $(echo "scale=2; $LOAD / $CORES" | bc)x cores"

if (( $(echo "$LOAD > $CORES" | bc -l) )); then
    echo ""
    echo "⚠️  WARNING: Load is HIGH relative to CPU cores!"
fi

echo ""
echo "=========================================="
echo "           TOP 10 CPU CONSUMERS           "
echo "=========================================="
ps -eo pid,ppid,cls,pri,nice,cmd,%cpu,%mem --sort=-%cpu | head -11

echo ""
echo "=========================================="
echo "           TOP 10 MEMORY CONSUMERS        "
echo "=========================================="
ps -eo pid,ppid,cls,pri,nice,cmd,%cpu,%mem --sort=-%mem | head -11

echo ""
echo "=========================================="
echo "           TOP 5 BY I/O WAIT              "
echo "=========================================="
ps -eo pid,cmd,wchan --sort=wchan | grep -v "-" | head -6

echo ""
echo "=========================================="
echo "           PROCESS STATE SUMMARY          "
echo "=========================================="
echo "Running: $(ps -eo state | grep -c '^R')"
echo "Sleeping: $(ps -eo state | grep -c '^S')"
echo "Disk sleep: $(ps -eo state | grep -c '^D')"
echo "Stopped: $(ps -eo state | grep -c '^T')"
echo "Zombie: $(ps -eo state | grep -c '^Z')"

echo ""
echo "=========================================="
echo "           RECENT SYSTEMD JOBS            "
echo "=========================================="
systemctl list-jobs --no-pager 2>/dev/null || echo "No systemd jobs"

echo ""
echo "=========================================="
echo "           SWAP USAGE                     "
echo "=========================================="
swapon --show 2>/dev/null || echo "No swap configured"
free -h

echo ""
echo "=========================================="
echo "           DISC I/O STATISTICS            "
echo "=========================================="
iostat -d 1 2 2>/dev/null | tail -n +3 || echo "Install sysstat for iostat: sudo apt install sysstat"

echo ""
echo "=========================================="
echo "           NETWORK CONNECTIONS            "
echo "=========================================="
echo "Established connections: $(ss -s 2>/dev/null | grep -o 'estab [0-9]*' | awk '{print $2}' || echo 'unknown')"
echo "Listening ports: $(ss -tuln 2>/dev/null | grep -c 'LISTEN' || echo 'unknown')"

echo ""
echo "=========================================="
echo "           QUICK ACTIONS                  "
echo "=========================================="
echo "To sort by I/O wait time, run: iostat -c 1 2"
echo "To see which process is using most CPU: top -o %CPU"
echo "To see which process is using most memory: top -o %MEM"
echo "To set process priority (renice): renice -n 10 -p <PID>"
echo "To limit CPU/memory: systemd-run --scope --property=CPUQuota=50% ..."

echo ""
echo "=========================================="
echo "           RECOMMENDATIONS                "
echo "=========================================="

if (( $(echo "$LOAD > $(echo "$CORES * 2" | bc -l)" | bc -l) )); then
    echo "• CRITICAL: Very high load - investigate immediately"
    echo "• Run 'ps -eo pid,ppid,cmd,%cpu,%mem,ni --sort=-%cpu' to find culprit"
    echo "• Consider killing or lowering priority of high-CPU processes"
fi

if (( $(echo "$LOAD > $CORES" | bc -l) )); then
    echo "• Load is elevated - check for stuck or I/O bound processes"
fi

# Check for common culprits
if pgrep -x "jemalloc" > /dev/null || pgrep -f "malloc" > /dev/null; then
    echo "• Check for memory allocation issues"
fi

if [ -f /proc/sys/vm/swappiness ]; then
    SWAPPINESS=$(cat /proc/sys/vm/swappiness)
    if [ "$SWAPPINESS" -gt 60 ]; then
        echo "• High swappiness ($SWAPPINESS) may cause performance issues"
    fi
fi

echo ""
echo "Run 'sudo ./load_diagnose.sh > diagnosis_$(date +%Y%m%d_%H%M%S).txt' to save report"