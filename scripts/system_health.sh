#!/usr/bin/env bash

# AccuKnox DevOps Assessment
# System Health Monitoring Script

set -euo pipefail
export LC_ALL=C

CPU_THRESHOLD=${CPU_THRESHOLD:-80}
MEMORY_THRESHOLD=${MEMORY_THRESHOLD:-80}
DISK_THRESHOLD=${DISK_THRESHOLD:-85}
PROCESS_THRESHOLD=${PROCESS_THRESHOLD:-300}

ALERT_COUNT=0

# Collect CPU statistics

read_cpu() {
    awk '/^cpu / {
        total = 0
        for (i = 2; i <= 9; i++)
            total += $i
        print total, $5
        exit
    }' /proc/stat
}

read -r total1 idle1 < <(read_cpu)

sleep 1

read -r total2 idle2 < <(read_cpu)

CPU_USAGE=$(awk -v t1="$total1" -v t2="$total2" \
    -v i1="$idle1" -v i2="$idle2" \
    'BEGIN {
        if (t2 <= t1) exit 1
        printf "%.2f", 100 * (1 - (i2-i1)/(t2-t1))
    }')

# Collect memory usage

MEMORY_USAGE=$(free -m | awk '/^Mem:/ {
    printf "%.2f", (($2-$7)/$2)*100
}')

# Collect root filesystem usage

DISK_USAGE=$(df -P / | awk 'NR==2 {
    gsub(/%/, "", $5)
    print $5
}')

# Count processes

PROCESS_COUNT=$(ps -e -o pid= | wc -l)

# Check thresholds

check_metric() {
    local metric="$1"
    local value="$2"
    local threshold="$3"
    local unit="$4"

    if awk -v v="$value" -v t="$threshold" \
        'BEGIN {exit !(v > t)}'
    then
        echo "[ALERT] $metric: ${value}${unit} exceeds ${threshold}${unit}"
        ALERT_COUNT=$((ALERT_COUNT + 1))
    else
        echo "[OK] $metric: ${value}${unit} (Threshold: ${threshold}${unit})"
    fi
}

echo "========================================"
echo "       SYSTEM HEALTH MONITOR"
echo "========================================"
echo "Timestamp: $(date '+%Y-%m-%d %H:%M:%S %Z')"
echo "Hostname: $(hostname)"
echo "----------------------------------------"

check_metric "CPU Usage" "$CPU_USAGE" "$CPU_THRESHOLD" "%"
check_metric "Memory Usage" "$MEMORY_USAGE" "$MEMORY_THRESHOLD" "%"
check_metric "Disk Usage" "$DISK_USAGE" "$DISK_THRESHOLD" "%"
check_metric "Process Count" "$PROCESS_COUNT" "$PROCESS_THRESHOLD" ""

echo "----------------------------------------"
echo "Total Alerts: $ALERT_COUNT"

if (( ALERT_COUNT > 0 )); then
    echo "System Status: WARNING"
    echo "========================================"
    exit 1
else
    echo "System Status: HEALTHY"
    echo "========================================"
    exit 0
fi
