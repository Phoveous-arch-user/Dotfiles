#!/usr/bin/env sh
STATE_FILE="/run/user/${UID:-1000}/qs-panel-open"
[ -f "$STATE_FILE" ] || echo "1" > "$STATE_FILE"

if ! pgrep -x qs >/dev/null 2>&1; then
    echo "1" > "$STATE_FILE"
    setsid -f qs -c ~/.config/quickshell >/dev/null 2>&1
    exit 0
fi

cur="$(cat "$STATE_FILE" 2>/dev/null || echo "1")"
if [ "$cur" = "0" ]; then
    echo "1" > "$STATE_FILE"
else
    echo "0" > "$STATE_FILE"
fi
