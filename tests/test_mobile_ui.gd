extends SceneTree

var failures := 0


func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + msg)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var tm = root.get_node("ThemeManager")
	for font in [tm.font_body, tm.font_display]:
		var supported := true
		for ch in "İşğıöüç":
			supported = supported and font.base_font.has_char(ch.unicode_at(0))
		check(supported, "Nunito Türkçe karakterleri içeriyor")
	var a = tm.make_button("A")
	var b2 = tm.make_button("B")
	root.add_child(a)
	check(is_same(a.get_theme_stylebox("normal"), b2.get_theme_stylebox("normal")), "Aynı stil düğmeler arasında paylaşılıyor")
	a.button_down.emit()
	a.button_up.emit()
	check(a.has_meta("_press_tw"), "İlk basış ve bırakma animasyonu başladı")
	a.queue_free()
	b2.free()
	var library = load("res://scripts/PieceLibrary.gd")
	var background := Color("#293454").srgb_to_linear().get_luminance()
	for id in library.PALETTE_ORDER:
		var fill: Color = library.get_palette(id)["fill"]
		var ratio := (fill.srgb_to_linear().get_luminance() + 0.05) / (background + 0.05)
		check(ratio >= 3.0, "%s %.2f" % [id, ratio])
	var gs = root.get_node("GameState")
	var menu_scene = load("res://scenes/MainMenu.tscn")
	var menu = menu_scene.instantiate()
	root.add_child(menu)
	await process_frame
	check(menu._selected_mode == gs.PlayMode.MODE_NORMAL_ENDLESS, "İlk OYNA normal sonsuz")
	check(menu._active_overlay == null and Engine.has_meta("first_menu_session"), "İlk menüde ek pencere yok")
	menu._select_mode(gs.PlayMode.MODE_SPECIAL_ENDLESS)
	check(menu._selected_mode == gs.PlayMode.MODE_SPECIAL_ENDLESS, "Özel seçimi pencere açmıyor")
	menu.queue_free()
	await process_frame
	gs.active_mode = gs.PlayMode.MODE_NORMAL_ENDLESS
	var game = load("res://scenes/GameScene.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	for n in [0, 1, 2, 3]:
		game._on_combo_changed(n, 1, 3)
		check(game._combo_grace_row.visible == (n >= 2), "Kombo eşiği %d" % n)
	for b in game._quick_booster_btns.values():
		check(b.size.y >= 96 and b.size.x >= 96, "Güçlendirici en az 48 dp")
	check(game.grid_board.get_board_global_rect().size.x >= 720 * 0.92, "Tahta genişliği")
	var board = game.grid_board
	var dot := {"cells": [Vector2i.ZERO], "width": 1, "height": 1}
	var origin: Vector2 = board.get_cell_global_center(2, 2)
	var step: float = board.cell_size + board.cell_gap
	board.update_hover_preview(dot, origin)
	var near = board.update_hover_preview(dot, origin + Vector2(0.51 * step, 0))
	check(near.anchor == Vector2i(2, 2), "Hücre sınırında titreşim önlendi")
	var far = board.update_hover_preview(dot, origin + Vector2(0.54 * step, 0))
	check(far.anchor == Vector2i(3, 2), "Bilinçli kaydırma yeni hücreye geçti")
	board.clear_ghost_preview()
	var tray = game.piece_tray
	var masks_ok := true
	for n in 8:
		var row := 255 << (8 * n)
		var column := 0x0101010101010101 << n
		masks_ok = masks_ok and tray._full_axes(row) != 0 and tray._full_axes(column) != 0
		masks_ok = masks_ok and tray._full_axes(row ^ (1 << (8 * n))) == 0 and tray._full_axes(column ^ (1 << n)) == 0
	check(masks_ok, "8 satır ve 8 sütun tam ve eksik durumda tanındı")
	for y in 8:
		for x in 8:
			board.cells[y][x].occupied = y in [0, 4] and x < 5
	tray.refill_tray()
	check(tray.last_plan_solvable and tray.last_plan_lines >= 2, "İki hazır çizgide ardışık temizleme planı")
	tray._update_clear_hint(1.3)
	var hint = tray._hint_move
	check(not hint.is_empty() and board.can_place_piece(tray.slots[hint.slot], hint.anchor), "İpucu geçerli yere işaret ediyor")
	tray.set_interaction_locked(true)
	tray._update_clear_hint(0.1)
	check(tray._hint_move.is_empty(), "Duraklatmada ipucu kapanıyor")
	tray.set_interaction_locked(false)
	var pool = library.get_all_shapes()
	for y in 8:
		for x in 8:
			board.cells[y][x].occupied = x < 5 and x != y
	board.cells[0][0].occupied = true
	var crowded = tray._chain_trio(pool)
	check(crowded.size() == 3, "Yoğun tahtada üç parçalık yol bulundu")
	var small_only := true
	for shape in crowded:
		small_only = small_only and shape.cells.size() <= 3
	check(small_only, "Yoğun tahtada dar boşluklara uygun parçalar seçildi")
	var square = library.get_shape_by_id("sq_3x3")
	for y in 8:
		for x in 8:
			board.cells[y][x].occupied = (y == 2 and x != 5) or (x % 3 == 1 and y not in [2, 6])
	var original := [square, square, square]
	var adjusted = tray._flexible_trio(original, pool)
	var snapshot = tray._board_snapshot()
	var plan = tray._sim_eval_tray(snapshot, adjusted)
	check(original[0].id == "sq_3x3" and adjusted[0].id != original[0].id, "Dar alanda plan kopyası değişti")
	check(plan.solvable and plan.lines >= 1, "Dar tahtada üç parça sığıyor ve çizgi temizleniyor")
	check(not (adjusted[0].id == adjusted[1].id and adjusted[1].id == adjusted[2].id), "Üç özdeş kurtarıcı verilmedi")
	var sweep = load("res://scripts/RuneSweep.gd").new()
	root.add_child(sweep)
	sweep.play([1], [], Vector2.ZERO, Vector2.ZERO, 50, 8, 8, false, Color.CORAL, true)
	check(sweep._consecutive and sweep._tint == Color.CORAL, "Ardışık temizlemede taş renginde çift rün")
	sweep.play([], [1], Vector2.ZERO, Vector2.ZERO, 50, 8, 8, false, Color.SKY_BLUE, false)
	check(not sweep._consecutive and sweep._tint == Color.SKY_BLUE, "Yeni tek temizlemede iz sıfırlanıyor")
	sweep.queue_free()
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)
