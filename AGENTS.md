# RelicGrid: yapay zekâ ajanları için başlangıç dosyası

Bu dosya, bu depoda çalışan her yapay zekâ ajanı için yazıldı: Antigravity, Claude, Gemini, Codex ve diğerleri.
**İşe başlamadan önce bu dosyayı baştan sona oku.** Sonra şu iki belgeyi oku:

- **[`docs/YAPILANLAR.md`](docs/YAPILANLAR.md):** Baran ve Claude'un bugüne kadar yaptığı her şey, PR PR, verilen kararlarla birlikte.
  Oyunda bir şey sana tuhaf geliyorsa büyük ihtimalle bilerek öyle yapıldı; nedeni orada.
- **[`docs/KARARLAR.md`](docs/KARARLAR.md):** bütün kararlar tek tabloda: alınan, reddedilen, onay bekleyen.

Yapacağın işe göre diğer belgeler için aşağıdaki "Hangi belge ne için" tablosuna bak.

Son güncelleme: 8 Aralık 2026.

---

## 1. Proje kısaca

- **Oyun:** RelicGrid: Mystic Block Odyssey. Mobil, dikey blok bulmaca. Tahta 8×8 ya da 9×9; parçalar 3'lü tepsiden sürüklenir.
- **Motor:** Godot **4.7.2** (standart sürüm, .NET değil), GDScript, GL Compatibility. Ekran 720×1280, dikey.
- **Sahipler:**
  - **sasegeyo:** depo sahibi.
  - **baranata:** ortak geliştirici.
  - Kararları ikisi verir. Ajan karar vermez, önerir.
- **Modlar:**
  - **Normal Sonsuz.**
  - **Özel Sonsuz:** özel rünler ve mücevherler var.
  - **Günlük Bulmaca:** yıldızlar hamle sayısına göre.
  - **Macera:** 500 bölüm, 10 biyom. Hamle sınırı 30. bölümden başlar; patron bölümleri 40. bölümden başlar.
- **Meta:** Sezon Kartı (Battle Pass), günlük görevler, günlük giriş ödülü, Hediye Çarkı, VIP Çarkı, Reklam Yolu, haftalık lig, klan, başarımlar.
- **Para:**
  - Reklam: AdMob, `scripts/platform/AdMobBackend.gd`. Kodda yalnızca Google'ın test kimlikleri var (`SdkConfig.gd`).
  - Uygulama içi satın alma: Play Billing, `scripts/platform/PlayBillingBackend.gd`.
  - Android eklentisi yoksa (masaüstünde ve testlerde) ikisi de sahte (debug) davranışla çalışır.
  - Ürünler: `relicgrid_vip`, `relicgrid_no_ads`, `relicgrid_premium_pass`, 3 altın paketi, başlangıç paketi.

## 2. Klasörler

| Klasör | İçerik |
|---|---|
| `autoload/` | Tekil servisler. Yükleme sırası `project.godot` içinde: GameState, ThemeManager, AudioManager, AdManager, BattlePass, DailyQuests, JuicyEffectsManager, BoardSaveManager, BillingManager, AnalyticsManager, PerfProbe |
| `scenes/` | Ekranlar: MainMenu, GameScene, CampaignMap, ShopScene, BattlePassScene, WeeklyCohort, ClanScene (`.tscn` ve `.gd`) |
| `scripts/` | Oyun parçaları: GridBoard (tahta), PieceTray (tepsi ve adil parça planı), BlockSpawner, BoardSim (bot ve arama için tahta modeli), LevelGenerator (Macera/Günlük bölüm üretimi), PieceLibrary, LocaleData (diller), paneller ve pencereler (`*Panel.gd`, `*Modal.gd`), GiftWheel |
| `scripts/platform/` | SDK arka uçları: AdMob, Play Billing, UMP onayı, `SdkConfig` (Grup 19) |
| `tests/` | Başsız (headless) testler. `run_all.sh` ve `run_all.ps1` hepsini çalıştırır |
| `tools/` | `bot_sim.gd` (bot simülasyonu), modelleme betikleri |
| `docs/` | Kararlar, yol haritası, puanlama raporları |
| `store/` | Mağaza metinleri ve görselleri |
| `archive/` | Eski web prototipi. Dokunma, Godot görmezden gelir |

Arayüzün çoğu koddan kuruluyor. Yeni ekranda `ThemeManager.make_button`, `make_label`, `make_title`,
`make_card_panel` vb. kullan ki görünüm aynı kalsın. Metinler `localize("Türkçe metin")` ile çevrilir.
Türkçe metin anahtardır. Çevirisi `scripts/LocaleData.gd` içindeki `EXACT[dil]` sözlüğündedir; bir dilde
karşılık yoksa İngilizcesi gösterilir. Yeni metin eklersen en azından `EXACT["en"]` içine ekle.
Aynı anahtarı sözlüğe iki kez yazma: Godot ayrıştırma hatası verir.

## 3. Çalıştırma ve test

```bash
# Bütün testler (her PR'dan önce şart). Sonda "TOPLAM geçti=N kaldı=0" görmelisin.
GODOT="/yol/Godot_v4.7.2-stable_win64_console.exe" bash tests/run_all.sh
```

```powershell
# Windows PowerShell
$env:GODOT = "C:\yol\Godot_v4.7.2-stable_win64_console.exe"; .\tests\run_all.ps1
```

```bash
# Tek test
"$GODOT" --headless --path . -s res://tests/test_tur6_macera.gd

# Bot simülasyonu (anahtar=değer): mode, stage, bot (greedy/mid), games, maxmoves
"$GODOT" --headless --path . -s res://tools/bot_sim.gd -- mode=campaign stage=120 bot=greedy games=30
```

- Testler kayıtları `user://_test/` altına yazar (`scripts/TestMode.gd`), gerçek kayda dokunmaz.
- Şu an **854 test geçiyor, 0 kalıyor** (8 Aralık 2026).
- Test betiklerinde `class_name` sınıflarını doğrudan çağırma. `load("res://scripts/PieceLibrary.gd")` gibi yükle;
  başsız modda statik çağrı bazen çözülmüyor.
- Bir test bozulursa önce değişikliğini düzelt. Test gerçekten yanlışsa düzelt ve nedenini PR'a yaz.
- Yeni davranışa test ekle. Örnek: `tests/test_tur6_hamle_siniri.gd` (`extends SceneTree`, `_assert`, sonda `quit`).

## 4. Değişmeyen kurallar (asla bozma)

Bunlar proje sahiplerinin kararı. Gerekçeleri ve tarihleri `docs/KARARLAR.md` içinde.

**Reklam**
1. **Canlandırma (revive) yalnızca ödüllü reklamla.** VIP ve NO ADS alan oyuncu için de böyle. Altınla canlandırma yok.
2. **Oyun ortası reklam bütün modlarda açık, sonsuz modlar dahil.** `AdManager.try_mid_game_break` kapatılmaz,
   mod bazında da kapatılmaz. Sıklığı "reklam baskısı" sistemi belirler (`AdManager` başındaki AYAR TABLOSU).
   Sabit süre ya da "her N oyunda bir" kuralı eklenmez; bir oyun 40 dakikadan uzun sürebiliyor.
3. **Oyuncu ödüllü reklamı reddedince hemen ardından zorunlu reklam çıkmaz.**
4. **Önemli anlarda reklam çıkmaz:** rekor bölgesi ve büyük kombo (`protected_moment`).
5. **Oyun ortası reklamın türü:** atlanabilir normal reklam, ardından Hediye Çarkı.
   - Buna "hediyeli reklam" denmez.
   - AdMob'daki adı rewarded interstitial (ödüllü geçiş reklamı).
   - Önündeki bilgi ekranı ve "Hayır, teşekkürler" düğmesi kalır (`AdManager._ask_gift_intro`).
6. **Reklam izletmeye dayalı günlük görev yok.**
7. **Kod içine gerçek AdMob kimliği yazılmaz.** İmzalama anahtarı (keystore) depoya konmaz.

**Adalet ve zorluk**
8. **Oyuncuyu gizlice zora sokan hile yok.** Kaybettirmek için kasıtlı imkânsız parça verilmez.
   `PieceTray._plan_tray` her seti vermeden önce dener.
9. **Zorluk oyuncuya gösterilmez.**
10. **Engeller (buz, çatlak taş, mühür) bütün modlardan kaldırıldı.** Merdiven ve çapraz parçalar (`steps_5`, `diag_*`) da kaldırıldı. Geri getirme.
11. **"Güçlendirici kullan" diye takılan ekran geri gelmez.**
12. **Sürükleme 1:1.** `PieceTray.DRAG_SENSITIVITY = 1.0`; hızlandırma geri gelmez.
13. **Kombo kuralı:**
    - Her 3'lü turda en az bir temizleme oldukça kombo sürer.
    - x3 ve üstü kombo bir turu kaçırırsa bir kez kurtarma şansı vardır.
    - Kombo sayacında tavan yoktur; sonsuz modlarda puan çarpanı da tavansızdır.
    - Macera'da çarpan x5 ile sınırlıdır.
14. **Günlük 3 yıldız kolay kalır.** Sıkılaştırılmaz.

**Ekonomi**
15. **Fiyat, ödül miktarı, reklam sıklığı, A/B değeri ve zorluk eğrisi proje sahiplerinin onayı olmadan değişmez.**
    Öneri yazılabilir, uygulanmaz.
16. **A/B atamaları rastgele kalır** (`AnalyticsManager.AB_TESTS`). Kazanan, gerçek veriyle seçilir.
17. **Sezon Kartı kademe başına 650 XP.** Kart çabuk bitsin istendi. Bir kez 1150'ye çıkarılmıştı ve geri alındı.
18. **Bedava güçlendirici tavanı tür başına 5.** Taşan her güçlendirici 30 altın olur (`GameState.add_free_booster`).
    Mağazadan alınan güçlendiricide tavan yok.
19. **Çark oranları oyuncuya gösterilir:** Hediye Çarkı'nda ORANLAR düğmesi, VIP kartında oran düğmesi.

**Diğer**
20. **Ses için Epidemic Sound kullanılmaz.**
21. **Kullanıcı verisi gizlidir.** Analitiğe ya da başka bir yere e-posta, isim vb. gönderilmez.
22. **Başka bir oyunun adı, karakteri, görseli ya da müziği kopyalanmaz.** Mücevher ve rün görünümü bize özgüdür.

## 5. Çalışma şekli (git)

- Her iş için güncel `main`'den **ayrı dal** aç ve **küçük bir PR** gönder. Önce `git fetch`; diğer ortak bağımsız push yapıyor.
- Commit mesajı Türkçe, ne yapıldığını anlatsın.
- **`*.import` dosyalarını ve işle ilgisi olmayan `.uid` dosyalarını commit'leme.** Yeni bir `.gd` eklediysen onun `.uid` dosyası eklenebilir.
- `main`'e doğrudan push yok. **PR'ı birleştirme kararı proje sahiplerinin.**
- Dosya sahipliği ve Antigravity'nin görev listesi: `docs/ANTIGRAVITY_GOREVLERI.md` bölüm 3.
  Aynı dosyada iki ajan aynı anda çalışmasın.
- Değişiklikten sonra oyunu aç ve şunları dene: ana menü, Normal ve Özel Sonsuz, Günlük, Macera, mağaza. Hata çıkıyor mu bak.

## 6. Hangi belge ne için

| Belge | Ne zaman oku |
|---|---|
| `docs/YAPILANLAR.md` | **Her zaman.** Baran ve Claude'un yaptığı işler ve kararların hikâyesi (PR #1–#17) |
| `docs/KARARLAR.md` | **Her zaman.** Alınmış ve reddedilmiş kararlar, onay bekleyenler (tek yerde) |
| `docs/ANTIGRAVITY_GOREVLERI.md` | Antigravity'nin görevleri (Türkçe font, SDK, release) ve dosya sahipliği |
| `docs/YOL_HARITASI.md` | Grupların sırası, aşamalar, başarı ölçütleri |
| `YAPILACAKLAR.md` | Eski ayrıntılı iş listesi ve kurallar (bölüm 0) |
| `docs/PUANLAMA_6.md` | Son iç değerlendirme (6. tur), yapılan düzeltmeler, açık maddeler |
| `docs/PUANLAMA_5.md` | 5. tur değerlendirmesi |
| `docs/KARAR_15_16.md` | Ekonomi ve oynanış kararlarının ayrıntısı (Grup 15/16) |
| `docs/KARAR_12B.md` | Engel ve parça kaldırma kararı |
| `docs/TEMA_FIKIRLERI.md` | Grup 22: temalar ve taş kaplamaları |
| `docs/CIHAZ_TESTI.md` | Gerçek telefonda test adımları |
| `docs/PERF_13.md`, `docs/ARAYUZ_14.md` | Performans ve arayüz çalışmalarının notları |
| `docs/DIGER_MAGAZALAR.md` | Google Play dışındaki ücretsiz Android mağazaları |
| `GIZLILIK_POLITIKASI.md`, `docs/privacy_policy.html` | Gizlilik politikası |

## 7. Şu anki durum (8 Aralık 2026)

- `main` güncel: Grup 12–17, VIP ve ekonomi, Macera hamle sınırı ve patron bölümleri, tahta temizleme anları,
  6. tur düzeltmeleri birleşti (PR #17).
- **İç değerlendirme 6. tur: ortalama 7,3/10.**
  - Oynanış 7,8, meta 7,5, kod 7,5, ekonomi 7,4, performans 7,1, arayüz 6,7.
  - Hedef: ortalama 7,8 ve hiçbir alan 7,3'ün altında değil.
- **Antigravity'nin bitirdikleri (main'de):**
  - 18a: Türkçe harfler.
  - 18b: dil karışıklığı.
  - 19: UMP/KVKK onayı, AdMob ve Play Billing arka uçları.
  - 21: AAB export ayarları, release CI şablonu, mağaza görselleri.
- **Sıradaki büyük işler:**
  1. Android eklentilerini kurup gerçek telefonda denemek: AdMob önceden yükleme ve "reklam hazır mı" kontrolü,
     Play Billing 8, bekleyen ödemeler, Firebase'in onaydan sonra açılması (`docs/PUANLAMA_6.md`).
  2. Gerçek telefonda test (`docs/CIHAZ_TESTI.md`).
  3. Play Console: ürünler, kapalı test.
  4. Grup 22: temalar ve taş kaplamaları.
  5. Proje sahiplerinin onayını bekleyen ekonomi ve reklam maddeleri (`docs/KARARLAR.md` bölüm 3).
