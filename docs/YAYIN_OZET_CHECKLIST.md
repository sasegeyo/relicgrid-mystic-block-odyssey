# RelicGrid — Play Store Yayın Özet Kontrol Listesi

> **Durum (13 Aralık 2026):** Kod, güvenlik sertleştirmesi, 950/950 test, mağaza görselleri/metinleri, Release Keystore ve GitHub Actions imzalı AAB hattı hazır (`PR #19`). Aşağıdaki adımlar Play Store'a çıkış için kalan işlemlerin kısa özetidir.

---

## 1. Hâlihazırda Hazır Olanlar ✓

- [x] **Güvenlik & Anti-Cheat:** HMAC-SHA256 + XOR/Base64 imzalı kayıt (`SafeSave` v2), RAM altın gölge kasası, saat geri alma (clock-rollback) koruması, sahte SKU / boş jeton reddi.
- [x] **Bulut Kayıt Altyapısı:** Google Play Oyunlar arka ucu (`PlayGamesBackend`, `CloudAccountManager`), cihazdan bağımsız imzalı bulut zarfı, çakışma ekranı ve ücretli hak (VIP / No Ads / Premium Pass) koruması.
- [x] **Test & Kalite:** 39 test dosyasında **950 geçti / 0 kaldı**, tüm sahne & modallarda **0 hata**.
- [x] **İmzalama Anahtarı (Keystore):** `C:\Users\hilem\RelicGrid-Release-Keys\relicgrid-release.keystore` *(mutlaka harici/bulut yedek al!)*.
- [x] **GitHub Secrets (Keystore):** `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD` tanımlandı.
- [x] **Mağaza Varlıkları:** 512×512 ikon, 1024×500 öne çıkan grafik, 4 ekran görüntüsü, TR/EN metinler, Veri Güvenliği (`store/veri_guvenligi.md`), IARC (`store/icerik_derecelendirmesi.md`) ve Gizlilik Politikası (`docs/privacy_policy.html`).

---

## 2. Google Play Console Kurulumu

- [ ] **Uygulama oluştur:** [play.google.com/console](https://play.google.com/console) → Paket adı: `com.relicgrid.mysticblockodyssey`
- [ ] **Mağaza girişi:** `store/` klasöründeki ikon, özellik grafiği, ekran görüntüleri ve TR/EN metinleri yükle.
- [ ] **Yasal formlar:**
  - **Gizlilik Politikası URL:** `https://sasegeyo.github.io/relicgrid-mystic-block-odyssey/GIZLILIK_POLITIKASI`
  - **Veri Güvenliği (Data Safety):** `store/veri_guvenligi.md` yanıtlarını gir.
  - **İçerik Derecelendirmesi (IARC):** `store/icerik_derecelendirmesi.md` yanıtlarını gir (13+ hedef kitle).
- [ ] **Play Oyunlar Hizmetleri (Play Games Services):**
  - Uygulamayı bağla ve **Kayıtlı Oyunlar (Saved Games)** özelliğini aç.
  - Android OAuth 2.0 istemcisine **SHA-1** ekle:
    - Yükleme anahtarı SHA-1: `B2:D9:43:52:8F:EA:84:D3:7C:E7:87:61:A9:2F:E4:17:0B:CB:7B:17`
    - *(İlk AAB yüklenince Play App Signing'in verdiği 2. SHA-1'i de ekle.)*
  - **Test kullanıcıları** sekmesine kendi Gmail adresini ekle.
  - Oluşan **Play Games App ID** numarasını kopyala.
- [ ] **7 Uygulama İçi Ürünü (SKU) Aç:**
  - Tek seferlik (tüketilmez): `relicgrid_vip`, `relicgrid_no_ads`, `relicgrid_starter_pack`
  - Tüketilebilir: `relicgrid_premium_pass`, `relicgrid_coins_500`, `relicgrid_coins_1500`, `relicgrid_coins_5000`

---

## 3. Google AdMob & GitHub `SDK_CONFIG_JSON`

- [ ] **AdMob** ([admob.google.com](https://admob.google.com)) üzerinde uygulamayı oluştur ve 3 kimliği al:
  - `admob_app_id`
  - `admob_rewarded_unit_id` *(Ödüllü)*
  - `admob_rewarded_interstitial_unit_id` *(Ödüllü Geçiş)*
- [ ] **GitHub Secrets → `SDK_CONFIG_JSON`** ekle:
  ```json
  {
    "admob_app_id": "BURAYA_ADMOB_APP_ID",
    "admob_rewarded_unit_id": "BURAYA_REWARDED_ID",
    "admob_rewarded_interstitial_unit_id": "BURAYA_REWARDED_INTERSTITIAL_ID",
    "play_games_enabled": true,
    "play_games_app_id": "BURAYA_PLAY_GAMES_APP_ID",
    "ump_enabled": true,
    "privacy_policy_url": "https://sasegeyo.github.io/relicgrid-mystic-block-odyssey/GIZLILIK_POLITIKASI"
  }
  ```

---

## 4. Godot Android Eklentileri (Gerçek Play / AdMob Bağlantısı İçin)

- [ ] Godot 4.7 uyumlu 3 Android eklentisini `addons/` altına ekle ve `Android Release AAB` (Gradle) ön ayarında etkinleştir:
  1. `GodotPlayGameServices` *(Google Play Oyunlar + Bulut Kayıt)*
  2. `GodotGooglePlayBilling` *(Google Play Satın Alma)*
  3. `PoingGodotAdMob` *(AdMob + UMP Onay)*

---

## 5. Derleme, Test ve Yayın

- [ ] **PR #19'u `main` dalına birleştir:** https://github.com/sasegeyo/relicgrid-mystic-block-odyssey/pull/19
- [ ] **İmzalı Release AAB üret:** GitHub Actions → **Build RelicGrid Signed Android AAB (Play Store Release)** → `version_code=1`, `version_name=1.0.0`.
- [ ] **Dahili Test (Internal Testing):** Çıkan `RelicGrid-release.aab` dosyasını yükle, test linkinden telefonuna indir ve şunları doğrula:
  - Gerçek Google hesabıyla Play Oyunlar girişi + buluta yedekleme/geri yükleme
  - Test kartıyla VIP / No Ads / Altın satın alma
  - Ödüllü ve hediyeli geçiş reklamları + UMP/KVKK onayı
- [ ] **Kapalı Test (Closed Testing):** En az 12 test kullanıcısı × 14 gün kuralını (bireysel geliştirici hesabıysa) tamamla.
- [ ] **Üretim (Production):** Play Store incelemesine gönder ve yayınla!
