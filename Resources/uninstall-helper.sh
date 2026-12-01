#!/bin/bash
# LMB helper kaldırma: uninstall-helper.sh [--purge]
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "root gerekli"; exit 1; }
LABEL=com.oguzhancevik.lmb.helper
SUP="/Library/Application Support/LMB"
CTL="$SUP/lmbctl"
[ -x "$CTL" ] && "$CTL" reset --force || true
if launchctl print "system/$LABEL" >/dev/null 2>&1; then launchctl bootout "system/$LABEL" || true; fi
rm -f "/Library/LaunchDaemons/$LABEL.plist"
rm -f "/Library/PrivilegedHelperTools/$LABEL"
rm -f "/var/run/com.oguzhancevik.lmb.sock"
rm -f "/var/run/com.oguzhancevik.lmb.dirty"
if [ -L /usr/local/bin/lmbctl ]; then rm -f /usr/local/bin/lmbctl; fi
if [ "${1:-}" = "--purge" ]; then
  rm -f "$SUP/config.json" "$SUP/config.json.tmp" "$SUP/config.dryrun.json" "$SUP/history.sqlite" "$SUP/owner" "$SUP/lmbctl" "$SUP/uninstall-helper.sh"
  rmdir "$SUP" 2>/dev/null || true
  rm -f /Library/Logs/LMB/lmbd.log /Library/Logs/LMB/lmbd.log.1 /Library/Logs/LMB/lmbd.log.2 /Library/Logs/LMB/lmbd.stderr.log /Library/Logs/LMB/lmbd.dryrun.log
  rmdir /Library/Logs/LMB 2>/dev/null || true
fi
echo "LMB helper kaldırıldı"
