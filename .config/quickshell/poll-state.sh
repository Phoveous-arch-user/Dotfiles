#!/usr/bin/env sh
cache_dir="${XDG_RUNTIME_DIR:-/tmp}/qs-poll"
mkdir -p "$cache_dir"
cnt_file="$cache_dir/cnt"
cnt=$(cat "$cnt_file" 2>/dev/null || echo 0)
cnt=$(( (cnt + 1) % 5 ))
printf '%s' "$cnt" > "$cnt_file"

if [ "$cnt" -eq 1 ] || [ ! -f "$cache_dir/sys" ]; then
  wifi=$(nmcli -t -f WIFI g 2>/dev/null | head -n1)
  bt=$(bluetoothctl show 2>/dev/null | awk '/Powered:/ {print ($2=="yes"?1:0); exit}')
  dnd=$(swaync-client -D 2>/dev/null | tr '[:upper:]' '[:lower:]' | grep -q true && echo 1 || echo 0)
  vlc=$(pgrep -x vlc >/dev/null 2>&1 && echo 1 || echo 0)
  clients=$(hyprctl clients -j 2>/dev/null | jq 'length' 2>/dev/null || echo 0)
  ncnt=$(swaync-client -c 2>/dev/null || echo 0)
  printf '%s|%s|%s|%s|%s|%s\n' \
    "${wifi:-enabled}" "${bt:-0}" "${dnd:-1}" "${vlc:-0}" "${clients:-0}" "${ncnt:-0}" > "$cache_dir/sys"
fi
IFS='|' read -r wifi bt dnd vlc clients ncnt < "$cache_dir/sys"

vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | awk '{printf "%d", ($2*100)+0.5}')
title=$(playerctl metadata title 2>/dev/null | head -n1)
status=$(playerctl status 2>/dev/null || echo Stopped)
pos=$(playerctl position 2>/dev/null || echo "")
len_us=$(playerctl metadata mpris:length 2>/dev/null || echo 0)
len=$(awk -v l="$len_us" 'BEGIN{printf "%.2f", (l>0?l/1000000:0)}')

printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s
' \
  "${wifi:-enabled}" "${bt:-0}" "${dnd:-1}" "${vlc:-0}" "${vol:-41}" \
  "${title:-Nothing playing}" "${status:-Stopped}" "${clients:-0}" "${ncnt:-0}" \
  "${pos:-NAN}" "${len:-0}"
"$HOME/.config/quickshell/media-source.sh" "" "" "$title" > "/run/user/${UID:-1000}/qs-media-source" 2>/dev/null || true
