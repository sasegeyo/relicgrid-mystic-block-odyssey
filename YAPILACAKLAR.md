# Yapılacaklar

Son güncelleme: 28 Kasım 2026. Oyunun taslak hali oynanabilir durumda.
Bu dosyada yayından önce yapılacak işler, bilinen hatalar ve eklenecek
özellikler var. Yapay zekâ ajanı (ör. Antigravity) bu dosyayı okuyup sırayla
çalışabilsin diye yazıldı.

---

## 0. Önce bunu oku (kurallar)

**Proje bilgisi**
- Godot 4.7.2, GDScript, GL Compatibility, dikey ekran 720x1280.
- Autoload'lar sırayla: GameState, ThemeManager, AudioManager, AdManager,
  BattlePass, DailyQuests, JuicyEffectsManager, BoardSaveManager.
- Arayüzün büyük kısmı koddan kuruluyor (`ThemeManager.make_button`,
  `make_label`, `make_card_panel` vb.). Yeni ekran yaparken bunları kullan,
  görünüm aynı kalsın.
- Fontlar: Rubik (gövde, ağırlık 500) ve Cinzel (başlık, 900), `assets/fonts/`.

**Değiştirilmeyecek kararlar**
1. **Reklam sıklığı sabit aralıklı ya da oyun sayısına bağlı olmayacak.**
   Bir oyun 40-45 dakika sürüyor. Sistem "reklam baskısı" ile çalışıyor:
   oynama süresi, biten tepsiler ve temizlenen satırlar baskıyı artırıyor.
   Eşik her reklamdan sonra rastgele değişiyor. Ayarlar `autoload/AdManager.gd`
   başındaki `AYAR TABLOSU` bölümünde. Mantığı değiştirme, sadece sayıları ayarla.
2. **Oyuncu ödüllü reklamı reddettikten hemen sonra zorunlu reklam çıkmaz.**
   (`on_game_end_continue(..., declined_rewarded)` ve `AFTER_DECLINE_SECONDS`.)
3. **Önemli anlarda reklam çıkmaz** (rekor bölgesi, büyük kombo). `protected_moment`.
4. **Revive (devam et) sadece ödüllü reklamla.** VIP / No Ads alan da izler,
   oyun içi altınla revive alınamaz.
5. **Oyuncuyu gizlice zora sokan hile yok.** Ör. kaybettirmek için kasıtlı
   imkânsız parça vermek. Parça üretimi adil kalacak.
6. **"Güçlendirici kullan" diye takılan ekran geri getirilmeyecek.** Bilerek kaldırıldı.
7. **Günlük görevlerde reklam izleme görevi olmayacak.**
8. **Oyun ortası geçiş reklamları AÇIK kalacak, SONSUZ MODLAR DAHİL.** `AdManager.try_mid_game_break`
   ve `GameScene._on_piece_placed` içindeki çağrı kapatılmayacak, mod bazında da kapatılmayacak
   (proje sahibinin kararı; dört kez kapatıldı, dört kez geri açıldı). "Akış bölünmesin" diye
   kapatmak yerine sıklığı AYAR TABLOSU'ndan ya da A/B testinden (`ad_freq`) ayarlayın.
9. **Kombo kuralı:** Her 3'lü turda en az bir temizleme yapılırsa kombo sürer. x3 ve üstü kombo bir turu
   kaçırırsa duraklar; sonraki turun ilk taşı temizlerse kurtulur (zincir başına bir kez).
   Kod: `GridBoard.end_round`, `place_piece`.
10. **Parça dağıtımı adil:** `PieceTray._plan_tray` her seti vermeden önce dener; 3 parçanın da yerleşebildiği
   ve temizleme fırsatı veren setleri seçer. Bilerek imkânsız set verilmez.
11. **Hediyeli reklam ön ekranı kaldırılmayacak.** Oyun ortası reklamdan sonra Hediye Çarkı
   veriliyor. Google AdMob kuralına göre reklam karşılığı ödül verilecekse reklamdan ÖNCE
   "hediyeli reklam" ekranı ve "Hayır, teşekkürler" seçeneği şart. Yoksa AdMob hesabı kapanabilir.
   Gerçek SDK'da bu birim **Rewarded interstitial** türünde açılacak. Kod: `AdManager._ask_gift_intro`.
12. **Reklam Yolu:** İzlenen tüm reklamlar (ödüllü + hediyeli) sayılır, belli sayılarda kalıcı
   ödül açılır (`AdManager.AD_MILESTONES`). Proje sahibinin kararı. Ödülleri tablodan ayarla.
13. **Sürükleme Block Blast gibi 1:1.** `PieceTray.DRAG_SENSITIVITY = 1.0`. Hızlandırma geri
   getirilmeyecek (oyuncu parçayı kontrol edemiyordu).
14. **A/B testleri:** `AnalyticsManager.AB_TESTS` tablosunda. Her oyuncu kalıcı bir gruba atanır,
   grup analitiğe yazılır. Yeni deney = tabloya bir satır. A her zaman mevcut değer (kontrol).
   Deney bitince kazanan değeri koda yaz, satırı sil. Sonuçlara reklam gelirinin yanında
   D1/D7 geri dönüşe de bakılacak (bkz. bölüm 6).
   Açık deneyler: `ad_freq`, `lift_gap`, `gift_intro`, `difficulty_ramp` (puan arttıkça
   zorlaşma), `fever_charge` (Fever sıklığı), `combo_curve` (kombo çarpanı eğrisi ve tavanı).
   Oyun dengesi deneylerinde ana ölçü D1/D7 geri dönüş ve oyun başına süre; sadece puana bakmayın.
   Bot ölçümünde en iyi görünen: `difficulty_ramp` B, `combo_curve` B. `difficulty_ramp` C (0.5) yumuşak ara
   değer; `fever_charge` C (0.15) A ile B arası. Gerçek veri gelene kadar kazanan ilan edilmedi.
15. **Macera/Günlük yıldızları hamle sayısına göre.** Hamle hedefleri `LevelGenerator.STAGE_PAR_BASE`
   tablosunda: greedy botun her bölümü bitirdiği hamle sayısının ortancası (bölüm başına 20 oyun, 10..90 aralığına kırpılmış). Bölüm üreticisi (engel, mimari, hedef)
   değişirse bu tablo bot simülasyonuyla yeniden ölçülmeli, yoksa yıldızlar bozulur.
   `OBSTACLE_RESEED`: botta ani zorlaşan bölümlerin engelleri yeniden dizildi.

**Çalışma şekli**
- Her iş için ayrı commit at, mesajı ne yaptığını anlatsın.
- Bir şeyi değiştirdikten sonra oyunu aç: ana menü, normal oyun, günlük oyun,
  kampanya ve mağaza açılıyor mu, hata var mı bak.
- Testsiz denemek için Godot'u başsız çalıştırabilirsin:
  `godot --headless --path . --script test.gd` (`extends SceneTree` ile).
  Not: başsız modda ekran görüntüsü ve pano çalışmaz. Testler arasında
  `user://` içindeki `.json` kayıtlarını ve `settings.cfg` dosyasını sil,
  yoksa eski kayıt yüzünden yanlış sonuç çıkar.
- Emin olmadığın bir oyun tasarımı kararı varsa yapma, bu dosyaya not düş.

---

## 1. Oyunu bozan hatalar (önce bunlar)

- [x] **Günlük oyunda altın kasma.** Günlük oyunu kazandıktan sonra çıkan
  "Tekrar" butonuyla aynı gün tekrar tekrar oynanıp her seferinde altın
  alınabiliyor. Çözüm: günlük ödül (altın, seri artışı) günde bir kez verilsin.
  Tekrar oynamaya izin verilebilir ama ödülsüz olmalı ve ekranda "Bugünün
  ödülü alındı" gibi yazmalı. İlgili yer: `scenes/GameScene.gd` içinde
  `_trigger_stage_clear` ve `GameState`'teki günlük oyun kayıtları.
  Günlük görev ("Günlük oyunu tamamla") zaten günde bir kez sayılıyor.
- [x] **Kampanya kayıt çakışması.** Bir kampanya bölümü yarıdayken başka bir
  bölüme girilirse önceki bölümün yarım kaydı siliniyor, çünkü kampanyanın
  tek kayıt yeri var (`autoload/BoardSaveManager.gd`). Çözüm: başka bölüme
  girerken "Yarım kalan bölüm X silinecek, emin misin?" diye sor, ya da kaydı
  bölüm numarasıyla ayrı tut.

## 2. Yayından önce şart

- [ ] **Gerçek reklam ağı.** Şu an reklamlar 1,5 saniyelik sahte ekran
  (`autoload/AdManager.gd` → `_play_test_ad`). AdMob ya da AppLovin MAX
  bağlanacak. Sadece bu fonksiyon değişecek, oyunun geri kalanı hazır.
  Reklam yüklenemezse oyun takılmamalı, normal devam etmeli.
- [ ] **Reklam izni ekranı.** Avrupa'da GDPR, Türkiye'de KVKK, iOS'ta Apple'ın
  takip izni (ATT). Reklam ağıyla birlikte eklenecek (ör. Google UMP).
- [ ] **Gerçek satın alma.** No Ads (`GameState.purchase_no_ads`) ve Premium
  sezon kartı (`BattlePass.purchase_premium`) şu an bedava açılıyor.
  Google Play Billing ve App Store ödeme sistemi bağlanacak. "Satın alımları
  geri yükle" butonu da gerekiyor (iOS bunu zorunlu tutuyor).
- [ ] **Telefonun paylaş menüsü.** Günlük oyundaki "Sonucu paylaş" şu an metni
  panoya kopyalıyor (`GameScene.gd` → `_make_share_button`). Telefonda doğrudan
  WhatsApp/Instagram paylaş menüsü açılması için Android/iOS paylaşım eklentisi
  gerekiyor. Eklenti yoksa pano kopyalama kalsın.
- [ ] **Gizlilik politikası ve ayarlarda link.** Mağazalar istiyor.
  *(Taslak hazır: `GIZLILIK_POLITIKASI.md`. Köşeli parantezli yerler doldurulup bir web
  adresinde yayınlanacak, sonra ayarlara link eklenecek.)*
- [ ] **Altın paketlerinin içeriği değişti:** `relicgrid_coins_500` = 800, `relicgrid_coins_1500` = 2.500,
  `relicgrid_coins_5000` = 7.000 altın (`BillingManager.COINS_*`). Play Console'daki ürün açıklamaları
  buna göre yazılmalı. Kimlikler eski kaldı, değiştirmeyin.
- [ ] **Başlangıç paketi Play Console'da açılacak.** Kimlik: `relicgrid_starter_pack`
  (tek seferlik, tüketilmez). Oyundaki fiyat yazısı `BillingManager.STARTER_PACK_PRICE_LABEL`.
  Billing bağlanınca fiyat mağazadan okunmalı.
- [ ] **Analitik verisinin gideceği yer.** A/B sonuçlarını görmek için Firebase Analytics
  eklentisi kurulmalı ya da `AnalyticsManager.TELEMETRY_ENDPOINT` doldurulmalı. Şu an veriler
  sadece telefonda kalıyor.

## 3. Temizlik

- [x] **Kullanılmayan eski kod.** Rescue ve joker sistemlerinden kalan,
  hiçbir yerden çağrılmayan kodlar silinecek. Silmeden önce gerçekten
  kullanılmadığını ara (grep).
- [x] **`godot_project/` klasörü.** Eski kopya. Godot çift `project.godot`
  uyarısı veriyor. Silinecek.
- [x] **Lig rakipleri sahte.** Haftalık ligdeki rakipler simülasyon. Şimdilik
  kalsın, ama koda "ileride sunucuya taşınacak" notu düş ve rakip isimleri
  gerçek oyuncu gibi görünmesin (ör. "Oyuncu 4821" yerine takma ad listesi olabilir,
  ama "gerçek kişi" izlenimi verilmemeli).

## 4. Küçük eklemeler

- [x] **Renk körü modu.** Ayarlarda aç/kapa. Açıkken bloklar sadece renkle değil,
  üstlerindeki küçük şekille de ayırt edilsin (daire, üçgen, kare, yıldız vb.).
  Ayar `settings.cfg`'ye kaydedilsin.
- [ ] **Sonsuz modları birleştir.** Birbirine çok benzeyen sonsuz modlar tek
  modda toplanabilir (menü sadeleşsin). Rekorlar kaybolmasın: eski rekorların
  en yükseği yeni moda taşınsın.
  *(Not: Tasarım kararı gerekli — birleştirilen tek Sonsuz mod saf 8x8 klasik kurallarla mı, yoksa Özel moddaki buz/bomba/rün kurallarıyla mı devam etsin?)*
- [ ] **Rün şeridinin yeri.** Oyun ekranındaki rün şeridi tahtaya ve tepsiye
  yakın, dikkat dağıtıyor. Üst bilgi alanına taşı ya da küçült.
  *(Not: Tasarım kararı gerekli — oyun ekranında tahta ile tepsi arasında 4'lü güçlendirici barı (Çekiç/Döndür/Yenile/Bomba) var; 7 günlük mozaik rün şeridi ise Ana Menü'de. Hangisinin küçültüleceği/taşınacağı netleştirilmeli.)*
- [x] **Reklam çubuğunun yeri.** Oyun içindeki reklam/ödül çubuğu parçaları
  sürüklerken parmağın altına denk gelmesin. Ekranın en üstüne ya da
  oyun bitti ekranına taşı.

## 5. Büyük özellikler (her biri ayrı iş)

- [ ] **Kalıntı (relic) koleksiyonu.** Oyunun adı RelicGrid ama toplanan bir
  şey yok. Oynadıkça kalıntı parçaları düşsün, menüde bir koleksiyon ekranında
  görünsün, set tamamlanınca küçük kalıcı bonus versin (ör. +%5 altın).
  Para ile satılmasın, sadece oynayarak gelsin.
- [x] **Öğretici (tutorial).** İlk açılışta 3-4 adımlık kısa anlatım:
  parçayı sürükle, satır temizle, kombo, güçlendirici. Atlanabilir olsun,
  bir kez görülünce bir daha çıkmasın. *(İlk 6 Macera bölümüne oynayarak öğreten interaktif rehber + kapatılabilir ipucu şeridi olarak eklendi.)*
- [ ] **Bildirimler.** Günlük oyun ve görevler yenilenince yerel bildirim
  ("Bugünün görevleri hazır"). Günde en fazla bir tane, ayarlardan kapatılabilir.
- [ ] **Bulut kayıt.** Google Play Games / Game Center ile kayıt yedekleme,
  telefon değişince ilerleme kaybolmasın.
- [x] **Kampanyayı 100 bölüme indir.** Bölüm sayısı çok fazla ve sonlara doğru
  birbirine benziyor. En iyi 100 bölüm kalsın, zorluk düzgün artsın.
  Oyuncunun mevcut ilerlemesi bozulmasın. *(100 bölümlük "MACERA" olarak güncellendi.)*

## 6. Ayar ve deneme

- [ ] **Sayılar tahmini.** Reklam sıklığı (`AdManager.gd` → AYAR TABLOSU),
  sezon XP'si, çark ödülleri, görev ödülleri ve fiyatlar gerçek oyuncu
  verisiyle A/B testiyle ayarlanacak. Sadece reklam gelirine değil, oyuncunun
  ertesi gün ve 7. gün geri gelip gelmediğine bakılacak. Şu anki tahmin:
  45 dakikalık oyunda yeni oyuncuya ~9-10, eski oyuncuya ~15 reklam.
- [ ] **Gerçek telefonda deneme.** Her şey bilgisayarda test edildi.
  Telefonda dokunmatik his, farklı ekran boyutları (çentikli ekranlar dahil)
  ve performans denenmeli.

---

## Son yapılanlar (bilgi için)

- Fontlar (Rubik + Cinzel) eklendi, başlıklar kalınlaştı.
- Reklam sistemi süre ve baskı tabanlı hale getirildi (yukarıdaki kurallar).
- Revive sadece ödüllü reklamla, sezon kartı (battle pass) eklendi.
- Günlük görevler: her gün 3 görev (kolay/orta/zor), ödül sezon XP'si ve altın,
  üçü bitince +1 Bomba. `autoload/DailyQuests.gd`, `scripts/QuestsPanel.gd`.
- Günlük oyun sonucu Wordle gibi paylaşılabilir metin olarak kopyalanıyor.
