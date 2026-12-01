# LMB — Love My Battery

Menü çubuğunda çalışan pil koruma uygulaması. Şarjı seçtiğin limitte tutar. Yalnızca kişisel kullanım için, bu Mac'e (MacBook Air M4, macOS 27.2.1) yazıldı.

## Nasıl çalışır
- **LMB.app**: menü çubuğu + Ayarlar.
- **lmbd**: root olarak çalışan arka plan servisi (`/Library/PrivilegedHelperTools/com.oguzhancevik.lmb.helper`).
- **lmbctl**: komut satırı (`status`, `probe`, `reset`, `limit 80`, `logs`…).

Şarj kontrolü birden fazla yöntemle yapılır; açılışta ve her macOS güncellemesinde hangisinin çalıştığı test edilir:
1. **Apple Şarj Limiti** (native, %80–100, %5 adım). Mac adaptörden çalışır, uykuda da geçerli.
2. **Klasik SMC** (`CHTE`/`CH0B`). macOS 27'de yok.
3. **Adaptör kesme** (`CHIE`). Sadece deşarj, Hassas mod ve ısı acil durumu için; varsayılan kapalı. Gerçek mini döngü oluşturur.

## Kurulum
1. `build/LMB-1.0.0.dmg` aç, `LMB.app`'i `Applications`'a sürükle.
2. İlk açılışta Gatekeeper uyarısı çıkarsa: Sistem Ayarları › Gizlilik ve Güvenlik › **Yine de Aç**, ya da `xattr -dr com.apple.quarantine /Applications/LMB.app`.
3. Sihirbaz: Optimize Edilmiş Şarj'ı kapat → **Helper'ı Kur** (şifre sorar) → tarama sonucu → limit.

## Kullanım
- Menü: limit kaydırıcısı, **%100'e doldur** (Top Up, 12 saatte kendiliğinden biter), **Limite boşalt**, **Kalibrasyon**.
- Ayarlar: Genel, Şarj, Koruma, Kalibrasyon, Zamanlama, İstatistik, Tanılama, Hakkında.
- Limit Sistem Ayarları'ndaki Şarj Limiti ile senkrondur; oradan değiştirirsen LMB de alır.

## Acil sıfırlama
- Ayarlar › Tanılama › **Acil Sıfırla**, ya da terminalde `lmbctl reset`.
- Daemon yanıt vermiyorsa: `sudo "/Library/Application Support/LMB/lmbctl" reset --force`.
- Güvenli varsayılan: adaptör açık (`CHIE=00`), şarj serbest, LED otomatik (`ACLC=00`), Apple limiti LMB'den önceki değerine.

## macOS güncellemesinden sonra
1. Açılışta otomatik yeniden tarama yapılır, sonuç bildirim olarak gelir.
2. Terslik varsa (limit tutmuyor, %100'e gidiyor, LED yanlış): Ayarlar › Tanılama › **Yeniden Tara**.
3. Hâlâ tutmuyorsa Apple kontrolleri değiştirmiştir; LMB'nin yamalanması gerekir. O zamana kadar **Acil Sıfırla** ile güvenli moda al ve Sistem Ayarları › Pil › Şarj Limiti'ni elle kullan.
4. Tanılama › **Tanılama raporunu dışa aktar** ile rapor al.

## Kaldırma
- Ayarlar › Hakkında › **LMB'yi tamamen kaldır**: adaptör (`CHIE=00`) ve LED (`ACLC=00`) sistem varsayılanına, Apple Şarj Limiti LMB kurulmadan önceki değerine döner; helper, LaunchDaemon, ayarlar, geçmiş, loglar, giriş öğesi, tercih/önbellek dosyaları ve `LMB.app` silinir.
- **Sadece helper'ı kaldır**: servis durur ve güvenli varsayılana döner, ayarlar kalır.
- Uygulama yoksa terminalden: `sudo "/Library/Application Support/LMB/uninstall-helper.sh" --purge --user "$USER" --app /Applications/LMB.app`

## Geliştirme
```
swift build          # debug
swift test           # ChargeEngine / Verifier / Scheduler testleri
sudo .build/debug/lmbd --dry-run   # SMC'ye yazmadan kararları logla
scripts/build.sh && scripts/make_dmg.sh
sudo scripts/probe.sh              # Faz 0 tanılama
scripts/find_aldente.sh            # AlDente kalıntılarını listeler (silmez)
```
Dosyalar: config `/Library/Application Support/LMB/config.json`, geçmiş `history.sqlite`, log `/Library/Logs/LMB/lmbd.log`, soket `/var/run/com.oguzhancevik.lmb.sock`.
