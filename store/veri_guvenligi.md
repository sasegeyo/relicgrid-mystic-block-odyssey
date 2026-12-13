# Google Play Console — Veri Güvenliği (Data Safety) Formu Notları

Bu belge, RelicGrid için Play Console **Uygulama içeriği > Veri güvenliği** formunu doldururken her soru için hangi yanıtın verileceğini özetler (Grup 19 durumu).

## 1. Genel Sorular

| Soru | Yanıt | Açıklama |
|---|---|---|
| Uygulamanız zorunlu kullanıcı verisi türlerinden herhangi birini topluyor veya paylaşıyor mu? | **Evet** | Google AdMob (reklam), Google Play Billing (satın alma) ve onaylı anonim oyun analitiği nedeniyle. |
| Uygulamanızın topladığı tüm kullanıcı verileri aktarım sırasında şifreleniyor mu? | **Evet** | Google Play Billing, AdMob, UMP ve HTTPS uç noktaları TLS/HTTPS ile şifrelidir. |
| Kullanıcıların verilerinin silinmesini talep edebileceği bir yol sağlıyor musunuz? | **Evet** | Oyun içi `Ayarlar > KVKK & Gizlilik` üzerinden yerel veri silme + gizlilik politikasında e-posta başvuru adresi. |
| Uygulama hesap oluşturmayı destekliyor mu? | **Evet (İsteğe bağlı)** | Google Play Oyunlar (Play Games Services v2) ile isteğe bağlı oturum açma ve bulut kayıt (Saved Games) eşitlemesi desteklenir. |

## 2. Veri Türleri Tablosu

| Veri Kategorisi | Veri Türü | Toplanıyor | Paylaşılıyor | İsteğe Bağlı | Amaç | Kaynak |
|---|---|---|---|---|---|---|
| **Kişisel bilgiler** (Ad, E-posta, Telefon, Adres vb.) | Hiçbiri | **Hayır** | **Hayır** | — | — | Kesinlikle toplanmaz |
| **Konum** | Yaklaşık konum (IP tabanlı) | Evet | Evet | Hayır (reklam ağı) | Reklam veya pazarlama, dolandırıcılık önleme | Google AdMob SDK |
| **Konum** | Kesin konum | **Hayır** | **Hayır** | — | — | İzin istenmez |
| **Finansal bilgiler** | Satın alma geçmişi | Evet | Hayır | Hayır | Uygulama işlevselliği (ürün teslimi & geri yükleme) | Google Play Billing |
| **Uygulama etkinliği** | Uygulama etkileşimleri (skor, kombo, mod, buton) | Evet | Hayır | **Evet** (KVKK/UMP onayı ile) | Analitik | `AnalyticsManager` |
| **Uygulama bilgileri ve performans** | Kilitlenme günlükleri / tanılama | Evet | Hayır | Hayır | Analitik, uygulama kararlılığı | Google Play / AdMob SDK |
| **Uygulama etkinliği** | Oyun ilerlemesi ve bulut kaydı | Evet | Hayır | **Evet** (Google Play Oyunlar bağlanırsa) | Uygulama işlevselliği (cihazlar arası ilerleme eşitleme) | Google Play Games Services |
| **Cihaz kimlikleri veya diğer kimlikler** | Reklam Kimliği (AAID) / Uygulama içi UUID / Play Games Oyuncu Kimliği | Evet | Evet (AdMob) | **Evet** (kişiselleştirme & Play Games onaylı) | Reklam veya pazarlama, analitik, bulut kayıt | Google AdMob / UMP / Play Games / `AnalyticsManager` |

## 3. Aile / Çocuk Politikası & Reklam Beyanı

- **Hedef kitle:** 13+ (çocuklara yönelik değildir).
- **Reklam içeriyor mu?** **Evet** (Google AdMob: Ödüllü reklam + Hediyeli geçiş reklamı / Rewarded Interstitial).
- **UMP / GDPR / KVKK:** AB/İngiltere kullanıcılarına Google UMP, diğer bölgelere oyun içi KVKK penceresi gösterilir; kullanıcı aynı onayı iki kez vermez. Onay verilmeden kişiselleştirilmiş reklam (`npa=1`) ve analitik başlatılmaz.
