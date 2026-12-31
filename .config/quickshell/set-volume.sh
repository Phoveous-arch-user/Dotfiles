#!/usr/bin/env sh
pct="$1"
[ -z "$pct" ] && exit 1
awk -v p="$pct" 'BEGIN{
  if (p < 0) p = 0;
  if (p > 100) p = 100;
  printf "%.2f\n", p / 100;
}' | xargs -I{} wpctl set-volume @DEFAULT_AUDIO_SINK@ "{}"
