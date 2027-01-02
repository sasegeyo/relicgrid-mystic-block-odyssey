extends Control
## Oyuncu Profili, Ömür Boyu İstatistikler ve Başarımlar Paneli.

signal closed

var _scroll: ScrollContainer = null
var _saved_scroll_y: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 42
	_build_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_close()


func _close() -> void:
	AudioManager.play_ui_click()
	closed.emit()
	queue_free()


func _rebuild() -> void:
	if is_instance_valid(_scroll):
		_saved_scroll_y = _scroll.scroll_vertical
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_build_ui()
	if _saved_scroll_y > 0:
		_restore_scroll.call_deferred(_saved_scroll_y)


func _restore_scroll(y: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(_scroll):
		ThemeManager.sync_touch_scroll(_scroll, y)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.05, 0.04, 0.92)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := ThemeManager.make_card_panel(true, 24, 24)
	dialog.custom_minimum_size = Vector2(656, 980)
	center.add_child(dialog)
	ThemeManager.bind_backdrop_close(center, dialog, _close)
	ThemeManager.animate_modal_open(dialog, bg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	dialog.add_child(vb)

	# Üst başlık
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	var title := ThemeManager.make_title("PROFİL & İSTATİSTİK", 30, "gold_light", false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)

	var close_btn := ThemeManager.make_button("", 22, "stone", 14, "close")
	close_btn.custom_minimum_size = Vector2(56, 56)
	close_btn.pressed.connect(_close)
	header.add_child(close_btn)
	vb.add_child(header)

	# Oyuncu adı
	var name_lbl := ThemeManager.make_label(GameState.player_callsign, 22, "text_main", false)
	vb.add_child(name_lbl)

	# 2x2 İstatistik Kartları
	var stats_grid := GridContainer.new()
	stats_grid.columns = 2
	stats_grid.add_theme_constant_override("h_separation", 12)
	stats_grid.add_theme_constant_override("v_separation", 10)
	stats_grid.add_child(_make_stat_tile("TOPLAM OYUN", str(GameState.stat_games_played), ThemeManager.pick(Color("#6EE7B7"), Color("#2F9E74"))))
	stats_grid.add_child(_make_stat_tile("TEMİZLENEN SATIR", str(GameState.stat_lines_cleared), ThemeManager.pick(Color("#FDE047"), Color("#B5651D"))))
	stats_grid.add_child(_make_stat_tile("EN YÜKSEK KOMBO", "x%d" % GameState.stat_max_combo, ThemeManager.pick(Color("#F59E0B"), Color("#C26A0A"))))
	stats_grid.add_child(_make_stat_tile("TOPLAM SKOR", str(GameState.stat_total_score), ThemeManager.pick(Color("#93C5FD"), Color("#2F6FCF"))))
	vb.add_child(stats_grid)

	# Başarımlar Başlığı
	vb.add_child(ThemeManager.make_title("BAŞARIMLAR", 24, "gold_light", false))

	# Kaydırılabilir Başarım Listesi
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeManager.enable_touch_scroll(scroll)
	_scroll = scroll
	vb.add_child(scroll)

	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 10)
	scroll.add_child(list_vb)

	for ach in GameState.ACHIEVEMENTS:
		list_vb.add_child(_make_ach_row(ach))


func _make_stat_tile(label_txt: String, val_txt: String, accent: Color) -> PanelContainer:
	var td: Dictionary = ThemeManager.get_theme_data()
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", ThemeManager.make_card_style(td["card_dark"], td["border_stone"], 14, 14, 10))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.add_child(ThemeManager.make_label(label_txt, 14, "text_dim"))
	vb.add_child(ThemeManager.make_label(val_txt, 26, accent))
	card.add_child(vb)
	return card


func _make_ach_row(ach: Dictionary) -> PanelContainer:
	var aid: String = str(ach["id"])
	var prog: int = GameState.get_achievement_progress(ach)
	var target: int = maxi(1, int(ach["target"]))
	var claimed: bool = GameState.is_achievement_claimed(aid)
	var ready: bool = GameState.can_claim_achievement(ach)

	var td: Dictionary = ThemeManager.get_theme_data()
	var bg_col: Color = ThemeManager.variant_bg("amber_solid", Color("#2D220B")) if ready else (ThemeManager.variant_bg("emerald", Color("#12261C")) if claimed else td["card_dark"])
	var border_col: Color = Color("#F59E0B") if ready else (Color("#34D399") if claimed else td["border_stone"])

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", ThemeManager.make_card_style(bg_col, border_col, 14, 14, 12))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	card.add_child(hb)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 6)

	var top_line := HBoxContainer.new()
	var t_lbl := ThemeManager.make_label(str(ach["title"]), 18, "gold_light" if ready else "text_main")
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_line.add_child(t_lbl)
	top_line.add_child(ThemeManager.make_label("%d/%d" % [mini(prog, target), target], 16, "text_dim"))
	info.add_child(top_line)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = float(target)
	bar.value = float(mini(prog, target))
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = ThemeManager.pick(Color(0.06, 0.12, 0.09, 0.9), ThemeManager.get_color("border_stone"))
	bg_sb.set_corner_radius_all(5)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("#F59E0B") if ready else Color("#34D399")
	fill_sb.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	info.add_child(bar)
	hb.add_child(info)

	if claimed:
		var done_btn := ThemeManager.make_button("ALINDI", 16, "emerald", 12, "check")
		done_btn.disabled = true
		done_btn.custom_minimum_size = Vector2(126, 52)
		hb.add_child(done_btn)
	elif ready:
		var claim_btn := ThemeManager.make_button("+%d" % int(ach["coins"]), 18, "amber_solid", 12, "coin")
		claim_btn.custom_minimum_size = Vector2(126, 52)
		var do_claim := func() -> void:
			if ThemeManager.was_recent_scroll_drag():
				return
			if GameState.claim_achievement(aid) > 0:
				AudioManager.play_purchase()
				ThemeManager.spawn_flying_coins(card.global_position + card.size * 0.5, Vector2(96.0, 56.0), 5)
				_rebuild()
		claim_btn.pressed.connect(do_claim)
		hb.add_child(claim_btn)
		ThemeManager.bind_card_tap(card, do_claim)
	else:
		var rew_lbl := ThemeManager.make_label("+%d" % int(ach["coins"]), 17, "gold_light", true)
		rew_lbl.custom_minimum_size = Vector2(72, 0)
		hb.add_child(rew_lbl)

	return card
