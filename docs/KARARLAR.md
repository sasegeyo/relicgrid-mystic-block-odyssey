# RelicGrid: karar kayıtları

Proje sahiplerinin (sasegeyo ve baranata) aldığı bütün kararlar burada toplandı. Kararların hangi iş sırasında ve neden alındığını [`docs/YAPILANLAR.md`](YAPILANLAR.md) anlatıyor. Kararlar başka belgelere
dağılmıştı; ayrıntı için her maddenin yanında kaynak belge var.

**Ajanlar için:**
- Bölüm 1 ve 2'deki kararları bozma.
- Bölüm 3'tekileri onay gelmeden uygulama.
- Yeni bir karar alındığında buraya tarihiyle ekle.

Son güncelleme: 8 Aralık 2026.

---

## 1. Alınmış kararlar (uygulandı, bozma)

### Reklam
| Karar | Tarih | Kaynak |
|---|---|---|
| Canlandırma yalnızca ödüllü reklamla; VIP ve NO ADS dahil. Altınla canlandırma yok | Kasım 2026 | YAPILACAKLAR 0.4 |
| Reklam sıklığı "reklam baskısı" ile belirlenir: oynama süresi, biten tepsi ve temizlenen satır. Sabit süre ya da "her N oyunda bir" kuralı yok, çünkü oyunlar 40 dakikadan uzun sürebiliyor | 28 Kasım 2026 | YAPILACAKLAR 0.1 |
| Oyun ortası reklam bütün modlarda açık, sonsuz modlar dahil. Dört kez kapatıldı, dört kez geri açıldı | Kasım 2026 | YAPILACAKLAR 0.8 |
| Ödüllü teklif reddedilince hemen ardından zorunlu reklam yok | 28 Kasım 2026 | YAPILACAKLAR 0.2 |
| Rekor bölgesinde ve büyük komboda reklam yok | Kasım 2026 | YAPILACAKLAR 0.3 |
| Oyun ortası reklam: atlanabilir normal reklam, ardından Hediye Çarkı. "Hediyeli reklam" denmez. Önünde bilgi ekranı ve "Hayır, teşekkürler" düğmesi kalır (AdMob rewarded interstitial kuralı) | 7 Aralık 2026 | KARAR_15_16 15.8 |
| Reklam Yolu: izlenen bütün reklamlar sayılır; belli sayılarda kalıcı ödül açılır (ileride tema ve kaplama da olabilir) | Kasım–Aralık 2026 | YAPILACAKLAR 0.12, TEMA_FIKIRLERI |
| Reklam izletmeye dayalı günlük görev yok | Kasım 2026 | YAPILACAKLAR 0.7 |

### Ekonomi ve satın alma
| Karar | Tarih | Kaynak |
|---|---|---|
| Altın paketleri 1200 / 4000 / 12000. Fiyat etiketleri ve SKU adları aynı kaldı | 7 Aralık 2026 | KARAR_15_16 15.4 |
| **VIP** (`relicgrid_vip`), kalıcı ürün: oyun ortası reklam yok, Reklam Yolu'nun bütün ödülleri açılır, her gün 1 VIP Çarkı. VIP Çarkı'nın değeri hediye çarkının yaklaşık 4,3 katı. NO ADS tek başına yetmiyordu. Ucuz NO ADS mağazada kalır, VIP alan oyuncuda gizlenir | 7 Aralık 2026 | KARAR_15_16 15.5 |
| Bedava güçlendirici tavanı tür başına 5. Taşan her biri 30 altın olur. Mağazadan alınanlar tavansız | 7 Aralık 2026 | KARAR_15_16 15.1 |
| Hediye Çarkı'nda güçlendirici payı %46'dan %30'a indi; aradaki pay altına geçti | 7 Aralık 2026 | KARAR_15_16 15.2 |
| Çark oranları oyuncuya gösterilir (Hediye Çarkı'nda ORANLAR, VIP kartında oran düğmesi) | 7–8 Aralık 2026 | PUANLAMA_5 madde 1 |
| Sezon Kartı kademe başına **650 XP**: "28 gün yapmayalım, çabuk bitsin". Bir kez 1150'ye çıkarılmıştı, geri alındı | 7 Aralık 2026 | KARAR_15_16 15.6 |
| Premium kartta zaten sahip olunan tema yerine temanın fiyatı kadar altın verilir (bedava temada 1000). Sezonun son 5 gününde satın almadan önce uyarı çıkar | 7 Aralık 2026 | KARAR_15_16 15.7 |
| Fiyat, ödül miktarı, reklam sıklığı, A/B değeri ve zorluk eğrisi onaysız değişmez | Sürekli | YOL_HARITASI |
| A/B atamaları rastgele kalır; kazanan gerçek veriyle seçilir | Sürekli | YAPILACAKLAR 0.14 |

### Oynanış
| Karar | Tarih | Kaynak |
|---|---|---|
| Engeller (buz, çatlak taş, mühür vb.) bütün modlardan kaldırıldı | 6 Aralık 2026 | KARAR_12B |
| Merdiven ve çapraz parçalar (`steps_5`, `diag_*`) kaldırıldı | 6 Aralık 2026 | KARAR_12B |
| Macera hedefleri karışık: puan hedefi, satır hedefi, mücevher toplama. Mücevher ve rün görünümü bize özgü | 6 Aralık 2026 | KARAR_12B |
| Günlük 3 yıldız sıkılaştırılmaz. Oyuncu 3 yıldızı alabilmeli | 7 Aralık 2026 | KARAR_15_16 16.1 |
| Komboda kopma kuralı yok; kombo tavansız. Sonsuz modlarda puan çarpanı da tavansız (A/B'de yalnızca artış hızı farklı). Altın ve lig ödülleri tavanlı | 7 Aralık 2026 | KARAR_15_16 16.3 |
| Parça dağıtımı adil: her set verilmeden denenir, bilerek imkânsız set verilmez. Gizli haksızlık yok | Kasım 2026 | YAPILACAKLAR 0.5, 0.10 |
| Zorluk oyuncuya gösterilmez | Sürekli | |
| "Güçlendirici kullan" diye takılan ekran kaldırıldı ve geri gelmez | Kasım 2026 | YAPILACAKLAR 0.6 |
| Sürükleme 1:1 (`DRAG_SENSITIVITY = 1.0`) | Kasım 2026 | YAPILACAKLAR 0.13 |
| **Macera'da kaybedilebilir bölümler:** 30. bölümden itibaren hamle sınırı var. Hamle bitince bölüm kaybedilir; ödüllü reklamla +5 hamle alınabilir. Kalan hamle oyun ekranında görünür | 8 Aralık 2026 | PUANLAMA_5 madde 2, PUANLAMA_6 |
| **Patron bölümleri:** 40. bölümden itibaren 10 bölümde bir. Tahtanın bir kısmı önceden dolu başlar, hamle sınırı %10 daha geniştir. Haritada kırmızı "PATRON" yazısıyla görünür | 8 Aralık 2026 | PUANLAMA_6 |
| **Tahta temizleme anları:** tahta azken tepsi bazen tahtayı tamamen temizleyebilecek parçalar sunar. Hiçbir zaman zorla yapılmaz | 8 Aralık 2026 | PUANLAMA_5 madde 3, PUANLAMA_6 |
| **Mücevher kötü şans koruması:** 5 parça üst üste mücevhersiz gelirse sıradaki mücevherli gelir | 8 Aralık 2026 | PUANLAMA_6 |

### Görünüm ve içerik
| Karar | Tarih | Kaynak |
|---|---|---|
| Varsayılan taş stili C (Kesme taş). B (Dolgun) ve A (Klasik rün) mağazada satın alınabilir taş kaplaması olacak (Grup 22) | 7 Aralık 2026 | TEMA_FIKIRLERI |
| Başka bir oyunun adı, karakteri, görseli ya da müziği kopyalanmaz | Sürekli | |
| Ses için Epidemic Sound kullanılmaz | Sürekli | |
| Kullanıcı verisi gizli: analitiğe kişisel bilgi gönderilmez | Sürekli | |
| Depoya imzalama anahtarı ve kod içine gerçek AdMob kimliği konmaz | Sürekli | |

## 2. Reddedilen öneriler (tekrar önerme)

| Öneri | Neden reddedildi | Tarih |
|---|---|---|
| Günlük 3 yıldızı zorlaştırmak | 3 yıldız yapmak oyunu sevdiriyor | 7 Aralık 2026 |
| Kombo zinciri ara sıra kopsun, kombo puanına tavan konsun | Oyun kombo fırsatı versin; yüksek puan sorun değil, ekonomi bozulursa ekonomi düzeltilir | 7 Aralık 2026 |
| Sabit aralıklı ya da oyun sayısına bağlı reklam | Oyunlar uzun; baskı sistemi daha adil | 28 Kasım 2026 |
| Sonsuz modlarda oyun ortası reklamı kapatmak | Gelir kararı; sıklık tablodan ayarlanır | Kasım 2026 |
| Altınla canlandırma | Canlandırma yalnızca ödüllü reklamla | Kasım 2026 |
| Reklam değerine göre oyuncuyu gizlice zora sokmak ("ölümcül bulmaca") | Gizli haksızlık yok | Kasım 2026 |
| Sezon Kartı'nı 28 güne yaymak (1150 XP) | Kart çabuk bitsin | 7 Aralık 2026 |
| Reklam sonrası hediyeye "hediyeli reklam" demek | Bu normal, atlanabilir bir reklam; hediye sonra veriliyor | 7 Aralık 2026 |

## 3. Proje sahiplerinin onayını bekleyenler

Bunlar önerilerdir. **Onay gelmeden uygulanmaz.** Ayrıntı ve ölçümler `docs/PUANLAMA_6.md` ve `docs/PUANLAMA_5.md` içinde.

| # | Konu | Bugün | Öneri |
|---|---|---|---|
| B1 | Reklam gelmeyince (no-fill) hediye ekranı bir sonraki tepside yine soruluyor | Baskı sıfırlanmıyor | Reklam gelmediğinde de baskı sıfırlansın |
| B2 | 8. günden sonra reklam sıklığı yaklaşık 2,3 dakikada bir | Eşik 250, `ad_freq` B kolu 0,8 | Eşik 280, B kolu 1,1 |
| B3 | `gift_intro` B kolunda geri sayım 3 saniye | A: 5 sn, B: 3 sn | B de en az 5 saniye (AdMob için güvenli) |
| B4 | ~~Altın birikiyor~~ | **Uygulandı (13 Ara 2026, sahip onayı):** 1–2 satır 0, 3+ satır +1, sonsuz tavan 20, Macera `3+2*yıldız`, Günlük 10, taşma 5, görevler 2–10, Sezon Kartı ücretsiz 5–30 / 100–250 & premium 15–65 / 300–500, Günlük Çark (5–35) eklendi, VIP Çarkı (60–400, ~4,4× değer + VIP özel animasyonları) | Pazar paketlerini (1200/4000/12000) ve VIP ayrıcalığını anlamlı kılar |
| B5 | Başlangıç paketinde sabit "₺49,99" yazısı | Play'den fiyat gelmese de yazıyor | Gerçek fiyat gelene kadar düğme gizlensin |
| B6 | Çarktaki altın ödülüne gelir bonusu ekleniyor | Çark yazandan biraz fazla altın veriyor (`GiftWheel.reward_of` `coins_apply_bonus` vermiyor) | Ya çarkta toplam yazsın ya bonus eklenmesin |
| B7 | İlk 140 Macera bölümünde yıldız almak kolay | `LevelGenerator.PAR_SLACK_EARLY = 1.3` | Biraz sıkılaştırmak (Günlük'e dokunmadan) |
| B8 | VIP fiyatı ve Play Console ürünü (`relicgrid_vip`) | Belirlenmedi | Proje sahiplerinin kararı |
| B9 | Taş kaplamaları ve tema fiyatları (Grup 22, 15.3) | Tasarım notu hazır | `docs/TEMA_FIKIRLERI.md` |
| B10 | ~~Özel Sonsuz'da 200. hamle duvarı (16.5)~~ | **Kapandı:** ölçüldü, duvar yok (30 oyun, ortanca 239 hamle, PR #17) | Karar gerekmiyor |
| B11 | Sezon Kartı'na 1/3/5 gün ek süre satışı | Fikir | Karar yok |

## 4. Yayından önce yapılacak büyük işler (karar değil, iş)

Kod tarafındaki arka uçlar Antigravity'nin Grup 19 ve 21 işiyle `main`'de. Kalan işler gerçek cihaz ve eklenti tarafında:

1. **AdMob eklentisi:** başlatma, önceden yükleme, "reklam hazır mı" kontrolü. `AdManager.show_rewarded`'ın geri çağrısı her durumda tam bir kez çalışmalı.
2. **Play Billing Library 8:** bekleyen ödemeler ve satın alma onayı (acknowledge).
3. **Firebase:** otomatik veri toplama ancak KVKK onayından sonra açılır. Veri güvenliği formu buna göre doldurulur.
4. **Release:** release derlemesi, imzalama (anahtar depo dışında), mağaza sayfası.
5. **Cihaz testi:** gerçek telefonda test (`docs/CIHAZ_TESTI.md`).

Görev dağılımı: 1–5 Antigravity (`docs/ANTIGRAVITY_GOREVLERI.md`). Oyun içi işler ve iç değerlendirme turları Claude.
