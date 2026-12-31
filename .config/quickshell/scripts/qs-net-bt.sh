#!/usr/bin/env bash
# Usage: qs-net-bt.sh ACTION [NAME]   (always prints the current state as JSON)
action=${1:-json}; name=$2

list() { awk 'NF && !seen[$0]++' | jq -R . | jq -sc .; }
mac_of() { bluetoothctl devices | awk -v n="$1" '{m=$2; sub(/^Device [^ ]+ /,""); if ($0==n) {print m; exit}}'; }
wifi_dev() { nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="wifi"{print $1; exit}'; }

{
case $action in
  toggle-wifi) [[ $(nmcli radio wifi) == enabled ]] && nmcli radio wifi off || nmcli radio wifi on ;;
  toggle-bt) bluetoothctl show | grep -q "Powered: yes" && bluetoothctl power off || { rfkill unblock bluetooth; sleep 0.3; bluetoothctl power on; } ;;
  connect-wifi) nmcli connection up id "$name" || nmcli device wifi connect "$name" ;;
  disconnect-wifi) nmcli device disconnect "$(wifi_dev)" ;;
  connect-bt)
    rfkill unblock bluetooth; bluetoothctl power on; sleep 1
    mac=$(mac_of "$name")
    bluetoothctl info "$mac" | grep -q "Paired: yes" || { bluetoothctl pair "$mac"; bluetoothctl trust "$mac"; }
    bluetoothctl connect "$mac" ;;
  disconnect-bt) bluetoothctl disconnect ;;
  scan-wifi) nmcli device wifi rescan; sleep 3 ;;
  scan-bt) bluetoothctl --timeout 8 scan on ;;
esac
} >/dev/null 2>&1

wifi=false; [[ $(nmcli radio wifi) == enabled ]] && wifi=true
nets=$(nmcli -e no -t -f ACTIVE,SSID device wifi list --rescan no)
ssid=$(sed -n 's/^yes://p' <<< "$nets" | head -n1)
wlist=$(sed -n 's/^no://p' <<< "$nets" | grep -vxF -- "$ssid" | list)

bt=false; bluetoothctl show | grep -q "Powered: yes" && bt=true
dev=$(bluetoothctl devices Connected | head -n1 | cut -d' ' -f3-)
filter=Paired; [[ $action == scan-bt ]] && filter=
blist=$(bluetoothctl devices $filter | cut -d' ' -f3- | grep -vxF -- "$dev" | list)

jq -nc --argjson w $wifi --argjson b $bt --arg s "$ssid" --arg d "$dev" \
  --argjson wl "$wlist" --argjson bl "$blist" \
  '{wifiEnabled:$w, activeWifi:(if $s=="" then null else {ssid:$s} end), wifiList:$wl,
    btEnabled:$b, activeBt:(if $d=="" then null else {name:$d} end), btList:$bl}'
