#!/bin/bash
# AlDente / batt / battery kalıntılarını SADECE LİSTELER, hiçbir şey silmez.
# Kullanım: scripts/find_aldente.sh            (AlDente)
#           scripts/find_aldente.sh --others   (batt, battery, Battery Toolkit)
# Tam tarama için sudo ile çalıştır (sistem launchd listesi).
set -uo pipefail
U="${SUDO_USER:-$(id -un)}"
H="$(dscl . -read /Users/"$U" NFSHomeDirectory | awk '{print $2}')"
if [ "${1:-}" = "--others" ]; then
  PAT='batt|battery|chlc|actuallymentor|batterytoolkit|battery-toolkit|mhaeuser'
else
  PAT='aldente|apphousekitchen'
fi
DIRS=(
  /Applications
  /Library/LaunchDaemons /Library/LaunchAgents "$H/Library/LaunchAgents"
  /Library/PrivilegedHelperTools
  "/Library/Application Support" "$H/Library/Application Support"
  "$H/Library/Preferences" /Library/Preferences
  "$H/Library/Caches" "$H/Library/HTTPStorages" "$H/Library/Saved Application State" "$H/Library/WebKit"
  "$H/Library/Containers" "$H/Library/Group Containers"
  /etc/sudoers.d /usr/local/bin /opt/homebrew/bin
)
echo "# Dosyalar"
for d in "${DIRS[@]}"; do
  [ -d "$d" ] || continue
  find "$d" -maxdepth 1 2>/dev/null | grep -i -E "$PAT" | grep -v -i -E 'lmb|com\.apple' | while read -r p; do
    [ "$p" = "$d" ] && continue
    printf '%s\n' "$p"
  done
done
echo "# launchd (kullanıcı)"
sudo -u "$U" launchctl list 2>/dev/null | grep -i -E "$PAT" | grep -v com.apple | awk '{print $3}'
echo "# launchd (sistem)"
if [ "$(id -u)" = 0 ]; then launchctl print system 2>/dev/null | grep -i -E "$PAT" | grep -v -i lmb | sed "s/^[[:space:]]*//" | sort -u
else echo "(sudo ile çalıştırınca listelenir)"; fi
echo "# pkgutil"
pkgutil --pkgs 2>/dev/null | grep -i -E "$PAT"
echo "# Not: Sistem Ayarları › Genel › Giriş Öğeleri ve Uzantılar elle kontrol edilmeli."
