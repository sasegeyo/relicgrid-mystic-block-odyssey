# Google Play Oyunlar (Play Games Services v2) Kurulum Kılavuzu

RelicGrid'de Google Play Oyunlar ile oturum açma ve bulut kayıt (Cloud Save / Snapshots) altyapısı hazırdır:

- **Arka uç:** `scripts/platform/PlayGamesBackend.gd`
- **Hesap ve eşitleme yöneticisi:** `autoload/CloudAccountManager.gd`
- **İmzalı bulut zarfı:** `scripts/SafeSave.gd` (`pack_cloud_envelope` / `unpack_cloud_envelope`)
- **Arayüz:** `scripts/SettingsPanel.gd` (Ayarlar → *Google Play Oyunlar · Bulut Kayıt*)

## Debug ve Masaüstü Davranışı

- Gerçek Android eklentisi (`GodotPlayGameServices`) yüklü değilse:
  - **Debug / Masaüstü derlemelerinde** yerel test simülasyonu (`user://cloud_snapshot_sim.json`) devreye girer; böylece bağlanma, yedekleme, geri yükleme ve çakışma ekranı telefonda/PC'de test edilebilir.
  - **Yayın (Release) derlemelerinde** eklenti yoksa sahte oturum açılmaz; kullanıcıya Play Games eklentisinin kurulu olmadığı bildirilir.

## Yayın (Play Store) İçin Gereken 3 Adım

1. **Google Play Console → Play Oyunlar Hizmetleri (Play Games Services):**
   - Uygulamayı (`com.relicgrid.mysticblockodyssey`) Play Games Services projesine bağlayın.
   - **OAuth 2.0 kimlik bilgisi** için Play App Signing ve yükleme anahtarının **SHA-1** parmak izlerini ekleyin.
   - **Kayıtlı Oyunlar (Saved Games)** özelliğini açın.
   - Oluşan **Uygulama Kimliğini (Play Games App ID)** `config/sdk_config.json` içindeki `"play_games_app_id"` alanına yazın (kod içine yazmayın).

2. **Godot 4 Android Eklentisi:**
   - Godot 4.7 uyumlu `GodotPlayGameServices` Android eklentisini `addons/` klasörüne ekleyin ve `export_presets.cfg` içindeki **Android Release AAB** ön ayarında (`use_gradle_build=true`) etkinleştirin.
   - Android `AndroidManifest.xml` içine `com.google.android.gms.games.APP_ID` meta-data girdisini ekleyin.

3. **Güvenlik ve Uyumluluk:**
   - Bulut paketi `SafeSave.pack_cloud_envelope(player_id, bundle)` ile oyuncunun Google Play Games `player_id` değerine bağlı **HMAC-SHA256** imzasıyla sarılır. Bu sayede yeni telefonda aynı Google hesabıyla giriş yapınca kayıt güvenle açılır, başka bir hesabın kaydı açılamaz ve 1 bayt kurcalama reddedilir.
   - Çakışma durumunda VIP, No Ads, Başlangıç Paketi ve Premium Sezon Kartı hakları her iki taraftan da korunur.
   - Kural 21 gereği `player_id` ve `display_name` hiçbir zaman `AnalyticsManager` olaylarına gönderilmez.
