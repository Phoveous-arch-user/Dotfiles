#!/usr/bin/env bash
# Installs packages and SDDM themes. Safe to run again.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> Official packages"
sudo pacman -Syu --needed git base-devel || exit 1
# skip hardware-specific packages from the old PC
wanted=$(grep -vE '^(intel-ucode|amd-ucode|nvidia.*|xf86-video-.*)$' "$REPO/packages.txt" | sort)
available=$(pacman -Slq | sort)
sudo pacman -S --needed $(comm -12 <(echo "$wanted") <(echo "$available"))
missing=$(comm -23 <(echo "$wanted") <(echo "$available"))
[[ -n $missing ]] && printf 'Not found in the repos (multilib off?):\n%s\n' "$missing"
if grep -q AuthenticAMD /proc/cpuinfo; then sudo pacman -S --needed amd-ucode
else sudo pacman -S --needed intel-ucode; fi

echo "==> AUR packages"
if ! command -v yay >/dev/null; then
    tmp=$(mktemp -d)
    git clone https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin" && (cd "$tmp/yay-bin" && makepkg -si)
fi
for p in $(grep -vE '^(yay-bin|yay-bin-debug|rockyou)$' "$REPO/aur-packages.txt"); do
    yay -S --needed "$p" || echo "FAILED: $p"
done

echo "==> SDDM themes"
[[ -d ~/qylock ]] || git clone --depth 1 --filter=blob:none --sparse https://github.com/Darkkal44/qylock ~/qylock
sudo mkdir -p /usr/share/sddm/themes
while read -r t; do
    if git -C ~/qylock sparse-checkout add "themes/$t" && [[ -f ~/qylock/themes/$t/Main.qml ]]; then
        [[ -d /usr/share/sddm/themes/$t ]] || sudo cp -r ~/qylock/themes/"$t" /usr/share/sddm/themes/
    else
        echo "FAILED theme: $t"
    fi
done < "$REPO/sddm/themes.txt"
sudo python3 "$REPO/sddm/keyboard-all.py"

sudo systemctl enable sddm NetworkManager bluetooth
