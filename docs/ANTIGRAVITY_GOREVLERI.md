# RelicGrid — Antigravity için görev dosyası (yayın hazırlığı)

Bu dosya, RelicGrid'in Play Store'a hazırlanması için **senin (Antigravity) yapacağın işleri** anlatıyor. Oyunun iç işleri (hatalar, performans, arayüz, ekonomi, oynanış) aynı anda başka bir yapay zekâ (Claude) tarafından ayrı dallarda yapılıyor. Bu yüzden **dosya sahipliği kurallarına** (bölüm 3) mutlaka uy.

> **Durum (8 Aralık 2026):** PR #5 ve sonrasındaki bütün PR'lar (#6–#17) `main`'e birleşti. Güncel `main`'den başlayabilirsin.
> Önce kökteki `AGENTS.md`, sonra `docs/YAPILANLAR.md` (Baran ve Claude'un yaptıkları ve kararları), sonra `docs/KARARLAR.md` dosyasını oku. Kurallar, kararlar ve onay bekleyenler orada.
> Bu dosyadaki kurallarla çelişen bir şey görürsen `AGENTS.md` ve `docs/KARARLAR.md` geçerlidir.

Genel plan: `docs/YOL_HARITASI.md`. Senin grupların: **18a, 19, 21, cihaz testi**, karar verilirse **20**.

---

## 0. Başlamadan önce
1. **PR #5 birleştirilmiş olmalı** (`gelistirme/revive-battlepass` → `main`). Birleşmeden başlama; eski main'den başlarsan büyük çakışmalar çıkar.
2. Güncel `main`'den her grup için ayrı dal aç:
   - `yayin/18a-turkce-font`
   - `yayin/19-sdk`
   - `yayin/21-release`
3. Her grup **ayrı ve küçük bir PR** olsun. Bir PR'da birden fazla grubu karıştırma.
4. Motor: **Godot 4.7.2**, GL Compatibility, dikey 720×1280. Arayüz çoğunlukla kodla kuruluyor (`autoload/ThemeManager.gd`).
5. Proje kuralları `YAPILACAKLAR.md` bölüm 0'da (Türkçe). Önce onu oku.

## 1. Değişmeyen kurallar (asla bozma)
- **Revive yalnızca ödüllü reklamla.** VIP için de geçerli. Altınla revive yok.
- **Oyun ortası reklam her modda açık.** Sıklığı baskı sistemi belirler (`AdManager` içindeki "AYAR TABLOSU"). Sabit aralık ya da "her N oyunda bir" kuralı ekleme.
- **Ödüllü teklif reddedilince hemen ardından zorunlu reklam gösterilmez.**
- **Reklam izletmeye dayalı günlük görev yok.**
- **A/B atamaları rastgele kalır** (`AnalyticsManager.AB_TESTS`). Değerlerine dokunma.
- **Zorluk oyuncuya gösterilmez.** Gizli haksızlık yapılmaz.
- **Zorluk eğrisi, A/B değerleri, fiyatlar ve ödül miktarları değiştirilmez.** Bunlar Claude'un grupları ve proje sahiplerinin onayıyla değişir.
- **Ses için Epidemic Sound kullanılmaz.**
- Kullanıcı verisi gizlidir. Analitiğe kişisel bilgi (e-posta, isim) gönderilmez.

## 2. Testler
- Claude Grup 12'de testleri tek komutla çalışır hale getiriyor. O birleşene kadar testleri tek tek çalıştır ve her testten önce kayıt klasörünü temizle:
  - Windows yolu: `%APPDATA%\Godot\app_userdata\RelicGrid- Mystic Block Odyssey\` içindeki `*.json*` ve `settings.cfg`.
  - Komut: `Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_group11.gd`
- Her PR'dan önce **`tests/` altındaki bütün testler geçmeli**. Senin değişikliğin bir testi bozuyorsa testi değil, değişikliği düzelt. Test gerçekten yanlışsa PR açıklamasında nedenini yaz.
- Yeni davranış eklediysen `tests/test_yayin_<grup>.gd` dosyasına test ekle. Örnek yapı için `tests/test_group11.gd` dosyasına bak (`extends SceneTree`, `_assert`, sonda `quit`).

## 3. Dosya sahipliği (çakışmayı önlemek için)

| Senin | Ortak (dikkatli) | Claude'un, dokunma |
|---|---|---|
| Yeni dosyalar: `addons/`, `android/`, `scripts/platform/*` | `autoload/AdManager.gd`: yalnızca SDK bağlantı kısmı | `scenes/GameScene.gd`, `scripts/GridBoard.gd`, `scripts/PieceTray.gd`, `scripts/BlockSpawner.gd`, `scripts/BoardSim.gd`, `scripts/LevelGenerator.gd` |
| `export_presets.cfg`, `.github/workflows/` | `autoload/BillingManager.gd`: yalnızca SDK bağlantı kısmı | `autoload/GameState.gd`, `autoload/BattlePass.gd`, `autoload/DailyQuests.gd` |
| `assets/fonts/` | `autoload/ThemeManager.gd`: yalnızca font yükleme (`_setup_fonts`, `FONT_*`) | `scenes/ShopScene.gd`, `scenes/MainMenu.gd`, `scripts/*Panel.gd`, `scripts/*Modal.gd` (KVKK hariç) |
| Mağaza görselleri ve metinleri (`store/` klasörü) | `scripts/KvkkConsentModal.gd`, `autoload/AnalyticsManager.gd`: yalnızca onay kısmı | `scripts/LocaleData.gd` (metin karışıklığını Claude 18b'de düzeltecek) |
| `GIZLILIK_POLITIKASI.md` | `project.godot`: yalnızca eklenti/autoload/android satırları | `tests/test_group*.gd` |

Ortak dosyalarda kural: **dışarıya açık fonksiyonların adı, parametreleri ve davranışı değişmez.** Oyunun geri kalanı bunlara güveniyor:
- `AdManager.show_rewarded(placement: String, on_done: Callable)`: `on_done(completed: bool)` **her durumda tam bir kez** çağrılmalı. Buna reklam yüklenemedi, kapatıldı ve hata durumları da dahil.
- `AdManager.is_rewarded_ready(placement)`, `try_mid_game_break(then_do, protected_moment)`, `on_game_end_continue(then_do, declined_rewarded)`, sinyaller `rewarded_ad_finished` ve `interstitial_finished`.
- `BillingManager.purchase_product(sku, on_done)`, `restore_purchases()`, `get_formatted_price(sku, fallback)`, `is_live_billing_available()`, sinyaller `purchase_completed` ve `sku_details_loaded`.
- Ödülü veren kod `BillingManager._grant_entitlement` ve GameState içinde. Ödül miktarlarına dokunma, sadece "satın alma gerçekten oldu mu" kısmını gerçek SDK'ya bağla.

SDK'ya özel kodu mümkün olduğunca **yeni dosyalara** koy (ör. `scripts/platform/AdMobBackend.gd`, `scripts/platform/PlayBillingBackend.gd`). `AdManager` ve `BillingManager` bu dosyaları çağırsın. Masaüstünde ve testlerde SDK yokken bugünkü sahte (debug) davranış aynen çalışmaya devam etmeli. Testler bu yola güveniyor.

---

## 4. Görevler

### Grup 18a — Türkçe harfler (önce bu, küçük iş)
**Sorun:** "Ş/ş" bazı yerlerde bozuk görünüyor ("OYNANIŞ" yerine "OYNANIS,", "PAYLAS,", "GÜMÜS,"). Font bu harfi içermiyor ya da büyük harf/kalın varyasyonda bozuk çiziyor olabilir.
- Fontlar: `assets/fonts/` (Fredoka, Rubik, Cinzel). Font yükleme: `ThemeManager._setup_fonts`, `FONT_BODY_PATH`, `FONT_DISPLAY_PATH`.
- **Yapılacak:** Hangi fontun hangi harfi eksik çizdiğini bul. Gerekiyorsa Türkçe destekli bir yedek (fallback) font ekle (ör. `FontFile.fallbacks` ile Rubik) ya da fontu Türkçe karakterleri tam olan bir sürümle değiştir. Yeni font açık lisanslı (OFL) olmalı ve lisans dosyası eklenmeli.
- **Kontrol:** "ŞşĞğİıÖöÜüÇç" harfleri ana menüde, duraklatma menüsünde, zafer ekranında, lig ekranında ve mağazada düzgün görünmeli. Açık ve koyu temanın ekran görüntülerini PR'a ekle.
- **Bitti şartı:** Bozuk Türkçe harf yok, görünüm başka hiçbir yerde değişmedi, testler geçiyor.

### Grup 19 — Gerçek reklam, ödeme ve onay (en büyük iş)
**19.1 Onay (UMP + KVKK)**
- Google UMP (User Messaging Platform) onay akışını ekle. AB/İngiltere kullanıcılarına UMP formu çıkmalı.
- Mevcut KVKK onayı (`scripts/KvkkConsentModal.gd`, `AnalyticsManager.set_consent`) korunmalı. Kullanıcı aynı şeyi iki kez onaylamamalı.
- Onay verilmeden kişiselleştirilmiş reklam ve analitik başlamamalı.

**19.2 AdMob**
- Bugün kod `PoingGodotAdMob` ya da `GodotAdMob` eklentisini arıyor (`AdManager.gd:125`). Godot 4.7 ile çalışan güncel bir AdMob eklentisi seç ve kur.
- Reklam birimleri (Kimlikleri proje sahibi AdMob hesabından verir. Koda gerçek kimliği koyma, ayar dosyasından okut; debug derlemede test kimlikleri kalsın):
  - **Ödüllü** (revive, 2x altın, mağaza reklamı)
  - **Oyun ortası "hediyeli" reklam:** Önce kendi tanıtım ekranımız ve geri sayım, sonra Hediye Çarkı geliyor. AdMob'da bu birim **"Rewarded interstitial"** türünde açılmalı (politika gereği).
- `show_rewarded` sözleşmesini (bölüm 3) gerçek SDK ile koru: zaman aşımı, yüklenemedi, kullanıcı erken kapattı, uygulama arka plana gitti durumlarının hepsinde `on_done` tam bir kez çağrılmalı.
- **NO ADS** satın alan oyuncuya oyun ortası reklam gösterilmez. Ödüllü reklamlar (oyuncu kendi seçerse) devam eder. Bugünkü mantık budur, koru.

**19.3 Play Billing**
- Bugün kod `GodotGooglePlayBilling` eklentisini arıyor (`BillingManager.gd:40`). Güncel Play Billing eklentisini kur.
- Ürünler (`BillingManager.gd` sabitleri): `relicgrid_no_ads`, `relicgrid_premium_pass`, `relicgrid_coins_500/1500/5000`, `relicgrid_starter_pack`. Play Console'da aynı kimliklerle oluşturulacak. Fiyatlar Play Console'dan gelir, koddaki sabit "₺49,99" gibi etiketler mağaza fiyatıyla değişmeli (`get_formatted_price`).
- Düzeltilecek bilinen eksikler:
  - İşlenmiş satın alma jetonları (`_processed_tokens`) yalnızca bellekte tutuluyor. Kalıcı kaydedilmeli, yoksa uygulama yeniden açılınca aynı alım iki kez işlenebilir.
  - Premium zaten açıkken gelen bir alım consume edilip karşılıksız kalıyor. Ya hiç satılmamalı ya da doğru işlenmeli.
  - Kalıcı ürünler (NO ADS, başlangıç paketi) için **geri yükleme** çalışmalı. Başlangıç paketinin altını geri yüklemede **ikinci kez verilmemeli**.
  - Kalıcı ürünler için onaylama (acknowledge) kodu var (`BillingManager.gd:110`); gerçek SDK ile çalıştığını doğrula. Onaylanmayan alımı Google 3 gün sonra iade eder.
- **Release derlemede bedava satın alma kesinlikle olmamalı.** Bugün `OS.is_debug_build()` iken satın alma sahte olarak başarılı sayılıyor (`BillingManager.gd:69`). Release'te bu yolun kapalı olduğunu bir testle göster.

**19.4 Yasal**
- `GIZLILIK_POLITIKASI.md` güncellensin (AdMob, UMP, analitik, KVKK) ve herkese açık bir adreste yayınlansın. Play Console'a bu link girilecek.
- Play Console "Veri güvenliği" formu için hangi verinin toplandığını listeleyen kısa bir not hazırla (`store/veri_guvenligi.md`).

**Bitti şartı (19):**
- Gerçek telefonda test reklamları ve test satın almaları (Play "lisans test kullanıcısı") uçtan uca çalışıyor.
- Masaüstünde testler hâlâ geçiyor.
- Kurallardaki reklam davranışı değişmedi.

### Grup 21 — Release derlemesi ve mağaza sayfası
- `export_presets.cfg` (repoda henüz yok, oluşturulacak): Android, **imzalı AAB**, güncel hedef API (Play'in istediği en düşük seviye), sadece arm64-v8a + armeabi-v7a.
- Script'ler derlenmiş/tokenize halde dışa aktarılsın; oyunun ilk açılışı hızlanır.
- İmza anahtarı **repoya girmez**. GitHub Actions'ta gizli değişkenle kullanılır (`.github/workflows/android-apk.yml` güncellenebilir).
- Debug'a özel şeyler release'te kapalı olmalı: sahte satın alma ve `PerfProbe` (zaten yalnızca debug'da çalışıyor, kontrol et).
- Mağaza sayfası (yeni `store/` klasörü):
  - Türkçe ve İngilizce kısa açıklama (80 karakter) ve uzun açıklama.
  - En az 4 telefon ekran görüntüsü (menü, oyun, Macera haritası, sezon kartı).
  - 512×512 ikon ve 1024×500 tanıtım görseli.
  - İçerik derecelendirmesi anketi notları.
- **Bitti şartı:** GitHub Actions imzalı bir AAB üretiyor, AAB Play Console'a yüklenebiliyor, mağaza sayfası taslağı hazır.

### Cihaz testi (19 bitince ve her büyük birleştirmeden sonra)
- `docs/CIHAZ_TESTI.md` listesini en az 2 telefonda uygula, biri orta seviye olsun.
- `perf_log.csv` dosyalarını, telefon modelini ve Android sürümünü PR'a ya da bir issue'ya ekle. Claude performans işini bu sayılarla doğrulayacak.

### Grup 20 — Ses (beklemede)
Proje sahipleri karar verene kadar başlama.

---

## 5. Her PR'da
- Kısa bir Türkçe açıklama: ne değişti, neden, nasıl test edildi.
- Tüm testler geçiyor. Yeni test eklendiyse adı yazılı.
- Görsel değişiklik varsa önce/sonra ekran görüntüsü.
- Dokunulan ortak dosyalar (bölüm 3) açıklamada ayrıca belirtilsin.
- Bölüm 1'deki kurallardan biriyle çelişen bir şey gerekiyorsa **yapma**, PR'da soru olarak yaz.

## 6. Sıra
1. **18a** (küçük, hemen başlanabilir)
2. **19** (19.1 → 19.2 → 19.3 → 19.4)
3. **21**
4. **Cihaz testi**

Claude aynı anda 12 → 13 → 14 → 17 → 18b gruplarını yapıyor. Bir dosyada çakışma olursa önce `main`'i kendi dalına al, sonra devam et. Claude'un dosyalarındaki değişiklikleri geri alma.
