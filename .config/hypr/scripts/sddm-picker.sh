#!/usr/bin/env bash
# sddm-picker.sh - login screen picker, styled like the wallpaper picker
#   sddm-picker.sh               open the picker
#   sddm-picker.sh apply NAME    install and activate a theme (needs sudo)

SRC="${QYLOCK_THEMES:-$HOME/qylock/themes}"
DEST="${SDDM_THEMES_DIR:-/usr/share/sddm/themes}"
CONF="${SDDM_CONF:-/etc/sddm.conf.d/theme.conf}"
MAIN="${SDDM_MAIN_CONF:-/etc/sddm.conf}"
RASI="$HOME/.config/rofi/config-wallpaperpicker.rasi"

current() {
    cat "$CONF" "$MAIN" 2>/dev/null | sed -n 's/^[[:space:]]*Current[[:space:]]*=[[:space:]]*//p' | tail -n 1
}

pick() {
    local cur d name mark idx row=0 i
    local -a names=()
    cur="$(current)"
    for d in "$SRC"/*/; do
        [ -f "$d/Main.qml" ] && names+=("$(basename "$d")")
    done
    [ "${#names[@]}" -gt 0 ] || { notify-send "Login screen" "No themes found in $SRC"; exit 1; }
    for i in "${!names[@]}"; do
        [ "${names[$i]}" = "$cur" ] && row=$i
    done

    idx="$(for name in "${names[@]}"; do
            mark=""; [ "$name" = "$cur" ] && mark="  ✓"
            printf '%s%s\0icon\x1f%s\n' "$name" "$mark" "$SRC/$name/preview.jpg"
        done | rofi -dmenu -config "$RASI" -format i -i -p "Login screen" -selected-row "$row" \
            -theme-str 'listview { columns: 5; } element-icon { size: 13em; } entry { placeholder: "Pick a login screen"; }')"
    [ -n "$idx" ] || exit 0

    exec kitty --class dotfiles-floating -e bash "$(realpath "$0")" apply "${names[$idx]}"
}

finish() { echo; read -rp "Press Enter to close "; exit "$1"; }

apply() {
    local name="$1" answer
    [ -n "$name" ] && [ -f "$SRC/$name/Main.qml" ] || { echo "Theme not found: $name"; finish 1; }

    echo "Setting login screen to: $name"
    sudo -v || finish 1

    # copy first, swap after, so a failed copy leaves the old theme in place
    sudo mkdir -p "$DEST" "$(dirname "$CONF")" &&
    sudo rm -rf "$DEST/.$name.new" &&
    sudo cp -r "$SRC/$name" "$DEST/.$name.new" &&
    sudo rm -rf "$DEST/$name" &&
    sudo mv "$DEST/.$name.new" "$DEST/$name" || { echo "Copy failed. Login screen not changed."; finish 1; }

    printf '[Theme]\nCurrent=%s\n' "$name" | sudo tee "$CONF" >/dev/null || finish 1
    if grep -q '^[[:space:]]*Current[[:space:]]*=' "$MAIN" 2>/dev/null; then
        sudo sed -i "s|^[[:space:]]*Current[[:space:]]*=.*|Current=$name|" "$MAIN" || finish 1
    fi

    echo "Done."
    read -rp "Preview it now? [y/N] " answer
    if [[ "$answer" =~ ^[Yy]$ ]]; then
        echo "Close the preview window, or press Ctrl+C here."
        sddm-greeter-qt6 --test-mode --theme "$DEST/$name"
    fi
    finish 0
}

case "${1:-pick}" in
    apply) apply "$2" ;;
    *) pick ;;
esac
