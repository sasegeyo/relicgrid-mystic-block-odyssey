# RelicGrid geliştirme özeti

## Oyun ve tasarım

RelicGrid: Mystic Block Odyssey, RelicBunny Studio’nun Godot 4.7.2 ile geliştirilen dikey Android blok bulmaca oyunudur. Proje kuralları için AGENTS.md ve docs/KARARLAR.md dosyalarına bakın. Güncel geliştirme dalı `codex/pazar-oyun-butonlari`. Dal üzerindeki incelemeler birleştirilmeden önce main ile farklar kontrol edilmelidir.

- Açılışta koyu zemin, oyun amblemi, RelicGrid ve RelicBunny Studio görünür. Ardından logo kararır ve menü açılır.
- Görsel dil özgün rünler, kesme taşlar ve mücevherlerden oluşur. Menü, klan ve lig başlıklarında okunaklı, sade çizimler kullanılır. Pazar ve aksiyon düğmelerinde oyuncunun tercihi daha hacimli, belirgin oyun arayüzüdür.
- Normal Sonsuz’da hedef, rahat oynayan oyuncu için ortalama 80–90 hamle ve üç parçada sık temizlemedir. Son kayıtlı rastgele bot ortalaması 85,1 hamledir. 200 oyunun 42’si 30 hamleden önce bitmiştir. Gerçek oyuncu ortalaması henüz bilinmiyor. Tamamlanacak çizgilerin uçlarında rün işaretleri vardır.
- Klan kurmak için Normal veya Özel Sonsuz rekorlarının en yükseği en az 100.000 olmalı. Kuruluş 3.000 altını bir kez harcar. Klan simülasyonu yereldir. Altı ücretsiz arma vardır. Bozkurt, Anka ve Hükümdar ayrı ayrı 500 altındır. Alınan armalar saklanır ve oyuncunun kurduğu klana takılabilir.
- Pazarın Malzemeler, Koleksiyon ve Teklifler rafları vardır. Güçlendiriciler ayrı çizimlerle gösterilir. Tema, kostüm, logo ve ücretli ürünler mevcut satın alma yollarını kullanır. Fiyat değişikliği yapılmamıştır.

## Kontrol ve devam noktaları

- Windows’ta Godot konsol yolu GODOT değişkenine verilip tests/run_all.ps1 çalıştırılır. Pazar gezinme testi tests/test_pazar_raflari.gd içindedir.
- En yeni yerel imzalı test APK’sı İndirilenler klasöründeki RelicGrid-RunPazari.apk dosyasıdır. Pazarın son telefon boyutu önizlemesi ux/pazar-son-onizleme.jpg dosyasındadır.
- Önceki Android ölçümünde Normal Sonsuz oyununda yaklaşık 60 FPS görüldü. Sonuç ve menü geçişlerinde yaklaşık 100 ms’ye ulaşan duraklamalar ayrıca incelenmeli. Yeni pazarın gerçek telefondaki performansı henüz ölçülmedi.
- Android testinde kullanıcı kaydı korunur. Gerçek satın alma/kuruluş senaryolarında gerektiğinde ayrı test kaydı kullanılır. Çalışma dizininde önceki işlere ait commit edilmemiş değişiklikler bulunabilir.
