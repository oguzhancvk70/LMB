#!/bin/bash
# LMB kaldırma
#   uninstall-helper.sh                 helper'ı kaldır (ayar/geçmiş kalır)
#   uninstall-helper.sh --purge [--user <ad>] [--app <yol>]
#                                       Apple ayarlarını LMB öncesine döndür + tüm kalıntıları sil
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "root gerekli"; exit 1; }
LABEL=com.oguzhancevik.lmb.helper
SUP="/Library/Application Support/LMB"
PURGE=0; USR=""; APP=""
while [ $# -gt 0 ]; do
  case "$1" in
    --purge) PURGE=1 ;;
    --user) USR="${2:-}"; shift ;;
    --app) APP="${2:-}"; shift ;;
  esac
  shift
done

# 1. güvenli varsayılan: CHIE=00, ACLC=00, Apple limiti LMB öncesi değere
CTL=""
for c in "$SUP/lmbctl" "$APP/Contents/Resources/lmbctl"; do [ -x "$c" ] && { CTL="$c"; break; }; done
if [ -n "$CTL" ]; then "$CTL" reset --force || echo "uyarı: reset başarısız"; fi

# 2. servis
if launchctl print "system/$LABEL" >/dev/null 2>&1; then launchctl bootout "system/$LABEL" || true; fi
rm -f "/Library/LaunchDaemons/$LABEL.plist"
rm -f "/Library/PrivilegedHelperTools/$LABEL"
rm -f "/var/run/com.oguzhancevik.lmb.sock"
rm -f "/var/run/com.oguzhancevik.lmb.dirty"
if [ -L /usr/local/bin/lmbctl ]; then rm -f /usr/local/bin/lmbctl; fi

if [ "$PURGE" = 1 ]; then
  # 3. sistem verileri
  for f in config.json config.json.tmp config.dryrun.json config.dryrun.json.tmp history.sqlite history.sqlite-journal owner lmbctl uninstall-helper.sh; do
    rm -f "$SUP/$f"
  done
  rmdir "$SUP" 2>/dev/null || true
  for f in lmbd.log lmbd.log.1 lmbd.log.2 lmbd.stderr.log lmbd.dryrun.log lmbd.dryrun.log.1 lmbd.dryrun.log.2; do
    rm -f "/Library/Logs/LMB/$f"
  done
  rmdir /Library/Logs/LMB 2>/dev/null || true

  # 4. kullanıcı verileri
  if [ -n "$USR" ]; then
    H="$(dscl . -read "/Users/$USR" NFSHomeDirectory | awk '{print $2}')"
    UIDN="$(id -u "$USR")"
    launchctl bootout "gui/$UIDN/com.oguzhancevik.lmb.login" 2>/dev/null || true
    rm -f "$H/Library/LaunchAgents/com.oguzhancevik.lmb.login.plist"
    sudo -u "$USR" defaults delete com.oguzhancevik.lmb 2>/dev/null || true
    rm -f "$H/Library/Preferences/com.oguzhancevik.lmb.plist"
    rm -rf "$H/Library/Caches/com.oguzhancevik.lmb"
    rm -rf "$H/Library/HTTPStorages/com.oguzhancevik.lmb"
    rm -rf "$H/Library/Saved Application State/com.oguzhancevik.lmb.savedState"
    rm -rf "$H/Library/WebKit/com.oguzhancevik.lmb"
  fi

  # 5. uygulama
  if [ -n "$APP" ] && [ -d "$APP" ] && [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Contents/Info.plist" 2>/dev/null)" = "com.oguzhancevik.lmb" ]; then
    rm -rf "$APP"
  fi
fi
echo "LMB kaldırıldı"
