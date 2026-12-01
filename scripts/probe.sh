#!/bin/bash
# Faz 0 tanılama — sudo ile çalıştır: sudo scripts/probe.sh
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile çalıştır: sudo $0"; exit 1; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CTL="$ROOT/.build/debug/lmbctl"
OUT="$ROOT/build/probe"
USR="${SUDO_USER:-$(stat -f %Su /dev/console)}"
mkdir -p "$OUT"
[ -x "$CTL" ] || { echo "Önce: swift build --product lmbctl"; exit 1; }
ask() { read -r -p "$1 " REPLY; echo "$1 → $REPLY" >> "$OUT/answers.txt"; }
: > "$OUT/answers.txt"

echo "== 1. AlDente kontrolü"
if pgrep -f AlDente.app >/dev/null; then
  echo "AlDente çalışıyor. AlDente'de limiti %100 yap, 30 sn bekle, uygulamadan çık."
  ask "Yaptın mı? (e/h)"
fi
{ pgrep -lf -i aldente || echo "AlDente süreci yok"; } > "$OUT/aldente_proc.txt"

echo "== 2. Sistem bilgisi"
{ sw_vers; sysctl -n kern.osversion; uname -m; } > "$OUT/system.txt"
ioreg -rn AppleSmartBattery > "$OUT/ioreg.txt"
pmset -g batt > "$OUT/pmset_before.txt"
system_profiler SPPowerDataType > "$OUT/system_profiler.txt" 2>&1

echo "== 3. SMC dökümü"
"$CTL" smc-dump --all > "$OUT/smc_all.txt"
"$CTL" smc-dump > "$OUT/smc_filtered.txt"

echo "== 4. Native limit (PowerUI)"
{ echo "--- root"; "$CTL" native; "$CTL" native-test; echo "--- $USR"; sudo -u "$USR" "$CTL" native; } > "$OUT/native.txt" 2>&1
cat "$OUT/native.txt"

echo "== 5. Native diff (tercih dosyaları)"
D=com.apple.smartcharging.topoffprotection
snap() {
  { echo "--- user"; sudo -u "$USR" defaults read "$D" 2>&1
    echo "--- /Library"; defaults read "/Library/Preferences/$D" 2>&1
    echo "--- /var/root"; defaults read "/var/root/Library/Preferences/$D" 2>&1
    echo "--- PowerUI client"; "$CTL" native; } > "$1"
}
snap "$OUT/native_prefs_before.txt"
echo "Sistem Ayarları › Pil › Şarj (i) › Şarj Limiti'ni bir kademe değiştir (ör. 90 → 85)."
ask "Değiştirdin mi? Yeni değer kaç?"
sleep 2
snap "$OUT/native_prefs_after.txt"
diff "$OUT/native_prefs_before.txt" "$OUT/native_prefs_after.txt" > "$OUT/native_prefs_diff.txt"
cat "$OUT/native_prefs_diff.txt"
ask "Şimdi Şarj Limiti'ni eski değerine geri al. Geri aldın mı? (e/h)"

echo "== 6. CHIE (adaptör kesme) geri alınabilir test — 8 sn"
"$CTL" smc-test CHIE 08 --hold 8 | tee "$OUT/chie_test.txt"
pmset -g batt >> "$OUT/chie_test.txt"

echo "== 7. ACLC (MagSafe LED) geri alınabilir test — her değer 6 sn, LED'e bak"
: > "$OUT/aclc_test.txt"
for v in 01 03 04 00; do
  echo "ACLC=$v yazılıyor…"
  "$CTL" smc-test ACLC "$v" --hold 6 | tee -a "$OUT/aclc_test.txt"
  ask "ACLC=$v sırasında LED rengi neydi? (kapalı/yeşil/turuncu/değişmedi)"
done

pmset -g batt > "$OUT/pmset_after.txt"
"$CTL" smc-dump > "$OUT/smc_filtered_after.txt"
chown -R "$USR" "$OUT"
echo "Bitti. Çıktılar: $OUT"
