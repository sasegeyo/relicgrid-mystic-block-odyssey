# RelicGrid — Google Play Store Yayın Rehberi

Bu rehber, RelicGrid'i Google Play Console'a yükleyip yayınlamak için gereken tüm teknik ve mağaza adımlarını tek yerde toplar.

## 1. Depoda Hazır Olan Altyapı

- **İmzalı Release AAB CI İş Akışı:** `.github/workflows/android-release-aab.yml`
  - Yayın paketi üretmeden önce tüm başsız testleri (`tests/run_all.sh`) zorunlu olarak çalıştırır.
  - `SDK_CONFIG_JSON` ve keystore gizli değişkenleriyle imzalı `RelicGrid-release.aab` üretir ve `jarsigner` ile doğrular.
- **Export Ön Ayarı:** `export_presets.cfg` → `Android Release AAB` (`com.relicgrid.mysticblockodyssey`, `arm64-v8a` + `armeabi-v7a`, `minSdk=24`, `targetSdk=36`, AAB formatı).
- **Yayın Ön Kontrol Betiği:** `.\tools\release_preflight.ps1` (mağaza varlıkları, güvenlik kuralları ve AAB ayarlarını otomatik denetler).
- **Mağaza Varlıkları:**
  - İkon: `store/icon_512.png`
  - Öne Çıkan Grafik: `store/feature_graphic_1024x500.png`
  - Ekran Görüntüleri: `store/screenshots/01_ana_menu.png` – `04_sezon_karti.png`
  - Metinler: `store/magaza_metinleri_tr.md`, `store/store_listing_en.md`
  - Veri Güvenliği (Data Safety): `store/veri_guvenligi.md`
  - İçerik Derecelendirmesi (IARC): `store/icerik_derecelendirmesi.md`
  - Gizlilik Politikası: `docs/privacy_policy.html`

## 2. Play Console Ürün Kimlikleri (In-App Products)

Play Console → **Para kazanma → Uygulama içi ürünler** altında birebir şu kimlikler açılmalıdır (`autoload/BillingManager.gd`):

| Ürün Kimliği (SKU) | Tür | Açıklama |
|---|---|---|
| `relicgrid_vip` | Tek seferlik (tüketilmez) | VIP: Reklamsız + Reklam Yolu ödülleri + Günlük VIP Çarkı + Haftalık VIP Bayrakları |
| `relicgrid_no_ads` | Tek seferlik (tüketilmez) | Oyun arası reklamları kaldırır (ödüllü canlandırma isteğe bağlı kalır) |
| `relicgrid_starter_pack` | Tek seferlik (tüketilmez) | Başlangıç Paketi (1.500 altın + her güçlendiriciden 3 adet) |
| `relicgrid_premium_pass` | Tüketilebilir | 28 günlük Premium Sezon Kartı |
| `relicgrid_coins_500` | Tüketilebilir | 1.200 Altın paketi |
| `relicgrid_coins_1500` | Tüketilebilir | 4.000 Altın paketi |
| `relicgrid_coins_5000` | Tüketilebilir | 12.000 Altın paketi |

## 3. Yayın Öncesi Senin Yapacağın 4 Adım

1. **Release İmzalama Anahtarı (Keystore) Oluştur:**
   ```powershell
   keytool -genkeypair -v -keystore relicgrid-release.keystore -alias relicgrid -keyalg RSA -keysize 2048 -validity 10000 -storetype PKCS12
   ```
   *(Keystore dosyasını asla Git'e ekleme, güvenli bir yerde yedekle!)*

2. **GitHub Secrets Tanımla** (Repo → Settings → Secrets and variables → Actions):
   - `ANDROID_KEYSTORE_BASE64`: keystore dosyasının Base64 metni
   - `ANDROID_KEYSTORE_USER`: `relicgrid`
   - `ANDROID_KEYSTORE_PASSWORD`: keystore şifresi
   - `SDK_CONFIG_JSON`: Gerçek AdMob + Play Games App ID'lerini içeren `config/sdk_config.json` içeriği

3. **Play Console Kurulumu:**
   - Uygulamayı oluştur (`com.relicgrid.mysticblockodyssey`), mağaza metinlerini ve görsellerini yükle.
   - **Veri Güvenliği** ve **İçerik Derecelendirmesi** formlarını `store/veri_guvenligi.md` ve `store/icerik_derecelendirmesi.md` notlarına göre doldur.
   - **Play Oyunlar Hizmetleri (Play Games Services)** bölümünde uygulamayı bağla, **Kayıtlı Oyunlar (Saved Games)** özelliğini aç (`docs/PLAY_GAMES_KURULUM.md`).
   - Yukarıdaki 7 ürün kimliğini (SKU) tanımla.

4. **İmzalı AAB Üret ve Kapalı Teste Yükle:**
   - GitHub Actions → **Build RelicGrid Signed Android AAB (Play Store Release)** iş akışını `version_code=1`, `version_name=1.0.0` ile çalıştır.
   - İndirilen `RelicGrid-release.aab` dosyasını Play Console → **Kapalı Test (Closed Testing)** kanalına yükle, test kullanıcılarıyla doğrula ve ardından **Üretim (Production)** kanalına gönder.
