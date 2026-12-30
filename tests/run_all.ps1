# Bütün testleri çalıştırır. Kullanım:  $env:GODOT = "C:\...\Godot_v4.7.2-stable_win64_console.exe"; .\tests\run_all.ps1
# Testler oyuncunun kayıtlarına dokunmaz: kayıtlar user://_test/ klasörüne gider ve her testte sıfırlanır (scripts/TestMode.gd).
Set-Location (Join-Path $PSScriptRoot "..")
$g = if ($env:GODOT) { $env:GODOT } else { "godot" }
$pass = 0; $fail = 0
foreach ($t in Get-ChildItem tests -Filter "test_*.gd" | Sort-Object Name) {
    $out = & $g --headless --path . -s "res://tests/$($t.Name)" 2>&1 | Out-String
    $childExit = $LASTEXITCODE
    $lines = $out -split "`r?`n"
    $p = @($lines | Where-Object { $_ -match "PASS" }).Count
    $bad = @($lines | Where-Object { $_ -match "FAIL|SCRIPT ERROR|Parse Error" })
    if ($childExit -ne 0) { $bad += "Godot çıkış kodu $childExit" }
    $pass += $p; $fail += $bad.Count
    "{0,-45} geçti={1,-4} kaldı={2}" -f "tests/$($t.Name)", $p, $bad.Count
    $bad | Select-Object -First 8
}
"TOPLAM geçti=$pass kaldı=$fail"
if ($fail -gt 0) { exit 1 }
