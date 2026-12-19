extends SceneTree
## Multi-touch (parmak indeksi kilidi + sürüklerken yanlışlıkla döndürmeyi engelleme) testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_multi_touch.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _make_touch(idx: int, pressed: bool, pos: Vector2) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.pressed = pressed
	e.position = pos
	return e


func _make_drag(idx: int, pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	return e


func _run() -> void:
	await process_frame
	var gs := root.get_node_or_null("/root/GameState")
	_assert(gs != null, "GameState autoload mevcut")
	if gs == null:
		quit(1)
		return

	var tray_script = load("res://scripts/PieceTray.gd")
	var tray: Control = tray_script.new()
	tray.position = Vector2(0, 800)
	tray.size = Vector2(720, 260)
	root.add_child(tray)
	await process_frame

	# Slot 0: asimetrik 1x3 yatay parça (width=3, height=1)
	tray.slots = [
		{"id": "bar3", "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)], "width": 3, "height": 1, "color_idx": 0},
		{"id": "sq2", "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)], "width": 2, "height": 2, "color_idx": 1},
		{}
	]

	var rotated_count: Array[int] = [0]
	var sym_rejected: Array[int] = [0]
	tray.piece_rotated.connect(func() -> void:
		rotated_count[0] += 1
		gs.consume_booster("rotate")
	)
	tray.symmetric_rotate_rejected.connect(func() -> void:
		sym_rejected[0] += 1
	)

	gs.boosters["rotate"] = 2

	# 1. Parmak 0 ile slot 0'dan sürükleme başlat
	var slot0_local: Vector2 = tray._get_slot_rect(0).get_center()
	var slot0_global: Vector2 = tray.get_global_transform() * slot0_local
	tray._gui_input(_make_touch(0, true, slot0_local))
	_assert(tray._dragging_slot == 0, "Parmak 0 ile slot 0 sürükleme başladı")
	_assert(tray._drag_touch_index == 0, "Aktif parmak indeksi 0 olarak kilitlendi")

	# 2. Parmak 0 ile hareket
	var p0_move := Vector2(300, 500)
	tray._input(_make_drag(0, p0_move))
	_assert(tray._drag_pointer_global.is_equal_approx(p0_move), "Parmak 0 hareketi parçayı taşıdı")

	# 3. Parmak 1 ile hareket -> parça zıplamamalı!
	tray._input(_make_drag(1, Vector2(650, 100)))
	_assert(tray._drag_pointer_global.is_equal_approx(p0_move), "Parmak 1 sürüklemesi aktif parçayı zıplatmadı")

	tray._input(_make_touch(1, true, Vector2(600, 400)))
	_assert(int(tray.slots[0]["width"]) == 3, "İkinci parmak parçayı döndürmedi")
	_assert(rotated_count[0] == 0, "Normal sürüklemede döndürme sinyali yok")
	_assert(gs.get_booster_count("rotate") == 2, "Stok korundu")

	# 5. Parmak 1 kalkışı -> sürükleme erken bitmemeli!
	tray._input(_make_touch(1, false, Vector2(600, 400)))
	_assert(tray._dragging_slot == 0 and tray._drag_touch_index == 0, "İkinci parmak kalkınca sürükleme erken bitmedi")

	# 6. Döndür güçlendiricisi 0 iken ikinci parmak dokunuşu -> döndürmemeli (ekonomi korunur)
	gs.boosters["rotate"] = 0
	tray._input(_make_touch(1, true, Vector2(600, 400)))
	_assert(int(tray.slots[0]["width"]) == 3 and int(tray.slots[0]["height"]) == 1, "Döndür güçlendiricisi 0 iken parça dönmedi")
	_assert(rotated_count[0] == 0, "Güçlendirici yokken piece_rotated yayılmadı")

	# 7. Parmak 0 kalkışı -> sürükleme bitmeli
	tray._input(_make_touch(0, false, p0_move))
	_assert(tray._dragging_slot == -1 and tray._drag_touch_index == -1, "Parmak 0 kalkınca sürükleme tamamlandı ve kilit sıfırlandı")

	gs.boosters["rotate"] = 2
	tray.set_rotate_targeting(true)
	tray._gui_input(_make_touch(0, true, tray._get_slot_rect(1).get_center()))
	_assert(sym_rejected[0] == 1 and gs.get_booster_count("rotate") == 2, "Simetrik parça stok harcamadı")
	tray._gui_input(_make_touch(0, true, slot0_local))
	_assert(rotated_count[0] == 1 and tray.slots[0]["width"] == 1, "Etkin Döndür parçayı bir kez çevirdi")
	_assert(not tray.rotate_mode_active and gs.get_booster_count("rotate") == 1, "Tek kullanım sonrası hedefleme kapandı")

	tray.queue_free()

	if _failures.is_empty():
		print("=== ALL MULTI-TOUCH TESTS PASSED ===")
		quit(0)
	else:
		print("=== MULTI-TOUCH TESTS FAILED (%d) ===" % _failures.size())
		for f in _failures:
			print("  - ", f)
		quit(1)
