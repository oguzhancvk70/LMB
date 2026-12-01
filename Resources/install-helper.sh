#!/bin/bash
# LMB helper kurulumu: install-helper.sh <ownerUID> [--cli]
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "root gerekli"; exit 1; }
OWNER="${1:?ownerUID gerekli}"
CLI="${2:-}"
RES="$(cd "$(dirname "$0")" && pwd)"
LABEL=com.oguzhancevik.lmb.helper
BIN=/Library/PrivilegedHelperTools/$LABEL
PLIST=/Library/LaunchDaemons/$LABEL.plist
SUP="/Library/Application Support/LMB"

mkdir -p /Library/PrivilegedHelperTools "$SUP" /Library/Logs/LMB
if launchctl print "system/$LABEL" >/dev/null 2>&1; then
  launchctl bootout "system/$LABEL" || true
  sleep 1
fi
install -m 0755 -o root -g wheel "$RES/lmbd" "$BIN"
install -m 0644 -o root -g wheel "$RES/$LABEL.plist" "$PLIST"
install -m 0755 -o root -g wheel "$RES/lmbctl" "$SUP/lmbctl"
install -m 0755 -o root -g wheel "$RES/uninstall-helper.sh" "$SUP/uninstall-helper.sh"
echo "$OWNER" > "$SUP/owner"
chown root:wheel "$SUP/owner"; chmod 0644 "$SUP/owner"
if [ "$CLI" = "--cli" ]; then
  mkdir -p /usr/local/bin
  ln -sf "$SUP/lmbctl" /usr/local/bin/lmbctl
fi
launchctl bootstrap system "$PLIST"
launchctl enable "system/$LABEL"
for _ in $(seq 1 20); do [ -S /var/run/com.oguzhancevik.lmb.sock ] && break; sleep 0.5; done
[ -S /var/run/com.oguzhancevik.lmb.sock ] || { echo "daemon başlamadı"; exit 2; }
echo "LMB helper kuruldu"
