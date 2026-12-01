#!/bin/bash
# Tek yetki penceresi: helper kaldır (test) → temizlik doğrula → yeniden kur
set -uo pipefail
USR="$1"; UIDN="$2"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$ROOT/build/root_setup2.log"
exec > "$LOG" 2>&1
RES=/Applications/LMB.app/Contents/Resources
echo "== $(date) helper kaldırma testi"
"/Library/Application Support/LMB/uninstall-helper.sh"
echo "-- kalan:"; ls /Library/PrivilegedHelperTools /Library/LaunchDaemons | grep -i lmb || echo "(yok)"
launchctl print system/com.oguzhancevik.lmb.helper >/dev/null 2>&1 && echo "servis hâlâ var" || echo "servis yok"
"$RES/lmbctl" smc-dump | grep -E '^(CHIE|ACLC)'
"$RES/lmbctl" native | tail -3
echo "== yeniden kurulum"
"$RES/install-helper.sh" "$UIDN" --cli
echo "== bitti rc=$?"
chown -R "$USR" "$ROOT/build"
