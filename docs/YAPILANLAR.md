# RelicGrid: Baran ve Claude'un yaptıkları (28 Kasım – 8 Aralık 2026)

Bu belge, Baran'ın (baranata) Claude ile birlikte oyunda yaptığı bütün işleri ve bu işler sırasında verilen kararları
sırasıyla anlatıyor. Amaç şu: başka bir yapay zekâ (örneğin Antigravity) ya da sasegeyo projeye baktığında,
**neyin neden böyle olduğunu** buradan görebilsin ve bilmeden geri almasın.

- **Kurallar ve çalışma şekli:** [`AGENTS.md`](../AGENTS.md)
- **Bütün kararlar tek tabloda** (alınan, reddedilen, onay bekleyen): [`docs/KARARLAR.md`](KARARLAR.md)
- **Bu belge:** işlerin hikâyesi. Hangi PR'da ne yapıldı ve o sırada ne karar verildi.

Kısaca: 17 PR'ın 11'i Baran ve Claude'dan, 6'sı sasegeyo ve Antigravity'den (18a, 18b, 19, 21, 17 ve çoklu dokunma).
Testler 0'dan **854**'e çıktı. Oyunun neredeyse her parçası en az bir kez elden geçti.

---

## Zaman çizelgesi

| PR | Tarih | Kim | Konu |
|---|---|---|---|
| #1 | 28 Kas | Baran + Claude | Ekran oranı, sürükleme, kayıt ve ödül hataları |
| #2 | 28 Kas | Baran + Claude | Canlandırma, sezon kartı, yeni reklam sistemi, yeni arayüz, günlük görevler, YAPILACAKLAR.md |
| #3 | 29 Kas | Baran + Claude | Sezon kartı: 50 kademe, büyük ödüller, sade ekran |
| #4 | 30 Kas | Baran + Claude | Hamur teması, yeni ekranlar, öğretici, oyun ortası reklamların geri gelmesi |
| #5 | 6 Ara | Baran + Claude | Adil dağıtım, kombo, Macera bölgeleri, 1:1 sürükleme, Reklam Yolu, başlangıç paketi, A/B, Grup 5–11 |
| #6 | 7 Ara | Baran + Claude | Grup 12: test yalıtımı, tek komutla bütün testler, kalan hatalar |
| #7 | 7 Ara | sasegeyo + Antigravity | Grup 18a: Türkçe font |
| #8 | 7 Ara | sasegeyo + Antigravity | Grup 17: geri dönüş, lig koruması, deneme haftası |
| #9 | 7 Ara | sasegeyo + Antigravity | Grup 19: UMP/KVKK, AdMob ve Play Billing arka uçları |
| #10 | 7 Ara | sasegeyo + Antigravity | Grup 18b: TR/EN dil karışıklığı |
| #11 | 7 Ara | sasegeyo + Antigravity | Grup 21: imzalı AAB, release CI, mağaza taslağı |
| #12 | 7 Ara | sasegeyo + Antigravity | Çoklu dokunma |
| #13 | 7 Ara | Baran + Claude | Grup 12b: engeller kalktı, yeni Macera hedefleri, mücevherler |
| #14 | 7 Ara | Baran + Claude | Grup 13: performans (arka plan kaydı, sahne önceden yükleme) |
| #15 | 7 Ara | Baran + Claude | Grup 14: arayüz cilası; Grup 15/16 karar sayfası |
| #16 | 7 Ara | Baran + Claude | Entegrasyon (#6–#15 birlikte) ve Grup 15/16 kararları |
| #17 | 8 Ara | Baran + Claude | VIP ve ekonomi, 5. ve 6. tur puanlama, Macera hamle sınırı, patron bölümleri, tahta temizleme anları, ajan rehberi |

---

## 1. İlk düzeltmeler ve temel sistemler (PR #1–#4, 28–30 Kasım)

**#1: hatalar**
- Kamera sol üste sabitlendi. Uzun telefonda ve tablette tepsi artık ekran dışına taşmıyor.
- Sürükleme koordinatları kamera hesaba katılarak düzeltildi.
- Yarım oyuna dönünce güçlendirici sayıları eski değere dönmüyor.
- Dünün günlük tahtası bugünün bulmacasının üstüne yüklenmiyor (`day_key`).
- Canlandırmadan sonra aynı skor için ödül ikinci kez verilmiyor.

**#2: temel sistemler**
- **Canlandırma yalnızca ödüllü reklamla**; her mod ayrı kaydediliyor. *(Karar: altınla canlandırma yok.)*
- **Sezon Kartı:** ücretsiz ve premium yol.
- **Reklam baskısı sistemi:**
  - Reklam sabit aralıkla ya da oyun sayısına göre çıkmıyor; oynama süresi ve hamlelerle dolan bir baskıya göre çıkıyor.
  - *Karar:* oyunlar 40 dakikadan uzun sürebildiği için sabit aralık reddedildi.
  - *Karar:* ödüllü reklam reddedilince hemen ardından zorunlu reklam çıkmaz.
- **Diğer:** Hediye Çarkı, Rekor Bölgesi, 2x altın, günlük görevler, Wordle tarzı günlük sonuç paylaşımı.
- **Arayüz:** yeni ikonlar, Cinzel ve Rubik fontları.
- **YAPILACAKLAR.md:** kurallar ve iş listesi.

**#3: Sezon Kartı**
- 100 kademe 50'ye indi.
- Her 5 kademede bir büyük ödül var.
- Okunur kartlar, "Hepsini al" düğmesi.
- Gözü yoran efektler kaldırıldı.

**#4: hamur teması**
- Yeni varsayılan görünüm, karanlık mod, Fredoka fontu.
- Baştan tasarlanan ekranlar: ana menü, lig, klan, Macera yolu, oyun ekranı, Pazar.
- Bölüm 1 üç adımlı öğretici oldu.
- **Oyun ortası reklamlar geri açıldı.**
  - Daha önce birkaç kez kapatılmıştı.
  - *Karar:* her modda açık kalacak, sıklığı baskı sistemi belirleyecek.

## 2. Adil oyun, kombo ve güvenlik (PR #5, 1–6 Aralık; Grup 1–11)

**Adil parça dağıtımı (`PieceTray._plan_tray`)**
- Her 3'lü set verilmeden önce tahtanın kopyasında deneniyor.
- Üçünün de yerleşebildiği ve temizleme fırsatı veren setler seçiliyor.
- *Karar:* oyuncuyu kaybettirmek için kasıtlı imkânsız set verilmez, gizli haksızlık yok.
- Ölçüm (botla 30 oyun): ortalama hamle 119'dan 208'e çıktı; 30 hamle dolmadan biten oyun 4'ten 0'a indi.

**Kombo (`GridBoard.end_round`)**
- Her 3'lü turda en az bir temizleme oldukça kombo sürüyor.
- x3 ve üstü kombo bir turu kaçırırsa duraklıyor; sonraki turun ilk taşı temizlerse kurtuluyor (zincirde bir kez).

**Diğer işler**
- Tahta temizleme bonusu: 1500 puan, kombo başına +400, altın ödülü ve Fever.
- Macera 20'şer bölümlük bölgelere ayrıldı. Eskiden tek ve çok uzun bir sayfaydı, telefonda bölümler görünmüyordu.
- **Sürükleme 1:1** (Block Blast'taki gibi). *Karar:* 1,25–1,65 kat hızlandırma oyuncuyu zorluyordu, geri gelmeyecek.
- **Oyun ortası reklamdan sonra hediye:**
  - Reklamdan önce bilgi ekranı ve "Hayır, teşekkürler" düğmesi çıkıyor; AdMob kuralı bunu istiyor.
  - Gerçek SDK'da bu birim rewarded interstitial türünde açılacak.
- **Reklam Yolu:** izlenen her reklam sayılıyor; belli sayılarda kalıcı ödül açılıyor (`AdManager.AD_MILESTONES`).
- **Başlangıç paketi** ve **A/B testleri** (`AnalyticsManager.AB_TESTS`). *Karar:* atamalar rastgele, kazanan gerçek veriyle seçilecek.

**Grup 5–11**

| Grup | Konu |
|---|---|
| 5 | Eksiksiz yarım oyun kaydı (Fever, kombo, rastgele sayı durumları); bozuk kayda dayanıklı `SafeSave`; aynı ödülün iki kez verilmemesi (`apply_reward_once`) |
| 6 | Ortak tahta simülatörü `scripts/BoardSim.gd`. Tepsi ve tahta aynı kuralları kullanıyor; her modda çözülebilirlik kontrolü |
| 7 | Güvenli alan (çentik, alt çubuk), tahtaya bağlı bildirimler, "Az hareket" ayarı, açılış pencereleri sırası. Lig ve klanda "rakipler bilgisayar" notu (dürüst arayüz) |
| 8 | Sezon Kartı ekranında yalnızca görünen kartlar kuruluyor (düğüm sayısı 230'dan 98'e); ızgara çizimi katmanlara ayrıldı |
| 9 | Kayıt ve ödül güvenliği (dış bir incelemeden gelen bulgular) |
| 10 | Bot simülatörü bombaları, dinamik parça üretimini ve Fever'ı da hesaplıyor; tepsi araması sınırlı derinlikte |
| 11 | Küçük düğmelere görünmez 48 dp dokunma alanı (`HitPad`); cihaz testi için `PerfProbe` ve `docs/CIHAZ_TESTI.md` |

## 3. İç değerlendirme ve yol haritası (6 Aralık)

- Altı bağımsız değerlendirici oyunu altı alanda puanlıyor: oynanış, meta, kod, arayüz, performans, ekonomi.
- **4. tur: 7,2/10.** Ardından `docs/YOL_HARITASI.md` yazıldı: Grup 12–22, aşamalar ve başarı ölçütleri.
- **İş bölümü kararı:**
  - Antigravity: 18a, 19, 21 ve cihaz testi (`docs/ANTIGRAVITY_GOREVLERI.md`).
  - Baran ve Claude: 12–17, 18b ve puanlama turları.
  - Pratikte 17 ve 18b'yi Antigravity yaptı.

## 4. Testler, engeller, performans, arayüz (PR #6, #13, #14, #15; 6–7 Aralık)

**#6, Grup 12: test güveni**
- Testler gerçek kaydı silmiyor; `scripts/TestMode.gd` kayıtları `user://_test/` altına yönlendiriyor.
- Yerelde duran eski testler depoya alındı (`tests/test_eski_*.gd`).
- Bütün testler tek komutla çalışıyor: `tests/run_all.sh` / `run_all.ps1`.
- Yarım oyun kaydında tek bir bozuk alan artık devam etmeyi engellemiyor.
- Saat ileri-geri alınınca Premium Sezon Kartı kaybolmuyor.

**#13, Grup 12b: engelsiz oyun.** Baran'ın isteği; ayrıntı: `docs/KARAR_12B.md`.
- **Engeller bütün modlardan kaldırıldı:** buz, çatlak taş, mühür, bomba.
- **Merdiven ve çapraz parçalar çıkarıldı.** Artı, U ve büyük T seyrekleşti.
- **Yeni Macera hedefleri:** puan, satır temizleme, mücevher toplama; 40. bölümden sonra iki hedef birden.
- **Mücevher:** bazı parçaların bir taşı mücevher taşıyor; satır temizlenince toplanıyor. Görünümü bize özgü.
- Günlük bulmaca iki hedefli. Özel Sonsuz'da her oyunda farklı tahta şekli var.
- Kurtarıcı parça %60 ihtimalle 2+ satır temizleyeni seçiyor.
- Açık kapatıldı: küçük tahtada tek parçayla bedava "tahta temizlendi" bonusu alınıyordu. Artık en az 10 taş gerekiyor; sonra 8'e indi.
- Bot ölçümü: Macera kazanma %94'ten %99–100'e çıktı; bölüm uzunlukları düzenli artıyor.
- Yıldız hamle tablosu (`STAGE_PAR_BASE`) yeniden ölçüldü.
- *Karar:* varsayılan taş görünüşü C (Kesme taş). A ve B mağazada kaplama olacak (Grup 22).

**#14, Grup 13: performans** (`docs/PERF_13.md`)
- Hamle sonrası kayıt arka planda yazılıyor. Oyun karesine maliyeti ~16 ms'den ~0,01 ms'ye indi.
- Oyun sahnesi menüdeyken önceden yükleniyor. "Oyna"ya basınca yaşanan ~1,1 saniyelik donma bitti.

**#15, Grup 14: arayüz cilası** (`docs/ARAYUZ_14.md`)
- Zafer yıldızları animasyonlu.
- Düğme sıraları düzeldi; ana iş birincil düğmede.
- Değeri 0 olan ödül kutusu gizleniyor.
- Hedef çubuğu ve etiketler büyüdü.
- Ayrıca Grup 15/16 karar sayfası eklendi (`docs/KARAR_15_16.md`).

## 5. Entegrasyon ve ekonomi kararları (PR #16, 7 Aralık)

- Açık 10 PR (#6–#15, Antigravity'ninkiler dahil) tek dalda birleştirildi.
- Çakışmalar çözüldü: `BattlePass.gd` ve `LocaleData.gd`.
- **Bu sırada verilen kararlar:**
  - Altın paketleri 800/2500/7000'den **1200/4000/12000**'e çıktı (fiyatlar aynı).
  - **Günlük 3 yıldız sıkılaşmayacak.** 3 yıldız yapmak oyunu sevdiriyor.
  - **Kombo kopma kuralı yok.** Kombo ve sonsuz modlardaki puan çarpanı tavansız (Block Blast'taki gibi). Altın ve lig ödülleri zaten tavanlı.
  - Oyun ortası reklam ve ardından hediye düzeni böyle kalıyor. Buna "hediyeli reklam" denmiyor: atlanabilir normal reklam, sonra hediye.
  - İleride izlenen reklam sayısına göre tema ve kaplama hediyeleri verilebilir (`docs/TEMA_FIKIRLERI.md`).
- Hata düzeltmesi: Play Billing jetonları testlerde gerçek kayda yazılıyordu.

## 6. VIP ve ekonomi (PR #17'nin ilk kısmı, Grup 15, 7 Aralık)

- **VIP** (`relicgrid_vip`), kalıcı ürün.
  - *Karar:* NO ADS tek başına yetmiyordu, VIP eklendi.
  - Oyun ortası reklam yok.
  - Reklam Yolu'nun bütün ödülleri hemen açılıyor.
  - Her gün 1 **VIP Çarkı:** reklamsız, hediye çarkının yaklaşık 4,3 katı değerinde.
  - Canlandırma VIP'te de yalnızca reklamla.
  - Ucuz NO ADS mağazada kalıyor; VIP alan oyuncuda gizleniyor.
- **Bedava güçlendirici tavanı:** tür başına 5. Taşan her biri 30 altın oluyor. Mağazadan alınanlar tavansız.
- **Hediye Çarkı:** güçlendirici payı %46'dan %30'a indi.
- **Sezon Kartı:**
  - Zaten sahip olunan tema yerine altın veriliyor.
  - Sezonun son 5 gününde Premium'dan önce uyarı çıkıyor.
  - *Karar:* kademe başına **650 XP**, kart çabuk bitsin. Bir ara 1150'ye çıkarılmıştı, Baran "28 gün yapmayalım, çabuk bitsin" dedi ve geri alındı.
- **Ölçüm:** Özel Sonsuz'da 200. hamle civarında zorluk duvarı yok (30 oyun: ortanca 239 hamle).

## 7. 5. tur puanlama ve ardından gelenler (PR #17, 7–8 Aralık)

**5. tur: 7,2/10** (`docs/PUANLAMA_5.md`). Hemen düzeltilenler:
- VIP çarkı saat geri alınarak tekrar çevrilebiliyordu.
- Mağazadan alınan reklam güçlendiricisi tavanı aşıyordu.
- Yarım kalan altın paketi bir daha satın alınamıyordu.
- Bir nadir durumda çözülebilir set varken çözülemeyen set veriliyordu.
- Taş verme 7–20 kat hızlandı.
- Hedef Android API 36 oldu.
- Sezon günü oyuncunun kendi gece yarısında dönüyor.

**Ardından üç büyük iş**, Baran onayladı:
1. **Çark oranları gösteriliyor:** Hediye Çarkı'nda ORANLAR düğmesi, VIP kartında "VIP Çarkı oranları".
2. **Macera kaybedilebilir oldu.**
   - 30. bölümden itibaren hamle sınırı var. Hamle bitince bölüm kaybediliyor; ödüllü reklamla +5 hamle alınabiliyor.
   - **Patron bölümleri:** 40'tan itibaren 10 bölümde bir; tahtanın bir kısmı dolu başlıyor.
3. **Tahta temizleme anları:** tahta azken tepsi bazen tahtayı tamamen temizleyebilecek parçalar sunuyor. Hiçbir zaman zorla değil.

**6. tur: 7,3/10** (`docs/PUANLAMA_6.md`). Hemen düzeltilenler:
- Macera hedef satırı ekrandan taşıyordu. Artık sarılıyor; "Kalan hamle" ayrı satırda, 5 ve altında kırmızı.
- Tahta temizleme araması arka plana alındı, oyunu dondurmuyor.
- Çevirisi olmayan metin İngilizce görünüyor. Biyom, klan, lig isimleri ve görev cümleleri çevriliyor.
- **Mücevher kötü şans koruması:** 5 parça mücevhersiz gelirse sıradaki mücevherli.
- Sezon numarası, opak çark, saat ileri alınınca kilitlenen VIP çarkı ve günlük hediye düzeltildi.

**Ajan rehberi:** `AGENTS.md` ve `docs/KARARLAR.md` eklendi.

---

## Puan geçmişi

| Tur | Ortalama | Oynanış | Meta | Kod | Arayüz | Performans | Ekonomi |
|---|---|---|---|---|---|---|---|
| 4 (6 Ara) | 7,2 | 7,6 | 7,7 | 7,4 | 7,2 | 6,9 | 6,3 |
| 5 (7 Ara) | 7,2 | 7,6 | 7,3 | 7,4 | 6,8 | 7,0 | 7,2 |
| 6 (8 Ara) | 7,3 | 7,8 | 7,5 | 7,5 | 6,7 | 7,1 | 7,4 |

Hedef: ortalama 7,8 ve hiçbir alan 7,3'ün altında değil. En zayıf alan arayüz.

## Hâlâ açık olanlar

- **Onay bekleyen kararlar:** `docs/KARARLAR.md` bölüm 3. Örnekler: reklam sıklığı, altın birikmesi, VIP fiyatı, ilk bölümlerde kolay yıldızlar.
- **Yayın öncesi:** Android eklentileri ve gerçek telefonda test, Play Console ürünleri, kapalı test.
- **Grup 22:** temalar ve taş kaplamaları (`docs/TEMA_FIKIRLERI.md`).
