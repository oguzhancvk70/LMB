#!/bin/bash
# Faz 2 doğrulaması: sudo scripts/dryrun_check.sh  (SMC'ye ve Apple limitine yazmaz)
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile çalıştır: sudo $0"; exit 1; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
D="$ROOT/.build/debug"; OUT="$ROOT/build/dryrun"; USR="${SUDO_USER:-$(stat -f %Su /dev/console)}"
mkdir -p "$OUT"
[ -x "$D/lmbd" ] || { echo "Önce: swift build"; exit 1; }
launchctl print system/com.oguzhancevik.lmb.helper >/dev/null 2>&1 && { echo "Gerçek helper kurulu; dry-run atlandı"; exit 1; }
"$D/lmbd" --dry-run > "$OUT/lmbd.txt" 2>&1 &
PID=$!
for _ in $(seq 1 20); do [ -S /var/run/com.oguzhancevik.lmb.sock ] && break; sleep 0.5; done
sleep 2
{ echo "== status (kullanıcı $USR)"; sudo -u "$USR" "$D/lmbctl" status
  echo "== probe"; "$D/lmbctl" probe
  echo "== limit 77"; sudo -u "$USR" "$D/lmbctl" limit 77 | grep -E '"(mode|nativeLimit|reason|target)"'
  echo "== force-verify-fail"; "$D/lmbctl" debug force-verify-fail | grep -E '"verifier"'
  echo "== limit 80"; sudo -u "$USR" "$D/lmbctl" limit 80 | grep -E '"(nativeLimit|target)"'
  echo "== logs"; "$D/lmbctl" logs 40; } > "$OUT/ctl.txt" 2>&1
kill -TERM $PID; wait $PID 2>/dev/null
echo "== çıkış kodu: $?" >> "$OUT/ctl.txt"
rm -f "/Library/Application Support/LMB/config.dryrun.json"
chown -R "$USR" "$OUT"
grep -c '"ok"' "$OUT/ctl.txt" >/dev/null; echo "Bitti. Çıktılar: $OUT"
