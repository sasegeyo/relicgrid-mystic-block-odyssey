#!/bin/bash
# Bütün testleri çalıştırır. Kullanım:  GODOT=/yol/Godot_v4.7.2-stable_console.exe bash tests/run_all.sh
# Testler oyuncunun kayıtlarına dokunmaz: kayıtlar user://_test/ klasörüne gider ve her testte sıfırlanır (scripts/TestMode.gd).
cd "$(dirname "$0")/.." || exit 2
G="${GODOT:-godot}"
P=0; F=0
for f in tests/test_*.gd; do
  out=$(timeout 600 "$G" --headless --path . -s "res://$f" 2>&1)
  child_exit=$?
  p=$(echo "$out" | grep -c "PASS")
  f2=$(echo "$out" | grep -c "FAIL\|SCRIPT ERROR\|Parse Error")
  if [ "$child_exit" -ne 0 ]; then echo "Godot çıkış kodu $child_exit"; f2=$((f2+1)); fi
  P=$((P+p)); F=$((F+f2))
  printf "%-45s geçti=%-4d kaldı=%d\n" "$f" "$p" "$f2"
  [ "$f2" -gt 0 ] && echo "$out" | grep "FAIL\|SCRIPT ERROR\|Parse Error" | head -8
done
echo "TOPLAM geçti=$P kaldı=$F"
[ "$F" -eq 0 ]
