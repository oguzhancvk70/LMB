# LMB · Gerçek Cihaz Test Listesi

Cihaz: MacBook Air M4 · macOS 27.2.1 (26B131). Her madde için tarih + sonuç yazılır.

| # | Test | Nasıl | Sonuç |
|---|---|---|---|
| 1 | Limit tutuyor | Limit 80, fişte bekle; `pmset -g batt` "not charging", yüzde 77–83 | ✅ 2026-12-02: native %80, `pmset` "AC attached; not charging" (pil %95, limitin üstünde şarj yok) |
| 2 | Sailing | Native: Apple ≈%5 düşüşte yeniden başlar. Legacy/Hassas: limit − gap | ⬜ |
| 3 | Top Up | Menü › %100'e doldur; 100'de veya iptalde limit eski değere döner | ✅ 2026-12-02: Apple "Şimdi Tam Şarj Et" ile ~1 dk'da şarj başladı; iptalde ~1 dk'da durdu, limit %80 korundu |
| 4 | Discharge | Limit 60, pil 90 → Limite boşalt; 60'ta adaptör açılır (CHIE çalışıyorsa) | ✅ 2026-12-02: 95 → pil gücü (-517 mA), native geçici 95, LED kapalı; durdurunca AC + native 80 |
| 5 | Uyku/uyanma | Kapak kapat-aç; log'da willSleep → adaptör açık, uyanışta yeniden değerlendirme | ⬜ |
| 6 | Yeniden başlatma | Reboot sonrası `lmbctl status` çalışır, limit korunur | ⬜ |
| 7 | Fişi çek/tak | Mod onBattery ↔ holding/charging anında değişir | ⬜ |
| 8 | Heat | Ağır derleme + şarj; eşik aşılınca log'da "Isı koruması devrede" | ⬜ |
| 9 | LED renkleri | Limitte yeşil / şarjda turuncu / kapalı (Oğuzhan gözle) | ⏳ ACLC yazımı kalıcı (03/04/01 okunuyor); renk gözle teyit bekliyor |
| 10 | Verifier | `lmbctl debug force-verify-fail` → kırmızı ünlem + bildirim + yeniden tarama | ✅ 2026-12-02: force-verify-fail → limitNotEnforced + verifierAlarm olayı + otomatik probe |
| 11 | SafeReset | Ayarlar › Tanılama › Acil Sıfırla → CHIE=00, ACLC=00, native = önceki değer | ✅ 2026-12-02: kaldırmada CHIE=00, ACLC=00, native → 95 (LMB öncesi) |
| 12 | Helper kaldır/yeniden kur | Hakkında › Helper'ı yeniden kur; `uninstall-helper.sh` temiz | ✅ 2026-12-02: kaldırma sonrası dosya/servis yok; yeniden kurulum ok; SIGTERM'de çökme yok |
| 13 | Kalıcı uyarı | Ayarlar'ın 8 sekmesinin hepsinde altta uyarı kutusu (ekran görüntüsü) | ✅ 2026-12-02: 8 sekme ekran dışı render (`LMB --render-tabs`), uyarı her sekmede |
| 14 | 24 saat gözlem | Verifier uyarısı yok | ⬜ |
