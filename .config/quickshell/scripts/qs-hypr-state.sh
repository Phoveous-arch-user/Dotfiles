#!/usr/bin/env sh
ws=$(hyprctl -j activeworkspace 2>/dev/null | tr -d '\n' | sed -n 's/.*"id"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -n1)
win=$(hyprctl -j activewindow 2>/dev/null | tr -d '\n')
title=$(printf '%s' "$win" | sed -n 's/.*"title"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
printf %s "$win" | grep -q "\"class\": *\"kitty\"" && title=kitty
ids=$(hyprctl -j workspaces 2>/dev/null | tr -d '\n' | grep -oE '"id"[[:space:]]*:[[:space:]]*[0-9]+' | grep -oE '[0-9]+' | sort -nu | tr '\n' ',' | sed 's/,$//')
printf '%s|%s|%s\n' "${ws:-1}" "${title:-}" "${ids:-1}"
