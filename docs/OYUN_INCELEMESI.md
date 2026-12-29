# RelicGrid mobil oyun incelemesi

18 Aralık 2026 · Normal Sonsuz dağıtımını içeren geliştirme kopyası. Yereldeki bekleyen değişiklikler de ölçümlere dahildir. Oyuncu deneyimi için bir hamle bir parçanın yerleştirilmesi, bir tur üç parçalık tepsidir.

## Normal Sonsuz hedefi ne kadar karşılıyor?

| Sonuç | Rastgele geçerli hamle seçen bot | Basit strateji kullanan bot |
|---|---:|---:|
| Oyun sayısı (iki başlangıç dizisi) | 100 + 100 | 30 + 40 |
| Ortalama ömür, dizi başına | 89,00 / 85,98 hamle | 94,40 / 108,55 hamle |
| 30 hamleden önce biten | 39/200 (%19,5) | 8/70 (%11,4) |
| 3 parçada toplam 1 veya 2 çizgi temizlenen turlar | %60,8 / %60,0 | %77,2 / %78,1 |
| Önceki hamlede de temizleme olan temizleme hamleleri | yaklaşık %11 / %11 | %37,1 / %35,3 |

**80–90 hamle hedefi rastgele oyunda ortalama 87,49 ile karşılandı.** Buna rağmen yaklaşık her beş rastgele oyundan biri 30 hamleye ulaşmadı. Basit stratejide iki dizinin ortancaları 74 ve 98 hamle. Aynı başlangıç dizileriyle önceki ve yeni dağıtımlar karşılaştırıldığında basit stratejide arka arkaya temizlemelerin payı %30,7’den %36,0’a çıktı. Ölçülen 270 oyundaki 8.316 tepside dağıtım anında çözümsüz tepsi saptanmadı. Oyuncunun ilk tercihi kalan iki parçanın yerini kapatabiliyor.

**İlk oynanış deneyi:** İlk 30 hamlede birden fazla kolayca fark edilebilir yerleşimin çizgi tamamladığı tepsileri ayrı sayın. Telefon testinde yardım kullanmadan temizlenen tur oranını, ilk temizlemeye kadar geçen hamleyi, üst üste boş turları ve erken bitişleri kaydedin. Bu dört ölçü iyileşmeden sadece ortalama ömrü uzatmak, kullanıcının tarif ettiği çabayı gidermeyebilir. Tavsiye edilen ilk görsel deney, sürüklenen taş bir çizgiyi tamamlayacakken çizginin iki ucuna kısa bir rün parıltısı eklemek. Parmağın kapattığı alanda da önizlemenin okunmasını ve azaltılmış hareket ayarında sabit işaretin yeterli olmasını sınayın. 1:1 sürüklemeyi ve mevcut kombo kuralını koruyun.

Rakip oyunda gözlenen tek tepsi, birden fazla temizleme fırsatının nasıl göründüğüne örnek veriyor. Dağıtım ağırlıkları bu örnekten belirlenemez. RelicGrid ölçümleri kendi tahta modeli ve dağıtıcısıyla üretildi. [Dağıtım ve gözlem ayrıntıları](NORMAL_SONSUZ_DAGITIM.md)

## Yayından önce öncelik verilecek bulgular

| Öncelik | Gözlem ve etkisi | Düzeltmenin kabul ölçütü |
|---|---|---|
| 1 · Satın alımın yarım kalması | BillingManager.gd içinde satın alma belirteci işlenmiş olarak kaydediliyor, tüketim veya onay isteniyor, ardından ürün hesaba veriliyor. Arada uygulama kapanırsa yeniden gelen işlemde hak verme adımı atlanabilir. Kodda görülen risk, gerçek para kaybı gözlenmedi. | Altın paketi ve kalıcı ürün için her adım arasında uygulamayı sonlandırıp aynı işlemi iki kez iletin. Yeniden açıldığında ürün tam bir kez verilmiş olmalı. Hak ve işlem kaydı birlikte kurtarılabilmeli. |
| 2 · Reklamdan dönüş | AdMobBackend.gd uygulama durakladığında etkin reklamı o andaki ödül durumuyla sonlandırabiliyor. Ödül bildirimi daha sonra gelirse canlanma sonucunu etkileyebilir. Adaptörde gösterim öncesi açık hazır olma kontrolü görünmüyor. | Android test reklamıyla tamamla, erken kapat, ana ekrana dön, geri gel ve bağlantıyı kes akışlarını dene. Başarılı izleme bir kez canlandırmalı. Başarısız gösterim oyunu kilitlememeli. |
| 3 · Telefonda akıcılık | Önceki Normal Sonsuz oturumunda ortalama 59,69 FPS yanında 233 ms’lik tek kare ve 508 MiB tepe bellek görüldü. Önceki düzeltmenin 76,3 saniyelik tekrarında 59,86 FPS, 390,8 MiB tepe ve 50 ms üstünde bir kare (67,26 ms) ölçüldü. Yaklaşık 2,9 sn bağlantı boşluğu ölçüm dışı. | Son imzalı APK ile Normal Sonsuz açıldığını doğrula. 15 dakika boyunca tepsi yenileme, çoklu temizleme, duraklatma, yeniden başlatma ve arka plandan dönüşü ayrı işaretle. Yavaş kareleri olaylarla eşleştir. Beş oyun sonrasında belleğin aynı menüdeki düzeyini karşılaştır. |
| 4 · Hangi moda girildiği | 360 genişlikte ana menüde büyük OYNA düğmesiyle daha küçük mod seçicileri ayrı. Ana düğmeden seçili sonsuz modu anlamak zor. Mod seçmek tüm menüyü yeniden oluşturuyor. | Düğmede “Normal Sonsuz oyna” veya “Normal Sonsuz’a devam et” gibi açık eylem göster. Dört modda yeni oyun, kayıtlı oyun ve geri dönüşte başlığın açılan sahneyle uyuştuğunu kontrol et. |
| 5 · Bölüm vaadi | README 500 bölüm bildiriyor. Oyun sınırı 200, menü de 1/200 gösteriyor. | Yayınlanacak bölüm sayısını kararlaştır. Ürün metni, menü, son bölüm ödülü ve son bölümden sonraki gezinme aynı sınırı kullanmalı. |
| 6 · Fiyat ve bekleyen işlem | Başlangıç paketinde sabit TL fiyatı var. Bekleyen Play işlemi başarısız sonuçla aynı geri çağrıyı kullanıyor. Farklı bölgede yanlış fiyat ya da yanlış sonuç algısı oluşabilir. | Fiyatı mağazadan gelince göster. Test hesabında iki bölge, gecikmeli fiyat yanıtı ve bekleyen ödemenin sonradan tamamlanmasını dene. |

Kaynaklar: [Satın alma sırası](../autoload/BillingManager.gd#L163), [ödeme kayıtları](../scripts/platform/PlayBillingBackend.gd#L76), [reklam yaşam döngüsü](../scripts/platform/AdMobBackend.gd#L90), [mağaza](../scenes/ShopScene.gd#L568), [menü seçimi](../scenes/MainMenu.gd#L576), [bölüm sınırı](../scripts/LevelGenerator.gd#L6).

## Diğer modlar ve ilk oturum

Macera simülasyonunda bölüm başına sekiz basit strateji oyunu çalıştırıldı. Küçük örneklem sorun aranacak bölgeyi gösterir. Gerçek oyuncunun kazanma oranını ölçmez.

| Bölüm | Kazanma | Üç yıldız | Gözlem |
|---|---:|---:|---|
| 1 | 8/8 | 0/8 | İlk galibiyet ortalama 14 hamle. Üç yıldız sınırı 12. İlk oyun sonundaki yıldız açıklamasını kontrol edin. |
| 30 | 6/8 | 4/8 | İki yenilgide de mücevher hedefi kaldı. |
| 40 | 6/8 | 5/8 | İki yenilgide de mücevher, birinde ayrıca skor eksik kaldı. |
| 120 | 6/8 | 4/8 | İki yenilgide de skor ve mücevher hedefleri eksik kaldı. |
| 200 | 4/8 | 1/8 | Dört yenilgide de skor ve mücevher hedefleri birlikte eksik kaldı. |

**Macera:** Zorluk değerlerini değiştirmeden önce son 5 hamlede hedefe katkı verebilecek mücevher sayısını ve oyuncunun bunları görüp görmediğini ölçün. İlk ve son bölüm, başarı hissi ve hedef okunabilirliği bakımından farklı test senaryoları gerektiriyor.

**Günlük:** Sekiz farklı günün altısı kazanıldı, altı galibiyetin tamamı üç yıldız aldı. İki yenilgide çizgi hedefi kaldı. Üç yıldızı kolay tutma kararıyla uyumlu. Daha uzun takvim örneğinde aynı hedeflerin art arda sıklığını da ölçün.

**Özel Sonsuz:** Sekiz oyunda ortalama 75,13, ortanca 86 hamle. İki oyun 30 hamleden önce bitti. 203 tepside çözümsüz dağıtım bulunmadı. Özel rünün ne yaptığına dair ilk görsel ipucunun yardım açılmadan anlaşılıp anlaşılmadığı oyuncuyla sınanmalı.

## Arayüz, kayıt ve işletim

- **Temizleme ipucu:** Açık tonlu tahtada küçük altın işaretin görünürlüğü düşük. Önerilen görsel testi açık ve koyu taşlarda, başparmak tahtanın üzerindeyken yapın. İpucunun yeri anlatması kadar komşu hücreleri örtmemesi de önemli.
- **Oyun sonu:** Ödüllü devam seçeneği en belirgin eylem. Yeniden başlatma, paylaşma, kart kaydetme ve altını katlama aynı sonuç ekranında. İlk kullanıcıya “reklam izlemeden yeni oyuna başla” görevi verip ilk dokunuşu gözleyin. Yanlış dokunuş olursa yeniden oynama düğmesini belirginleştirin. Reklam sıklığını değiştirmeyi gerektirmiyor.
- **Mağaza:** İngilizce sahnede kaydırma alanı dahil 269 düğüm ve metni görünür olarak işaretli 96 kontrol sayıldı. Fiyatlar gelince mağaza tüm içeriği yeniden oluşturuyor. Kaydırırken gecikmeli fiyat yanıtı verip konum, odak ve kare süresini ölçün. Sayım tek başına takılma kanıtı değildir. [Mağaza yenilemesi](../scenes/ShopScene.gd#L53)
- **Dil ve gezinme:** Ana menü, mağaza, sezon kartı, haftalık lig, klan, Macera haritası ve oyun sahnesi Türkçe, İngilizce ve Almanca açıldı. 21 açılışta betik hatası görülmedi. 360 genişlikte dokuz Türkçe ekran görüntülendi. Uzun Almanca etiketler, sistem yazı ölçeği, çentikli ekran kenarları ve gerçek dokunma hedefleri ayrı görsel test gerektiriyor.
- **Bulut kaydı:** Bulut paketi ana ilerleme, sezon kartı ve günlük görevleri taşıyor. Aktif tahta ayrı kaydediliyor ve bu pakete girmiyor. Cihaz değişiminde yarım oyuna devam beklentisi varsa tahtayı sürüm bilgisiyle taşıyın. Önce iki cihazda aynı hesapla yarım oyun ve çakışan kayıt senaryosunu sınayın. [Bulut paketinin kapsamı](../autoload/CloudAccountManager.gd#L162)
- **Lig ve klan:** Simüle rakipler arayüzde belirtiliyor. Tanıtım metninin de mevcut deneyimle uyumlu olması gerekir. [Haftalık lig](../scenes/WeeklyCohort.gd#L248) · [Klan](../scenes/ClanScene.gd#L167)
- **Testlerin güvenilirliği:** 42 dosyadaki son çalıştırmada 1.026 PASS satırı ve taranan kalıplarda sıfır hata kaydedildi. Windows çalıştırıcısı alt sürecin çıkış kodunu denetlemiyor. Hiç PASS üretmeden hata koduyla çıkan örnek ekleyip tüm koşunun başarısız sayıldığını doğrulayın. Bazı süreçlerin çıkışında bir ObjectDB nesnesi uyarısı var. Nesnenin türünü ve tekrarlı oyunda sayısının artıp artmadığını ölçün. [Windows test çalıştırıcısı](../tests/run_all.ps1)
- **Yayın ve gerçek kullanım:** Test kimlikleri geliştirme kopyası için beklenen ayar. İmzalı APK üretildi. Son sürümde Play ödeme sonucu, reklam ödülü ve telefondaki uzun oturum henüz doğrulanmadı. Oyunda kalma hedefini değerlendirmek için onay veren oyuncularda mod bazında ilk 30 hamlede bitiş, tepsi başına temizleme ve ertesi gün geri dönüş birlikte izlenebilir. Bot sonuçlarından oyuncu bağlılığı çıkarılamaz.

## Önerilen uygulama sırası

1. Satın alımda kesinti ve reklamdan dönüş için tekrarlanabilir test oluşturun. Bunları geçmeden ücretli ürün akışını hazır saymayın.
2. Normal Sonsuz girişini belirginleştirin. Son APK üzerinde aynı telefonda uzun oturumu ve yeni başlayanların ilk 30 hamlesini kaydedin.
3. Yalnızca bir değişkeni deneyin: önce çizgi önizlemesi. Hamle ömrü, erken bitiş ve temizleme sıklığını aynı başlangıç dizileriyle ve gerçek dokunuşla karşılaştırın.
4. Macera bölüm sayısını, sabit fiyatı ve bulut kaydının kullanıcıya verilen sözle uyumunu netleştirin. Ardından dar ekran ve dil matrisini tamamlayın.

Bu inceleme ürün fiyatlarını, zorluk eğrisini veya reklam sıklığını değiştirmedi.
