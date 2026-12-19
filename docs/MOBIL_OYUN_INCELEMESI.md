# RelicGrid mobil oyun incelemesi

Godot 4.7.2 ve GL Compatibility ile Windows üzerinde 360×800 ve 412×915 pencere boyutlarında ölçüldü. Açık tema, Türkçe, yeni profil, Macera 60 ve Normal Sonsuz kullanıldı.

| Gösterge | Başlangıç | Son |
|---|---:|---:|
| Kalıcı üst göstergeler, Normal Sonsuz | 3 | 3 |
| Kalıcı üst göstergeler, Macera | 7 | 4 |
| Tahta iç genişliği, 8 ve 9 hücre | %93,1 ve %92,9 | %93,1 ve %92,9 |
| Güçlendirici düğmesi yüksekliği, 360 ve 412 genişlik | 32 ve 36,6 | 48 ve 54,9 |
| İlk menüde görünen düğmeler | 12 | 14 |
| Kalan hamle metni, açık tema | 1,27:1 | 8,08:1 |
| Mor blok ve boş hücre | 2,53:1 | 4,74:1 |

Gösterge sayısı tepsiyi, alt reklamı ve geçici mesajları dışarıda tutar. Macera hedefleri, kalan hamle ve hemen altındaki ilerleme çizgisi tek grup sayıldı. Menüye iki Sonsuz seçeneği eklendi. Pencere genişliği dp kabul edildi. Eski 64 birimlik küçük düğmelerin HitPad ile nominal alanı 84 birimdi. Masaüstü referansı artık 96 birim. Gerçek cihazda DPI ve komşu düğmeler kullanılabilir alanı etkiler.

## Değişiklikler

1. `GameScene.gd` üst çubuğu, ortak kombo ve Fever şeridini, hedefleri ve dört güçlendiriciyi düzenliyor. Oyun alanından reklam düğmesi kaldırıldı. Oyun arası ve ödüllü reklam kuralları korundu.
2. `MainMenu.gd` OYNA için son modu ve bölümü `settings.cfg` içinden okuyor. Seçim yoksa son kayıt veya Normal Sonsuz açılıyor. İlk oturumda yalnızca onay penceresi otomatik açılıyor.
3. `ThemeManager.gd`, `PieceLibrary.gd`, `GridBoard.gd`, menü ve oyun sahnesi, 31 SVG ve dört PNG yenilendi. Altı standart blok yüzü koyu boş hücreye karşı 3,93–8,93:1 aralığında. PNG üretiminde bazı süs ayrıntıları yeniden çizildi. Tüm kaplamalar ve cihazlar için kontrast garantisi yok.
4. `PieceTray.gd`, `GridBoard.gd`, `GameScene.gd`, `AudioManager.gd` ve `LocaleData.gd` ikinci parmakla döndürmeyi önlüyor, temizleme sesini ve puan geri bildirimini düzenliyor. `RuneSweep.gd` çizgi uçlarını ve temizleme yönünü gösteriyor. Az harekette dalga kapalı.
5. `SavePaths.gd` ve kayıt yolu kullanan servisler test yalıtımını yalnızca geliştirme sürümünde yüklüyor. Kayıt adları ve veri biçimi korunuyor. İmzasız Android release APK içeriğinde bot_sim, perf_*, PerfProbe, TestMode, tests ve tools yok. İmzalı AAB, cihaz titreşimi ve kare süreleri doğrulanmadı.

## Normal Sonsuz ölçümü

`PieceTray.gd` Normal Sonsuz 8×8 tahtada görünür olmadan önce tepsiyi deniyor. Az yere sığan parçalar için üç hücreye kadar alternatifler taranıyor. Yeterli sayıda yerleşimi olanlar ve doğrudan temizleme yapanlar öncelikli. Yeni üçlü simülasyonda çözülebiliyorsa kullanılıyor. Ek destek kademeli azalıyor. Oyuncunun gördüğü tepsi değiştirilmiyor ve maçın biteceği bir hamle yok.

```powershell
& $env:GODOT --headless -s res://tools/bot_sim.gd -- mode=normal bot=random games=100 maxmoves=600 seed0=1000 ab=fever_charge:A,combo_curve:A,difficulty_ramp:A
```

`random` geçerli hamleler arasından rastgele seçer. `casual` önce görünen bir temizlemeyi seçer, yoksa rastgele oynar. İkisi de ileri hamle aramaz. Botlar gerçek oyuncu davranışı veya elde tutma oranını ölçmez. Testlerin A/B kolları komut satırında sabitlendi. Oyundaki rastgele atamalar değişmedi.

İki farklı başlangıç dizisiyle (1000 ve 84241) 100’er oyun oynandı. Yerel kopyada ortalamalar 88,74 ve 89,32 (birlikte 89,03), yalnızca dalın değişikliklerini içeren temiz kopyada 79,83 ve 83,96 (birlikte 81,90) hamle oldu. Başlangıçta 100 oyunun 93’ü 30 hamleden önce bitti. Bu sayı son 200 oyunda yerelde 30, temiz kopyada 38 oldu.

Yerelde 6003 tepsinin 5958’inde, temiz kopyada 5528 tepsinin 5283’ünde en az bir çizgi temizleyen çözüm bulundu. Çözümsüz tepsi kaydedilmedi. Rastgele bot tamamladığı üçlülerin yerelde yaklaşık %60,6’sında, temiz kopyada %58’inde bir veya iki çizgi temizledi. Başlangıçta bu oran %42,9’du. Görünür temizlemeyi seçen bot yerelde 30 oyunda ortalama 149,57 hamleye ve %79,8’e ulaştı. Her üçlüde temizleme garanti edilmiyor.

Yerel test paketinde 1017 kontrol geçti, hata yok. Ekran görüntüleri son küçük denge ayarından önce alındı. Bazı Godot oturumları kapanırken kaynak uyarısı verdi. Video, efektleri göstermek için hazırlanmış tahtada iki sürükleme içeriyor.
