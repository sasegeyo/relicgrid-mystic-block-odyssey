extends SceneTree
## Oynanış yükseltme testleri: dokunmatik Çekiç/Bomba önizlemesi, Yıldırım (+) önizlemesi,
## patron desen çeşitliliği, avuç kenar teması koruması ve kombo ses merdiveni.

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
	var LG = load("res://scripts/LevelGenerator.gd")
	var GB = load("res://scripts/GridBoard.gd")
	var PT = load("res://scripts/PieceTray.gd")
	var AM = root.get_node_or_null("/root/AudioManager")
	var GS = root.get_node_or_null("/root/GameState")

	# 1) Kombo ses merdiveni kesin artan ve <= 1.25 tavanlı
	var pitches: Array = AM.COMBO_SCALE_PITCHES
	var mono_inc: bool = pitches.size() >= 6 and float(pitches[pitches.size() - 1]) <= 1.25
	for i in range(1, pitches.size()):
		if float(pitches[i]) <= float(pitches[i - 1]):
			mono_inc = false
	_assert(mono_inc, "COMBO_SCALE_PITCHES kesin artan ve <= 1.25 tavanlı")

	# 2) Dokunmatik Çekiç press-drag-release hedef önizlemesi + tahta dışı iptal
	var board: Control = GB.new()
	board.size = Vector2(640, 640)
	root.add_child(board)
	await process_frame
	board.setup_from_level(LG.generate_normal_endless_level())
	# (2,2) ve (3,3) hücrelerini doldur
	board.cells[2][2]["occupied"] = true
	board.cells[3][3]["occupied"] = true
	board.set_booster_targeting("hammer")
	var p22: Vector2 = board.get_cell_rect(2, 2).get_center()
	var p33: Vector2 = board.get_cell_rect(3, 3).get_center()
	# Parmağı (2,2)'ye bas: hemen kırmamalı, önizleme göstermeli (emüle fare olayı da baypas edememeli)
	board._gui_input(_make_touch(0, true, p22))
	var emu_mb := InputEventMouseButton.new()
	emu_mb.button_index = MOUSE_BUTTON_LEFT
	emu_mb.pressed = true
	emu_mb.position = p22
	emu_mb.device = InputEvent.DEVICE_ID_EMULATION
	board._gui_input(emu_mb)
	_assert(bool(board.cells[2][2]["occupied"]), "Çekiç dokunuş ve emüle fare anında taşı hemen kırmaz (önizleme açılır)")
	_assert(board._booster_hover_cell == Vector2i(2, 2), "Çekiç önizleme hücresi (2,2) olarak ayarlandı")
	# Parmağı (3,3)'e sürükle: önizleme (3,3)'e kayar
	board._gui_input(_make_drag(0, p33))
	_assert(board._booster_hover_cell == Vector2i(3, 3), "Çekiç sürükleme önizlemeyi (3,3)'e taşıdı")
	# Parmağı tahtanın dışına çekip bırak: iki taş da sağlam kalır
	board._gui_input(_make_touch(0, false, Vector2(-50, -50)))
	_assert(bool(board.cells[2][2]["occupied"]) and bool(board.cells[3][3]["occupied"]), "Tahta dışında bırakınca Çekiç iptal olur")
	# Şimdi (3,3)'e basıp (3,3)'te bırak: yalnızca (3,3) kırılır
	board._gui_input(_make_touch(0, true, p33))
	board._gui_input(_make_touch(0, false, p33))
	_assert(bool(board.cells[2][2]["occupied"]) and not bool(board.cells[3][3]["occupied"]), "Parmak bırakılınca hedeflenen (3,3) taşı kırıldı")

	# 3) Yıldırım (+) artı patlama önizlemesi
	board.setup_from_level(LG.generate_normal_endless_level())
	# 0. satırı 0..6 doldur, (7,0) boş kalsın
	for c in range(7):
		board.cells[0][c]["occupied"] = true
	var lightning_piece: Dictionary = {
		"id": "mono_1",
		"cells": [Vector2i(0, 0)],
		"width": 1,
		"height": 1,
		"palette_id": "jade",
		"rune_id": 0,
		"specs": {"type": "lightning"}
	}
	var sim: Dictionary = board._simulate_completed_lines(lightning_piece, Vector2i(7, 0))
	_assert((sim["rows"] as Array).has(0) and (sim["cols"] as Array).has(7), "Yıldırım parçası satırı tamamlarken sütun (+) patlamasını da önizler")

	# 4) Patron desenleri birbirinden farklı, deterministik, özel rünlü ve adlandırılmış
	var cfg40: Dictionary = LG.generate_campaign_level(40)
	var b40: Array = cfg40["initial_cells"]
	var b50: Array = LG.generate_campaign_level(50)["initial_cells"]
	var b60: Array = LG.generate_campaign_level(60)["initial_cells"]
	_assert(str(b40) != str(b50) and str(b50) != str(b60), "Ardışık patron bölümleri farklı taktiksel taş desenlerine sahip")
	var boss_tile_n: int = 0
	for c_item in b40:
		if bool(c_item.get("boss_tile", false)):
			boss_tile_n += 1
	_assert(boss_tile_n == b40.size() and str(cfg40.get("boss_pattern", "")) != "", "Patron bölümü görsel patron taşları ve desen adına sahip")
	board.setup_from_level(cfg40)
	_assert(board.is_boss_board, "Patron bölümünde GridBoard.is_boss_board etkin")

	# 5) Akıllı Revive: merkez boşken sağ-alt köşedeki en yoğun 3x3 bölgeyi temizler
	board.setup_from_level(LG.generate_normal_endless_level())
	for rr in range(5, 8):
		for cc in range(5, 8):
			board.cells[rr][cc]["occupied"] = true
	var rev_center: Vector2i = board.clear_densest_area(1)
	_assert(rev_center == Vector2i(6, 6) and board.get_occupied_count() == 0, "Akıllı Revive ortası boş tahtada en yoğun 3x3 (6,6) bölgeyi temizledi")

	# 6) Sığmayan konumda geçersiz hayalet ipucu hücreleri dolar ve temizlenir
	board.cells[4][4]["occupied"] = true
	var p44: Vector2 = board.get_cell_global_center(4, 4)
	var h_inv: Dictionary = board.update_hover_preview({"id": "mono_1", "cells": [Vector2i(0, 0)], "width": 1, "height": 1, "palette_id": "jade", "rune_id": 0}, p44)
	_assert(not bool(h_inv["valid"]) and not board._ghost_invalid_cells.is_empty(), "Dolu hücre üstünde geçersiz hayalet ipucu üretildi")
	board.clear_ghost_preview()
	_assert(board._ghost_invalid_cells.is_empty(), "clear_ghost_preview geçersiz hayalet ipucunu temizledi")

	# 7) İkinci parmak avuç/kenar koruması (x < 24 kenar teması Döndür harcamamalı)
	var tray: Control = PT.new()
	tray.position = Vector2(0, 800)
	tray.size = Vector2(720, 260)
	root.add_child(tray)
	await process_frame
	tray.slots = [
		{"id": "bar3", "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)], "width": 3, "height": 1, "color_idx": 0},
		{},
		{}
	]
	GS.boosters["rotate"] = 2
	var s0: Vector2 = tray._get_slot_rect(0).get_center()
	tray._gui_input(_make_touch(0, true, s0))
	tray._input(_make_touch(1, true, Vector2(8, 500)))
	_assert(int(tray.slots[0]["width"]) == 3, "Ekran kenarındaki avuç teması (x=8) yanlışlıkla Döndür tetiklemedi")
	tray._input(_make_touch(0, false, s0))

	# 8) Tur ortasında Yenile kullanılınca round_moves sıfırlanır (Kombo Grace 0'a düşmez)
	tray.grid_board = board
	board.streak_count = 3
	board.round_moves = 2
	tray.use_refresh_booster()
	_assert(board.round_moves == 0, "Yenile güçlendiricisi tur sayacını (round_moves) sıfırladı")

	tray.queue_free()
	board.queue_free()

	if _failures.is_empty():
		print("=== ALL GAMEPLAY POLISH TESTS PASSED ===")
		quit(0)
	else:
		print("FAILURES: %d" % _failures.size())
		quit(1)
