#!/usr/bin/env bash
set -u

url="${1:-}"
player="${2:-}"
title="${3:-}"

if [ -z "$url" ] && command -v playerctl >/dev/null 2>&1; then
  url=$(playerctl metadata xesam:url 2>/dev/null || true)
fi
if [ -z "$player" ] && command -v playerctl >/dev/null 2>&1; then
  player=$(playerctl metadata --format '{{playerName}}' 2>/dev/null | head -n1 || true)
fi

u_lc=$(printf '%s' "$url" | tr '[:upper:]' '[:lower:]')
p_lc=$(printf '%s' "$player" | tr '[:upper:]' '[:lower:]')
t_lc=$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]')

case "$u_lc" in
  *spotify.com*)                 echo "spotify";   exit 0 ;;
  *netflix.com*)                 echo "netflix";   exit 0 ;;
  *anikoto*)                     echo "anikoto";   exit 0 ;;
  *discord.com*|*discordapp.com*)echo "discord";   exit 0 ;;
  *x.com*|*twitter.com*)          echo "x";         exit 0 ;;
  *facebook.com*|*fb.watch*)     echo "facebook";  exit 0 ;;
  *instagram.com*)               echo "instagram"; exit 0 ;;
  *tiktok.com*)                  echo "tiktok";    exit 0 ;;
  *reddit.com*|*redd.it*)        echo "reddit";    exit 0 ;;
  *youtube.com*|*youtu.be*)      echo "youtube";   exit 0 ;;
  *whatsapp.com*)                echo "whatsapp";  exit 0 ;;
esac

case "$p_lc" in
  *vlc*)                         echo "vlc";       exit 0 ;;
  *spotify*)                     echo "spotify";   exit 0 ;;
  *discord*)                     echo "discord";   exit 0 ;;
esac

case "$t_lc" in
  *spotify*)                     echo "spotify";   exit 0 ;;
  *netflix*)                     echo "netflix";   exit 0 ;;
  *anikoto*)                     echo "anikoto";   exit 0 ;;
  *discord*)                     echo "discord";   exit 0 ;;
  *tiktok*)                      echo "tiktok";    exit 0 ;;
  *reddit*)                      echo "reddit";    exit 0 ;;
  *youtube*)                     echo "youtube";   exit 0 ;;
  *whatsapp*)                    echo "whatsapp";  exit 0 ;;
esac

echo "generic"
