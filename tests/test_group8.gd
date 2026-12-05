extends SceneTree
## Grup 8 (Sezon kartı ve ızgara performansı) doğrulama testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/test_group8.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _count_buttons(n: Node) -> int:
	var k: int = 0
	var stack: Array = [n]
	while not stack.is_empty():
		var x: Node = stack.pop_back()
		for ch in x.get_children():
			stack.append(ch)
		if x is Button and not x.is_queued_for_deletion():
			k += 1
	return k


func _run() -> void:
	var tm = root.get_node("ThemeManager")
	var bp = root.get_node("BattlePass")
	tm.lang = "tr"

	# =========================================================================
	# 1) Sezon kartı: sanallaştırma
	# =========================================================================
	bp.xp = 12 * bp.XP_PER_TIER + 200
	bp.claimed_free = [1, 2, 3]
	var bps: Node = (load("res://scenes/BattlePassScene.tscn") as PackedScene).instantiate()
	root.add_child(bps)
	await _frames(6)
	var n_cards: int = bps._free_btns.size()
	_assert(n_cards > 0 and n_cards < bp.TIER_COUNT, "Sezon: sadece görünen kademelerin kartları kurulu (%d / %d)" % [n_cards, bp.TIER_COUNT])
	_assert(bps._prem_btns.size() == n_cards, "Sezon: ücretsiz ve premium kart sayısı eşit")
	var cur_tier: int = bp.get_tier()
	var rng_t: Vector2i = bps.visible_tier_range()
	_assert(rng_t.x <= cur_tier and cur_tier <= rng_t.y and bps._free_btns.has(cur_tier), "Sezon: açılışta oyuncunun kademesi (%d) görünür ve kartı var" % cur_tier)
	var btn_before: int = _count_buttons(bps)

	# En üste kaydır: eski kartlar silinir, yenileri kurulur
	bps._scroll.scroll_vertical = 0
	await _frames(4)
	var top_rng: Vector2i = bps.visible_tier_range()
	_assert(bps._free_btns.has(bp.TIER_COUNT), "Sezon: en üste kaydırınca son kademe kartı kuruldu")
	_assert(not bps._free_btns.has(cur_tier) or top_rng.x <= cur_tier, "Sezon: görünmeyen kademenin kartı silindi")
	var all_in: bool = true
	for t in bps._free_btns.keys():
		if int(t) < top_rng.x or int(t) > top_rng.y:
			all_in = false
	_assert(all_in, "Sezon: kurulu her kart görünür aralıkta (%d-%d)" % [top_rng.x, top_rng.y])
	_assert(bps._free_btns.size() < bp.TIER_COUNT, "Sezon: kaydırmada kart sayısı sınırlı kalıyor (%d)" % bps._free_btns.size())

	# En alta kaydır
	bps._scroll.scroll_vertical = 1000000
	await _frames(4)
	_assert(bps._free_btns.has(1), "Sezon: en alta kaydırınca 1. kademe kartı kuruldu")
	var btn_after: int = _count_buttons(bps)
	_assert(absi(btn_after - btn_before) <= 2 * (2 * bps.CARD_BUFFER_ROWS + 6), "Sezon: kaydırma sonrası düğüm sayısı şişmiyor (%d → %d)" % [btn_before, btn_after])

	# Al: görünür karttan alım hâlâ çalışıyor
	var claim_t: int = 4
	if not bps._free_btns.has(claim_t):
		bps._sync_visible_cards(true)
	var cb: Button = bps._free_btns.get(claim_t, null)
	_assert(cb != null, "Sezon: alınabilir kademe (%d) kartı mevcut" % claim_t)
	if cb != null:
		bps._scroll_drag_moved = false
		cb.pressed.emit()
		await _frames(3)
		_assert(bp.is_claimed(claim_t, false), "Sezon: sanallaştırılmış karttan ödül alındı")
	# Hızlı ileri-geri kaydırmada çökme / sızıntı yok
	for i in range(20):
		bps._scroll.scroll_vertical = (i * 977) % 20000
		await process_frame
	await _frames(3)
	var leak_ok: bool = true
	for t in bps._free_btns.keys():
		if not is_instance_valid(bps._free_btns[t]) or not is_instance_valid(bps._prem_btns.get(t, null)):
			leak_ok = false
	_assert(leak_ok and bps._free_btns.size() < bp.TIER_COUNT, "Sezon: hızlı kaydırmada geçersiz kart yok, sayı sınırlı (%d)" % bps._free_btns.size())
	bps.queue_free()
	await _frames(2)

	# =========================================================================
	# 2) Tahta: sabit / hareketli katman ayrımı
	# =========================================================================
	var LevelGeneratorCls := load("res://scripts/LevelGenerator.gd")
	var board = load("res://scripts/GridBoard.gd").new()
	board.size = Vector2(640, 640)
	root.add_child(board)
	var mask8: Dictionary = LevelGeneratorCls.build_architecture_mask(LevelGeneratorCls.ArchType.CLASSIC_8X8)
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	await _frames(3)
	var layer: Control = board._static_layer
	_assert(layer != null and is_instance_valid(layer) and layer.show_behind_parent, "Tahta: sabit katman var ve tahtanın arkasında")
	_assert(layer != null and layer.get_index() == 0, "Tahta: sabit katman ilk çocuk")
	var draws: Array = [0]
	layer.draw.connect(func() -> void: draws[0] += 1)
	await _frames(20)
	var idle_draws: int = draws[0]
	_assert(idle_draws == 0, "Tahta: boşta sabit katman yeniden çizilmiyor (%d)" % idle_draws)

	var piece: Dictionary = {
		"id": "t8_dom", "tier": 0, "cells": [Vector2i(0, 0), Vector2i(1, 0)],
		"width": 2, "height": 1, "palette_id": "jade", "rune_id": 0, "special_rune": false, "specs": {}
	}
	var res: Dictionary = board.place_piece(piece, Vector2i(0, 0))
	_assert(bool(res.get("placed", false)), "Tahta: parça yerleşti")
	_assert(board._is_dynamic_cell(0, 0, board.cells[0][0]), "Tahta: yeni yerleşen taş (pop animasyonu) hareketli katmanda")
	await _frames(3)
	var after_place: int = draws[0]
	_assert(after_place >= 1, "Tahta: yerleştirme sabit katmanı yeniden çizdirdi")
	# pop animasyonu bitince taş sabit katmana geçer
	await _frames(30)
	_assert(float(board.cells[0][0].get("pop_t", 1.0)) >= 1.0 and not board._is_dynamic_cell(0, 0, board.cells[0][0]), "Tahta: animasyon bitince taş sabit katmana geçti")
	_assert(draws[0] > after_place, "Tahta: animasyon bitişi sabit katmanı güncelledi")

	# Dışarıdan (dirty işaretlemeden) değişiklik SIG_CHECK_FRAMES içinde yakalanır
	await _frames(5)
	var before_ext: int = draws[0]
	board.cells[5][5]["occupied"] = true
	board.cells[5][5]["palette_id"] = "jade"
	board.cells[5][5]["pop_t"] = 1.0
	await _frames(board.SIG_CHECK_FRAMES + 3)
	_assert(draws[0] > before_ext, "Tahta: işaretlenmemiş değişiklik %d kare içinde yakalandı" % board.SIG_CHECK_FRAMES)

	# Hareketli hücreler: yıldırım, özel rün, mühür, hayalet temizleme satırı
	var c_l: Dictionary = board.cells[5][5].duplicate()
	c_l["lightning"] = true
	_assert(board._is_dynamic_cell(5, 5, c_l), "Tahta: yıldırımlı taş hareketli katmanda")
	var c_s: Dictionary = board.cells[5][5].duplicate()
	c_s["special_rune"] = true
	_assert(board._is_dynamic_cell(5, 5, c_s), "Tahta: özel rün hareketli katmanda")
	var c_c: Dictionary = board.cells[5][5].duplicate()
	c_c["obstacle"] = LevelGeneratorCls.ObstacleType.CURSED_SEAL
	_assert(board._is_dynamic_cell(5, 5, c_c), "Tahta: lanetli mühür hareketli katmanda")
	board.ghost_clear_rows.append(5)
	_assert(board._is_dynamic_cell(5, 5, board.cells[5][5]), "Tahta: hayalet temizleme satırındaki taş hareketli katmanda")
	board.ghost_clear_rows.clear()
	_assert(not board._is_dynamic_cell(5, 5, board.cells[5][5]), "Tahta: sıradan oturmuş taş sabit katmanda")
	var empty_cell: Dictionary = board.cells[7][7]
	_assert(not board._is_dynamic_cell(7, 7, empty_cell), "Tahta: boş hücre hareketli sayılmıyor")

	# Tema değişimi sabit katmanı yeniler
	await _frames(3)
	var before_theme: int = draws[0]
	tm.dark_mode = not tm.dark_mode
	await _frames(board.SIG_CHECK_FRAMES + 3)
	_assert(draws[0] > before_theme, "Tahta: tema (koyu/açık) değişince sabit katman yenilendi")
	tm.dark_mode = not tm.dark_mode

	# Puan/kural aynı: satır temizleme sonucu değişmedi
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	for c in range(6):
		board.cells[3][c]["occupied"] = true
		board.cells[3][c]["palette_id"] = "jade"
	var res2: Dictionary = board.place_piece(piece, Vector2i(6, 3))
	_assert(int(res2.get("lines_cleared", 0)) == 1, "Tahta: satır temizleme kuralı aynı (1 satır)")
	var row_empty: bool = true
	for c in range(8):
		if bool(board.cells[3][c]["occupied"]):
			row_empty = false
	_assert(row_empty, "Tahta: temizlenen satır boşaldı")

	board.queue_free()
	await _frames(2)

	print("\n=== GRUP 8: %d hata ===" % _failures.size())
	quit(1 if _failures.size() > 0 else 0)
