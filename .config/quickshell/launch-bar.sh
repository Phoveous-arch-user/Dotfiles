#!/usr/bin/env bash
set -euo pipefail

CFG="/home/senuka/.config/quickshell"
LOCK_FILE="/run/user/1000/qs-bar.lock"
LOG_FILE="/run/user/1000/qs.log"

exec 9>"$LOCK_FILE"
flock -n 9 || {
    echo "Another launch is already in progress."
    exit 0
}

# Kill any existing quickshell instance before starting a fresh one
pkill -x "qs|.quickshell-wrapped" 2>/dev/null || true 2>/dev/null || true
sleep 0.3

setsid -f qs -c "$CFG" >"$LOG_FILE" 2>&1
