# LMB · Faz 0 Tanılama Raporu

- **Cihaz:** MacBook Air M4 · arm64
- **macOS:** 27.2.1 (build 26B131)
- **Tarih:** 2026-12-01
- **Adaptör:** 30W USB-C Power Adapter (MagSafe değil; USB-C)
- **AlDente:** Kurulu ve çalışıyor (`AlDente.app` + `com.apphousekitchen.aldente-pro.helper`). Yetkisiz okumalar sırasında açıktı. Yazma testleri (bölüm 3) AlDente kapatıldıktan sonra yapılacak.

## 1. Özet

| Backend | Durum | Kanıt |
|---|---|---|
| NativeLimitBackend (Apple Charge Limit) | ✅ çalışıyor (kullanıcı olarak) | `PowerUISmartChargeClient.setMCLLimit:error:` ile 90 → 85 yazıldı, `getMCLLimitWithError:` 85 okudu, 90'a geri yüklendi. Root olarak test: bölüm 3. |
| LegacySMCBackend (`CHTE` / `CH0B`+`CH0C`) | ❌ yok | `CHTE`, `CH0B`, `CH0C`, `CH0I`, `CHWA`: SMC result 132 (anahtar yok). `CH0J`, `CHLS`: 0xe00002c1 (not privileged, yetkisiz okuma). |
| AdapterCutoffBackend (`CHIE`) | ⏳ var, yazma testi bekliyor | `CHIE` 1 byte `hex_`, değer `00`. |
| LED (`ACLC`) | ⏳ var, yazma testi bekliyor | `ACLC` 1 byte `ui8`, değer `02` (AlDente açıkken). |

## 2. Yetkisiz okumalar (kanıt)

### 2.1 Native limit (PowerUI.framework, private)
```
isMCLSupported            true
isMCLCurrentlyEnabled:    1
getMCLLimitWithError:     90        (dönüş tipi uint8)
currentChargeLimit:       100
availableChargeLimits     [80, 85, 90, 95, 100]
setMCLLimit:error: 85  → true, okunan 85 → geri 90 → okunan 90
```
- `defaults read com.apple.smartcharging.topoffprotection` (kullanıcı) ve `/Library/Preferences/...`: domain yok. Değer PowerUIAgent (root) tarafında tutuluyor; root domain (`/var/root/...`) sudo ile okunacak.
- Battery Toolkit macos27 fork'u yazmayı root olarak `CFPreferencesSetAppValue(mclLimitValue)` + Darwin bildirimi `com.apple.smartcharging.defaultschanged` ile yapıyor. LMB bunu **yedek yol** olarak tutuyor; birincil yol XPC istemcisi (`setMCLLimit:error:`), çünkü sudo'suz çalıştı.
- `setMCLLimit:` 80 altında çöküyor (actuallymentor/battery PR #480). LMB 80 altını asla bu yola göndermiyor.

### 2.2 SMC (seçilmiş anahtarlar, `lmbctl smc-dump`)
```
toplam anahtar: 2267
CHIE  1 hex_ 00
ACLC  1 ui8  02
CHTE  -  -   result 132 (yok)
CH0B  -  -   result 132 (yok)
CH0C  -  -   result 132 (yok)
CH0I  -  -   result 132 (yok)
CH0J  -  -   0xe00002c1 (not privileged)
CHLS  -  -   0xe00002c1
bfD0/bfE0/bfF0  0xe00002c1
CHSL  64 hex_  boyut 0 (yer tutucu)
TB0T  4 flt  9899b141  → 22.2 °C (little-endian float)
B0AT  2 ui16 8a0b      → 2954 = 295.4 K → 22.3 °C (desikelvin)
```
Tam döküm: `build/probe/smc_all.txt` (sudo probe sonrası).

### 2.3 Sıcaklık birimi
`AppleSmartBattery` bu build'de üst seviyede `Temperature` / `VirtualTemperature` **vermiyor**. LMB sıcaklığı SMC `TB0T` (float, °C) anahtarından okur, yedek `B0AT` (desikelvin). `ioreg` bir gün `Temperature` dönerse santi-°C olarak kullanılır.

### 2.4 Pil (ioreg)
`CurrentCapacity 90`, `AppleRawCurrentCapacity 3682`, `AppleRawMaxCapacity 4143`, `DesignCapacity 4629` (sağlık ≈ %89.5), `CycleCount 48`, `ExternalConnected Yes`, `IsCharging No`, `NotChargingReason 16777216`.
Sistem gücü: `PowerTelemetryData.SystemPowerIn` (mW).

## 3. Yetkili testler (sudo · AlDente kapalıyken)

> `sudo scripts/probe.sh` ile doldurulacak: CHIE 08 yazma → `pmset -g batt` "Battery Power" mı, ACLC 01/03/04 renkleri, native root yazma, tercih dosyası diff'i.

_(bekliyor)_
