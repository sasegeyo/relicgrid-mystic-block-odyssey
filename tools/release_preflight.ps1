# RelicGrid — Google Play Store Yayın Ön Kontrol (Preflight) Betiği
# Kullanım: .\tools\release_preflight.ps1
Set-Location (Join-Path $PSScriptRoot "..")

$errors = @()
$warnings = @()

function Check-File($rel, $label) {
    if (-not (Test-Path $rel)) {
        $script:errors += "Eksik dosya ($label): $rel"
    } else {
        Write-Host "[OK] $label -> $rel" -ForegroundColor Green
    }
}

Write-Host "=== RelicGrid Play Store Yayın Ön Kontrolü ===" -ForegroundColor Cyan

# 1. Mağaza görselleri ve yasal belgeler
Check-File "store/icon_512.png" "Play Store 512x512 ikon"
Check-File "store/feature_graphic_1024x500.png" "Öne Çıkan Grafik 1024x500"
Check-File "store/magaza_metinleri_tr.md" "Mağaza metinleri (TR)"
Check-File "store/store_listing_en.md" "Mağaza metinleri (EN)"
Check-File "store/veri_guvenligi.md" "Veri Güvenliği (Data Safety) notları"
Check-File "store/icerik_derecelendirmesi.md" "İçerik Derecelendirmesi (IARC) notları"
Check-File "docs/privacy_policy.html" "Gizlilik Politikası HTML"
Check-File ".github/workflows/android-release-aab.yml" "Release AAB CI iş akışı"

$shots = Get-ChildItem "store/screenshots" -Filter "*.png" -ErrorAction SilentlyContinue
if ($null -eq $shots -or $shots.Count -lt 2) {
    $errors += "store/screenshots altında en az 2 ekran görüntüsü olmalı."
} else {
    Write-Host "[OK] Ekran görüntüleri: $($shots.Count) adet" -ForegroundColor Green
}

# 2. export_presets.cfg Release AAB kontrolleri
if (Test-Path "export_presets.cfg") {
    $ep = Get-Content "export_presets.cfg" -Raw
    if ($ep -notmatch 'name="Android Release AAB"') { $errors += "export_presets.cfg içinde 'Android Release AAB' ön ayarı yok." }
    if ($ep -notmatch 'gradle_build/use_gradle_build=true') { $errors += "Release AAB için gradle_build/use_gradle_build=true olmalı." }
    if ($ep -notmatch 'gradle_build/export_format=1') { $errors += "Release AAB için export_format=1 (AAB) olmalı." }
    if ($ep -notmatch 'architectures/arm64-v8a=true') { $errors += "Play Store 64-bit zorunluluğu: architectures/arm64-v8a=true olmalı." }
    if ($ep -notmatch 'gradle_build/target_sdk="36"') { $warnings += "target_sdk 36 değil; Play Store güncel hedef API gereksinimini kontrol edin." }
    if ($ep -match 'keystore/release_password="[^"]+"') { $errors += "GÜVENLİK: export_presets.cfg içine keystore şifresi yazılmış!" }
    Write-Host "[OK] export_presets.cfg Release AAB ayarları kontrol edildi" -ForegroundColor Green
} else {
    $errors += "export_presets.cfg bulunamadı."
}

# 3. Kural 7: Kod içinde gerçek AdMob kimliği veya depoda keystore olmamalı
$trackedKeystores = git ls-files "*.keystore" "*.jks" "*.p12" 2>$null
if ($trackedKeystores) {
    $errors += "GÜVENLİK (Kural 7): Depoda izlenen keystore dosyası var: $trackedKeystores"
} else {
    Write-Host "[OK] Depoda keystore dosyası yok" -ForegroundColor Green
}

$realAdmob = Select-String -Path (Get-ChildItem -Recurse -Include *.gd | Where-Object { $_.FullName -notmatch "\\archive\\" }) -Pattern "ca-app-pub-(?!3940256099942544)\d{16}" -ErrorAction SilentlyContinue
if ($realAdmob) {
    $errors += "GÜVENLİK (Kural 7): GDScript içinde gerçek AdMob kimliği tespit edildi!"
} else {
    Write-Host "[OK] GDScript kodunda gerçek AdMob kimliği yok" -ForegroundColor Green
}

# 4. config/sdk_config.json üretim kimlikleri uyarısı
if (Test-Path "config/sdk_config.json") {
    $sdk = Get-Content "config/sdk_config.json" -Raw | ConvertFrom-Json
    if ([string]::IsNullOrWhiteSpace($sdk.admob_app_id)) {
        $warnings += "config/sdk_config.json içinde admob_app_id boş (yayın öncesi CI secret SDK_CONFIG_JSON veya yerel değer girilmeli)."
    }
    if ([string]::IsNullOrWhiteSpace($sdk.play_games_app_id)) {
        $warnings += "config/sdk_config.json içinde play_games_app_id boş (Play Console Play Games Services oluşturunca girilmeli)."
    }
}

Write-Host ""
if ($warnings.Count -gt 0) {
    Write-Host "UYARILAR ($($warnings.Count)):" -ForegroundColor Yellow
    $warnings | ForEach-Object { Write-Host "  ! $_" -ForegroundColor Yellow }
}
if ($errors.Count -gt 0) {
    Write-Host "HATALAR ($($errors.Count)):" -ForegroundColor Red
    $errors | ForEach-Object { Write-Host "  X $_" -ForegroundColor Red }
    exit 1
}
Write-Host "PREFLIGHT BAŞARILI: Kritik engel yok." -ForegroundColor Green
exit 0
