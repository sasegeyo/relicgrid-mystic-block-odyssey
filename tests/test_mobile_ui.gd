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
	var library = load("res://scripts/PieceLibrary.gd")
	var background := Color("#293454").srgb_to_linear().get_luminance()
	for id in library.PALETTE_ORDER:
		var fill: Color = library.get_palette(id)["fill"]
		var ratio := (fill.srgb_to_linear().get_luminance() + 0.05) / (background + 0.05)
		check(ratio >= 3.0, "%s %.2f" % [id, ratio])
	var gs = root.get_node("GameState")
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
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)
