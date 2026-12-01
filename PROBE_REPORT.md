# LMB · Faz 0 Tanılama Raporu

- **Cihaz:** MacBook Air M4 · arm64
- **macOS:** 27.2.1 (build 26B131)
- **Tarih:** 2026-12-01
- **Adaptör:** 30W USB-C Power Adapter (MagSafe değil; USB-C)
- **AlDente:** Yetkisiz okumalar sırasında açıktı. Yazma testlerinden (bölüm 3) önce kendi kaldırıcısı + elle temizlikle tamamen kaldırıldı (`aldente_proc.txt`: süreç yok).

## 1. Özet

| Backend | Durum | Kanıt |
|---|---|---|
| NativeLimitBackend (Apple Charge Limit) | ✅ çalışıyor (kullanıcı ve root) | `setMCLLimit:error:` 95 → 85 → 95 (root), 90 → 85 → 90 (kullanıcı). Değer `/var/root/Library/Preferences/com.apple.smartcharging.topoffprotection` › `mclLimitValue`. |
| LegacySMCBackend (`CHTE` / `CH0B`+`CH0C`) | ❌ yok | `CHTE`, `CH0B`, `CH0C`, `CH0I`, `CHWA`: SMC result 132 (anahtar yok). `CH0J`, `CHLS`: 0xe00002c1 (not privileged, yetkisiz okuma). |
| AdapterCutoffBackend (`CHIE`) | ✅ çalışıyor | `CHIE=08` → 8 sn sonra `pmset`: "Now drawing from 'Battery Power' · discharging"; `00` ile geri AC. Native limit aktifken de etkili. |
| LED (`ACLC`) | ✅ çalışıyor (doğrulamasız yazma) | İlk test ❌ görünüyordu; bkz. §3.5. `01` kapalı, `03` yeşil, `04` turuncu, `00` sistem. |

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

## 3. Yetkili testler (sudo · AlDente kaldırılmış · 2026-12-02)

Ham çıktılar: `build/probe/` (git dışı).

### 3.1 Native diff (Sistem Ayarları 95 → 90)
Değişen yalnız root domain'i (`/var/root/Library/Preferences/com.apple.smartcharging.topoffprotection`):
```
mclLimitValue = 95 → 90
mostRecentChargeLimitSetDate güncellendi
chargeLimitTargetSoC = 95 → 90
olay kaydı eklendi: event = Engaged; obcModeOfOperation = 7
```
Kullanıcı domain'i ve `/Library/Preferences` yok. `MCLFeatureState = 1`.
PowerUI XPC yolu (`setMCLLimit:error:`) root ve kullanıcı olarak çalışıyor; `killall PowerUIAgent` gerekmedi.

### 3.2 CHIE
```
anahtar=CHIE orijinal=00 yazılan=08 geri_okunan=08 ok=true geri_yüklendi=true
gözlem (8 sn): Now drawing from 'Battery Power' · 95%; discharging
sonrası: Now drawing from 'AC Power' · 95%; AC attached; not charging
```

### 3.3 ACLC
```
01 → geri okunan farklı (LED: turuncu)
03 → geri okunan farklı (LED: kapalı)
04 → ok (o anki değer; LED: turuncu)
00 → geri okunan farklı (LED: kapalı)
```
Sonuç: ACLC sistem tarafından yönetiliyor, LMB yazamıyor.

### 3.4 Diğer
`CH0J`, `CHLS`, `bfD0/E0/F0` root olarak da 0xe00002c1 (not privileged). `CHTE/CH0B/CH0C/CH0I` yok.

### 3.5 Kurulum sonrası bulgular (2026-12-02)
- `CHIE=08`, pil Apple limitinin **üstündeyken** (ör. limit 80, pil 95) firmware tarafından yok sayılıyor; limit ≥ pil iken çalışıyor. LMB adaptörü keserken Apple limitini geçici olarak pilin üstüne çeker; probe da aynı şekilde yapılır.
- Adaptör kesikken `ExternalConnected`, `AppleRawExternalConnected`, `ExternalChargeCapable` hepsi `false` olur; `AdapterDetails` (Watts, FamilyCode, Name) kalır, `PMUConfiguration` 0'a düşer. LMB fiziksel bağlantıyı `AdapterDetails`'ten okur.
- `ACLC`: doğrulamasız yazınca değer kalıcı (03/04/01/02 0,5 sn aralıkla 4 sn boyunca aynı okundu). Önceki "geri okunan farklı" sonucu yazımdan hemen sonra okumaktan kaynaklanıyordu. `00` yazınca sistem `03` seçiyor. LED backend'i ✅.

## 4. Karar
- Ana limit: **NativeLimitBackend** (80–100, %5 adım).
- **AdapterCutoff**: Discharge, Hassas mod (opt-in), ısı acil durumu, kalibrasyon adım 3.
- **LED**: limitte yeşil / şarjda turuncu / deşarjda kapalı (5 sn'de bir yeniden yazılır).
- **LegacySMC**: devre dışı; her macOS build değişiminde yeniden taranır.
