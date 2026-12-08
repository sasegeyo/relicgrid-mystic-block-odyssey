# RelicGrid: Mystic Block Odyssey

**RelicGrid: Mystic Block Odyssey**, Godot 4 (GDScript) ile geliştirilmiş mobil öncelikli taktiksel bir 8×8 / 9×9 blok bulmaca oyunudur.

> **Yapay zekâ ajanları ve yeni geliştiriciler:** önce [`AGENTS.md`](AGENTS.md), sonra [`docs/YAPILANLAR.md`](docs/YAPILANLAR.md) (Baran ve Claude'un yaptıkları ve kararları), sonra [`docs/KARARLAR.md`](docs/KARARLAR.md).

## Özellikler
- **Blok bulmaca:** 8×8 ve 9×9 tahtalar, değişken tapınak mimarileri, hayalet önizleme, kombo zinciri, Fever ve tahta temizleme anları.
- **Dört mod:** Normal Sonsuz, Özel Sonsuz (mücevher ve özel rünler), Günlük Bulmaca, 500 bölümlük Macera (10 biyom, hamle sınırı, patron bölümleri).
- **Meta:** Sezon Kartı, günlük görevler, günlük giriş ödülü, Hediye Çarkı, VIP Çarkı, Reklam Yolu, haftalık lig, klan, başarımlar.
- **Mağaza:** VIP, NO ADS, Premium Sezon Kartı, altın paketleri, başlangıç paketi, güçlendiriciler ve temalar.
- **Diller:** Türkçe ve İngilizce ile birlikte birçok dil (`scripts/LocaleData.gd`).
- **Kayıt:** her mod ayrı kaydedilir, kaldığın yerden devam edersin.

## Gereksinimler
- **Godot Engine 4.7.2** (standart sürüm), `GL Compatibility` profili

## Kurulum ve Çalıştırma
1. **Godot 4** Proje Yöneticisi'ni açın ve **Import (İçe Aktar)** seçeneğine tıklayın.
2. Proje kök dizinindeki `project.godot` dosyasını seçip **Import & Edit** butonuna basın.
3. Editör açıldığında **`F5`** tuşuna (veya sağ üstteki **Run Project ▶** simgesine) basarak doğrudan Ana Menüden oyunu başlatın.

## Proje Yapısı
```text
├── project.godot          # Godot 4 proje ayarları ve Autoload tanımları
├── autoload/              # GameState, ThemeManager, AudioManager, JuicyEffectsManager, BoardSaveManager
├── scripts/               # PieceLibrary, LevelGenerator, GridBoard, PieceTray
├── scenes/                # MainMenu, CampaignMap, GameScene, WeeklyCohort, ShopScene (.tscn + .gd)
└── archive/web-prototype/ # Arşivlenmiş eski React/Vite web prototipi (.gdignore ile izole)
```
