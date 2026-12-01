# LMB · Gerçek Cihaz Test Listesi

Cihaz: MacBook Air M4 · macOS 27.2.1 (26B131). Her madde için tarih + sonuç yazılır.

| # | Test | Nasıl | Sonuç |
|---|---|---|---|
| 1 | Limit tutuyor | Limit 80, fişte bekle; `pmset -g batt` "not charging", yüzde 77–83 | ⬜ |
| 2 | Sailing | Native: Apple ≈%5 düşüşte yeniden başlar. Legacy/Hassas: limit − gap | ⬜ |
| 3 | Top Up | Menü › %100'e doldur; 100'de veya iptalde limit eski değere döner | ⬜ |
| 4 | Discharge | Limit 60, pil 90 → Limite boşalt; 60'ta adaptör açılır (CHIE çalışıyorsa) | ⬜ |
| 5 | Uyku/uyanma | Kapak kapat-aç; log'da willSleep → adaptör açık, uyanışta yeniden değerlendirme | ⬜ |
| 6 | Yeniden başlatma | Reboot sonrası `lmbctl status` çalışır, limit korunur | ⬜ |
| 7 | Fişi çek/tak | Mod onBattery ↔ holding/charging anında değişir | ⬜ |
| 8 | Heat | Ağır derleme + şarj; eşik aşılınca log'da "Isı koruması devrede" | ⬜ |
| 9 | LED renkleri | Limitte yeşil / şarjda turuncu / kapalı (Oğuzhan gözle) | ⬜ |
| 10 | Verifier | `lmbctl debug force-verify-fail` → kırmızı ünlem + bildirim + yeniden tarama | ⬜ |
| 11 | SafeReset | Ayarlar › Tanılama › Acil Sıfırla → CHIE=00, ACLC=00, native = önceki değer | ⬜ |
| 12 | Helper kaldır/yeniden kur | Hakkında › Helper'ı yeniden kur; `uninstall-helper.sh` temiz | ⬜ |
| 13 | Kalıcı uyarı | Ayarlar'ın 8 sekmesinin hepsinde altta uyarı kutusu (ekran görüntüsü) | ⬜ |
| 14 | 24 saat gözlem | Verifier uyarısı yok | ⬜ |
