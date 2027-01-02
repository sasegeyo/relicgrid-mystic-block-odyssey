extends "res://scripts/MenuPage.gd"
const RelicHall := preload("res://scripts/RelicHall.gd")
## Klan Sistemi Ekranı: Klan kurma, katılma, üye sıralaması, haftalık klan sandıkları ve Klan Ligi.
## TODO: Klan verileri ve üye puanları şu an yerel simülasyondur — ileride sunucuya taşınacak.

var _coin_label: Label
var _bg_rect: ColorRect
var _main_vbox: VBoxContainer
var _active_tab: int = 0 # Klandayken: 0=Üyeler, 1=Klan Ligi | Değilken: 0=Klanlar, 1=Klan Kur
var _selected_palette: String = "jade"
var _selected_rune: int = 0
var _draft_name := ""
var _leave_modal: Control
var _name_input: LineEdit = null


func _ready() -> void:
	_bg_rect = ColorRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)
	move_child(_bg_rect, 0)
	_main_vbox = $SafeMargin/MainVBox
	ThemeManager.apply_safe_area_margins($SafeMargin)
	_main_vbox.add_theme_constant_override("separation", 14)
	_rebuild()
	GameState.state_updated.connect(_refresh_coin_balance)


func _refresh_coin_balance() -> void:
	_coin_label.text = str(GameState.coins)


func _page_blocked() -> bool:
	return is_instance_valid(_leave_modal) or (is_instance_valid(_name_input) and _name_input.has_focus())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _paging():
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not is_instance_valid(_leave_modal):
		AudioManager.play_sfx("ui_click")
		if not slide_to_page("res://scenes/MainMenu.tscn"):
			ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")


func _rebuild() -> void:
	var td: Dictionary = ThemeManager.get_theme_data()
	_bg_rect.color = td["bg_deep"]
	_name_input = null
	for ch in _main_vbox.get_children():
		_main_vbox.remove_child(ch)
		ch.queue_free()

	# Üst Çubuk
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	var back_btn := ThemeManager.make_back_button(func() -> void:
		if not slide_to_page("res://scenes/MainMenu.tscn"):
			ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")
	)
	top_bar.add_child(back_btn)

	var title_lbl := ThemeManager.make_title("KLAN", 34, "gold_light", true)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_lbl)

	var coin_pill: Dictionary = ThemeManager.make_coin_pill(GameState.coins, 22)
	_coin_label = coin_pill["label"]
	top_bar.add_child(coin_pill["panel"])
	_main_vbox.add_child(top_bar)

	if GameState.is_in_clan():
		_build_member_view()
	else:
		_build_browse_or_create_view()


func _build_member_view() -> void:
	var total_pts: int = GameState.get_clan_total_weekly_points()

	# Klan Özet Kartı
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)

	var emblem := Control.new()
	emblem.custom_minimum_size = Vector2(96, 104)
	var pal: String = GameState.clan_palette
	var rn: int = GameState.clan_rune
	var ecol: Color = PieceLibrary.get_palette(pal)["fill"]
	emblem.draw.connect(func() -> void:
		ClayArt.shield(emblem, Vector2(48, 50), 88.0, ecol, rn)
	)
	hb.add_child(emblem)

	var info_vb := VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 2)
	info_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	var clan_title := ThemeManager.make_title(GameState.clan_name, 34, Color("#FFF1C9"), false)
	clan_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_vb.add_child(clan_title)
	info_vb.add_child(ThemeManager.make_label(ThemeManager.localize("%d üye  ·  Haftalık %d LP") % [GameState.get_clan_members().size(), total_pts], 18, Color("#E2F1ED")))
	info_vb.add_child(ThemeManager.make_label(ThemeManager.localize("Senin katkın: %d LP") % GameState.clan_weekly_contribution, 17, Color("#F2DB9E")))
	hb.add_child(info_vb)

	var leave_btn := ThemeManager.make_button("AYRIL", 14, "danger", 10)
	leave_btn.custom_minimum_size = Vector2(82, 44)
	leave_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leave_btn.pressed.connect(_confirm_leave)
	hb.add_child(leave_btn)
	_main_vbox.add_child(RelicHall.make(RelicHall.Hall.GUILD, 188, hb))

	if GameState.clan_id == "custom":
		var change := ThemeManager.make_button("Klan logosunu değiştir", 17, "stone", 12)
		_main_vbox.add_child(change)
		var chooser := _logo_picker(GameState.clan_rune, func(id: int) -> void:
			if GameState.equip_clan_logo(id):
				_rebuild()
		)
		chooser.hide()
		_main_vbox.add_child(chooser)
		change.pressed.connect(func() -> void: chooser.visible = not chooser.visible)

	# Haftalık Klan Sandıkları
	var chest_card := ThemeManager.make_card_panel(false, 14, 10)
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 8)
	cvb.add_child(ThemeManager.make_label("HAFTALIK KLAN SANDIKLARI", 19, "gold_light", true))
	for i in GameState.CLAN_CHEST_GOALS.size():
		var goal: Dictionary = GameState.CLAN_CHEST_GOALS[i]
		var claimed := GameState.is_clan_chest_claimed(i)
		var ready := GameState.can_claim_clan_chest(i)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var reward := "+%d" % int(goal.coins)
		var bonus := str(goal.booster)
		if bonus != "":
			reward += "  +  " + ThemeManager.localize("Çekiç" if bonus == "hammer" else "Bomba")
		details.add_child(ThemeManager.make_label(ThemeManager.localize("Klan %d/%d LP") % [mini(total_pts, goal.pts), goal.pts], 19, "text_main"))
		var progress := ProgressBar.new()
		progress.show_percentage = false
		progress.custom_minimum_size.y = 10
		var fill := StyleBoxFlat.new()
		fill.bg_color = PieceLibrary.get_palette(GameState.clan_palette)["fill"]
		fill.set_corner_radius_all(5)
		progress.add_theme_stylebox_override("fill", fill)
		progress.max_value = goal.pts
		progress.value = total_pts
		details.add_child(progress)
		details.add_child(ThemeManager.make_label(ThemeManager.localize("Katkın %d/%d") % [mini(GameState.clan_weekly_contribution, goal.own), goal.own], 17, "text_dim"))
		row.add_child(details)
		var cb := ThemeManager.make_button("ALINDI" if claimed else reward, 17, "emerald" if ready else "stone", 12, "check" if claimed else "coin")
		cb.custom_minimum_size = Vector2(185, 54)
		cb.disabled = not ready
		cb.pressed.connect(_claim_chest.bind(i))
		row.add_child(cb)
		if ready:
			var row_card := PanelContainer.new()
			var rsb := StyleBoxFlat.new()
			rsb.bg_color = Color(0.16, 0.28, 0.22, 0.45)
			rsb.border_color = Color("#F5C443")
			rsb.set_border_width_all(2)
			rsb.set_corner_radius_all(12)
			rsb.content_margin_left = 8
			rsb.content_margin_right = 8
			rsb.content_margin_top = 6
			rsb.content_margin_bottom = 6
			row_card.add_theme_stylebox_override("panel", rsb)
			row_card.add_child(row)
			ThemeManager.bind_card_tap(row_card, _claim_chest.bind(i))
			cvb.add_child(row_card)
		else:
			cvb.add_child(row)
	chest_card.add_child(cvb)
	_main_vbox.add_child(chest_card)

	# Sekmeler: ÜYELER / KLAN LİGİ
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	for ti in [[0, "ÜYELER"], [1, "KLAN LİGİ"]]:
		var idx: int = int(ti[0])
		var tb := ThemeManager.make_button(str(ti[1]), 17, "amber_solid" if _active_tab == idx else "stone", 12)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 48)
		tb.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			_active_tab = idx
			_rebuild()
		)
		tabs.add_child(tb)
	_main_vbox.add_child(tabs)
	_main_vbox.add_child(ThemeManager.make_bot_notice("Klan arkadaşların ve rakip klanlar bilgisayar tarafından oynatılır."))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeManager.enable_touch_scroll(scroll)
	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 8)
	scroll.add_child(list_vb)
	_main_vbox.add_child(scroll)

	if _active_tab == 0:
		for m in GameState.get_clan_members():
			list_vb.add_child(_make_member_row(m))
	else:
		for cl in GameState.get_top_clans_leaderboard():
			list_vb.add_child(_make_clan_rank_row(cl))


func _claim_chest(i: int) -> void:
	if not GameState.claim_clan_chest(i).is_empty():
		AudioManager.play_purchase()
	_rebuild()


func _confirm_leave() -> void:
	if is_instance_valid(_leave_modal):
		return
	var modal := preload("res://scripts/NoticeModal.gd").new()
	_leave_modal = modal
	modal.title_text = "Klandan ayrıl?"
	modal.body_lines = [GameState.clan_name]
	modal.primary_text = "AYRIL"
	modal.secondary_text = "VAZGEÇ"
	modal.primary_pressed.connect(func() -> void:
		GameState.leave_clan()
		_active_tab = 0
		_rebuild()
	)
	add_child(modal)


func _build_browse_or_create_view() -> void:
	var heading := ThemeManager.make_title("KLANI KUR" if _active_tab == 1 else "KLANLARA KATIL", 32, Color("#FFF0C2"), false)
	_main_vbox.add_child(RelicHall.make(RelicHall.Hall.GUILD, 142, heading))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	for ti in [[0, "KLANLARA KATIL"], [1, "KLAN KUR"]]:
		var idx: int = int(ti[0])
		var tb := ThemeManager.make_button(str(ti[1]), 18, "amber_solid" if _active_tab == idx else "stone", 12)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 52)
		tb.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			_active_tab = idx
			_rebuild()
		)
		tabs.add_child(tb)
	_main_vbox.add_child(tabs)
	_main_vbox.add_child(ThemeManager.make_bot_notice("Klanlar ve üyeleri bilgisayar tarafından oynatılır."))

	if _active_tab == 0:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ThemeManager.enable_touch_scroll(scroll)
		var list_vb := VBoxContainer.new()
		list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list_vb.add_theme_constant_override("separation", 10)
		scroll.add_child(list_vb)
		_main_vbox.add_child(scroll)

		for cl in GameState.get_top_clans_leaderboard():
			list_vb.add_child(_make_joinable_clan_card(cl))
	else:
		var card := ThemeManager.make_card_panel(true, 18, 18)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 14)
		vb.add_child(ThemeManager.make_label(ThemeManager.localize("Kuruluş ücreti: %d altın") % GameState.CLAN_CREATE_MIN_COINS, 22, "gold_light", true))

		var record_label := ThemeManager.make_label("", 18, "text_main")
		var coins_label := ThemeManager.make_label("", 18, "text_main")
		vb.add_child(record_label)
		vb.add_child(coins_label)

		_name_input = LineEdit.new()
		_name_input.placeholder_text = ThemeManager.localize("Klan adını yaz")
		_name_input.text = _draft_name
		_name_input.max_length = 22
		_name_input.custom_minimum_size = Vector2(0, 54)
		_name_input.add_theme_font_size_override("font_size", 20)
		vb.add_child(_name_input)

		vb.add_child(ThemeManager.make_label("AMBLEM RENGİ", 15, "text_dim"))
		var preview := Control.new()
		preview.custom_minimum_size.y = 106
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.draw.connect(func() -> void:
			ClayArt.shield(preview, preview.size * 0.5, 84, PieceLibrary.get_palette(_selected_palette)["fill"], _selected_rune)
		)
		vb.add_child(preview)
		var colors := HBoxContainer.new()
		var color_group := ButtonGroup.new()
		for pal: String in ["jade", "amber", "amethyst", "ruby", "sapphire"]:
			var swatch := ThemeManager.make_button("", 16, "stone", 10)
			swatch.toggle_mode = true
			swatch.button_group = color_group
			swatch.button_pressed = pal == _selected_palette
			swatch.custom_minimum_size.y = 54
			swatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			swatch.draw.connect(func() -> void:
				ClayArt.shield(swatch, swatch.size * 0.5, 34, PieceLibrary.get_palette(pal)["fill"], 0)
			)
			swatch.pressed.connect(func() -> void:
				_selected_palette = pal
				preview.queue_redraw()
			)
			colors.add_child(swatch)
		vb.add_child(colors)
		vb.add_child(ThemeManager.make_label("Klan logosu", 17, "text_main"))
		vb.add_child(_logo_picker(_selected_rune, func(id: int) -> void:
			_selected_rune = id
			preview.queue_redraw()
		))

		var create_btn := ThemeManager.make_button("KLANI KUR", 24, "emerald", 16, "check")
		create_btn.custom_minimum_size = Vector2(0, 68)
		var refresh := func() -> void:
			var record := GameState.clan_creation_record()
			record_label.text = _requirement_text("Sonsuz rekoru", record, GameState.CLAN_CREATE_MIN_RECORD)
			coins_label.text = _requirement_text("Altın bakiyesi", GameState.coins, GameState.CLAN_CREATE_MIN_COINS)
			create_btn.disabled = _draft_name.strip_edges().length() < 2 or not GameState.meets_clan_creation_requirements()
		refresh.call()
		create_btn.tree_entered.connect(func() -> void:
			if not GameState.state_updated.is_connected(refresh):
				GameState.state_updated.connect(refresh)
		)
		create_btn.tree_exiting.connect(func() -> void:
			if GameState.state_updated.is_connected(refresh):
				GameState.state_updated.disconnect(refresh)
		)
		_name_input.text_changed.connect(func(value: String) -> void:
			_draft_name = value
			refresh.call()
		)
		create_btn.pressed.connect(func() -> void:
			var cname: String = _name_input.text.strip_edges() if _name_input != null else ""
			if GameState.create_clan(cname, _selected_palette, _selected_rune):
				_draft_name = ""
				AudioManager.play_purchase()
				_active_tab = 0
				_rebuild()
		)
		vb.add_child(create_btn)
		card.add_child(vb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var form_scroll := ScrollContainer.new()
		form_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		form_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		ThemeManager.enable_touch_scroll(form_scroll)
		form_scroll.add_child(card)
		_main_vbox.add_child(form_scroll)


func _logo_picker(current: int, selected: Callable) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	var group := ButtonGroup.new()
	for id in GameState.CLAN_LOGO_NAMES.size():
		if not GameState.owns_clan_logo(id):
			continue
		var btn := ThemeManager.make_button(GameState.CLAN_LOGO_NAMES[id], 16, "stone", 10)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		btn.button_group = group
		btn.button_pressed = current == id
		var icon_texture := AtlasTexture.new()
		icon_texture.atlas = ClayArt.CLAN_MARKS
		icon_texture.region = Rect2(id * 96, 0, 96, 96)
		btn.icon = icon_texture
		if ThemeManager.get_theme_data().get("is_light", false):
			for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
				btn.add_theme_color_override(state, Color("#386055"))
		btn.add_theme_constant_override("icon_max_width", 28)
		btn.pressed.connect(selected.bind(id))
		grid.add_child(btn)
	return grid


func _requirement_text(label: String, current: int, required: int) -> String:
	var status := "✓" if current >= required else ThemeManager.localize("%d eksik") % (required - current)
	return "%s  %d / %d  ·  %s" % [ThemeManager.localize(label), current, required, status]


func _make_joinable_clan_card(cl: Dictionary) -> PanelContainer:
	var card := ThemeManager.make_card_panel(false, 14, 12)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)

	var badge := Control.new()
	badge.custom_minimum_size = Vector2(56, 60)
	var pal: String = str(cl["palette"])
	var rn: int = int(cl["rune"])
	var bcol: Color = PieceLibrary.get_palette(pal)["fill"]
	badge.draw.connect(func() -> void:
		ClayArt.shield(badge, Vector2(28, 30), 50.0, bcol, rn)
	)
	hb.add_child(badge)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	vb.add_child(ThemeManager.make_label("#%d  %s" % [int(cl["rank"]), ThemeManager.localize(str(cl["name"]))], 20, "text_main"))
	vb.add_child(ThemeManager.make_label(ThemeManager.localize("%d LP  ·  %d/15 Üye") % [int(cl["points"]), int(cl["members"])], 14, "text_dim"))
	hb.add_child(vb)

	var join_btn := ThemeManager.make_button("KATIL", 17, "emerald", 12)
	join_btn.custom_minimum_size = Vector2(96, 48)
	join_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var cid: String = str(cl["id"])
	join_btn.pressed.connect(func() -> void:
		if GameState.join_preset_clan(cid):
			AudioManager.play_purchase()
			_active_tab = 0
			_rebuild()
	)
	hb.add_child(join_btn)
	card.add_child(hb)
	return card


func _make_member_row(entry: Dictionary) -> PanelContainer:
	return ClayArt.make_row(int(entry["rank"]), int(entry.get("badge_seed", abs(str(entry["name"]).hash()))), str(entry["name"]), "%d LP" % int(entry["points"]), bool(entry["is_player"]))


func _make_clan_rank_row(cl: Dictionary) -> PanelContainer:
	return ClayArt.make_row(int(cl["rank"]), 0, ThemeManager.localize(str(cl["name"])), "%d LP" % int(cl["points"]), bool(cl["is_mine"]), str(cl["palette"]), int(cl["rune"]))
