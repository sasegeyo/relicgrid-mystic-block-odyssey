extends Control
## Klan Sistemi Ekranı: Klan kurma, katılma, üye sıralaması, haftalık klan sandıkları ve Klan Ligi.
## TODO: Klan verileri ve üye puanları şu an yerel simülasyondur — ileride sunucuya taşınacak.

var _bg_rect: ColorRect
var _main_vbox: VBoxContainer
var _active_tab: int = 0 # Klandayken: 0=Üyeler, 1=Klan Ligi | Değilken: 0=Klanlar, 1=Klan Kur
var _selected_palette: String = "jade"
var _selected_rune: int = 0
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


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		AudioManager.play_sfx("ui_click")
		get_tree().change_scene_to_file.call_deferred("res://scenes/MainMenu.tscn")


func _rebuild() -> void:
	var td: Dictionary = ThemeManager.get_theme_data()
	_bg_rect.color = td["bg_deep"]
	_name_input = null
	for ch in _main_vbox.get_children():
		ch.queue_free()

	# Üst Çubuk
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	var back_btn := ThemeManager.make_back_button(func() -> void:
		ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")
	)
	top_bar.add_child(back_btn)

	var title_lbl := ThemeManager.make_title("KLAN", 34, "gold_light", true)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_lbl)

	var coin_pill: Dictionary = ThemeManager.make_coin_pill(GameState.coins, 22)
	top_bar.add_child(coin_pill["panel"])
	_main_vbox.add_child(top_bar)

	if GameState.is_in_clan():
		_build_member_view()
	else:
		_build_browse_or_create_view()


func _build_member_view() -> void:
	var total_pts: int = GameState.get_clan_total_weekly_points()

	# Klan Özet Kartı
	var head_card := ThemeManager.make_card_panel(false, 16, 14)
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
	info_vb.add_child(ThemeManager.make_title(GameState.clan_name, 28, "gold_light", false))
	info_vb.add_child(ThemeManager.make_label("%d üye  ·  Haftalık %d LP" % [GameState.get_clan_members().size(), total_pts], 16, "text_main"))
	info_vb.add_child(ThemeManager.make_label("Senin katkın: %d LP" % GameState.clan_weekly_contribution, 15, "text_dim"))
	hb.add_child(info_vb)

	var leave_btn := ThemeManager.make_button("AYRIL", 14, "danger", 10)
	leave_btn.custom_minimum_size = Vector2(82, 44)
	leave_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leave_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		GameState.leave_clan()
		_active_tab = 0
		_rebuild()
	)
	hb.add_child(leave_btn)
	head_card.add_child(hb)
	_main_vbox.add_child(head_card)

	# Haftalık Klan Sandıkları
	var chest_card := ThemeManager.make_card_panel(false, 14, 10)
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 8)
	cvb.add_child(ThemeManager.make_label("HAFTALIK KLAN SANDIKLARI", 15, "gold_light", true))
	var goals: Array = GameState.CLAN_CHEST_GOALS
	var max_req: float = float(int(goals[goals.size() - 1]["pts"]))
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 74)
	bar.draw.connect(func() -> void:
		var tdd: Dictionary = ThemeManager.get_theme_data()
		var w: float = bar.size.x - 40.0
		var y: float = 54.0
		var track := Rect2(Vector2(20, y - 8), Vector2(w, 16))
		ClayArt.round_rect(bar, track, tdd["card_dark"], 8)
		var ratio: float = clampf(float(total_pts) / maxf(1.0, max_req), 0.0, 1.0)
		if ratio > 0.0:
			ClayArt.round_rect(bar, Rect2(track.position, Vector2(maxf(16.0, w * ratio), 16)), Color("#86D39A"), 8)
		for gi in range(goals.size()):
			var gx: float = 20.0 + w * float(int(goals[gi]["pts"])) / max_req
			var claimed_g: bool = GameState.is_clan_chest_claimed(gi)
			ClayArt.chest(bar, Vector2(clampf(gx, 40.0, bar.size.x - 40.0), 26), 40.0, claimed_g, total_pts >= int(goals[gi]["pts"]) and not claimed_g)
	)
	cvb.add_child(bar)
	var ch_row := HBoxContainer.new()
	ch_row.add_theme_constant_override("separation", 10)
	for i in range(GameState.CLAN_CHEST_GOALS.size()):
		var g: Dictionary = GameState.CLAN_CHEST_GOALS[i]
		var req: int = int(g["pts"])
		var claimed: bool = GameState.is_clan_chest_claimed(i)
		var ready: bool = GameState.can_claim_clan_chest(i)
		var own_req: int = int(g.get("own", 0))
		var variant: String = "emerald" if ready else "stone"
		var b_txt: String = "ALINDI" if claimed else ("%s · +%d" % [str(g["label"]), int(g["coins"])])
		if not claimed and total_pts >= req and GameState.clan_weekly_contribution < own_req:
			b_txt = ThemeManager.localize("Katkın %d/%d") % [GameState.clan_weekly_contribution, own_req]
		var cb := ThemeManager.make_button(b_txt, 15, variant, 12, "check" if claimed else "gift")
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 52)
		cb.disabled = not ready
		var cap_i: int = i
		cb.pressed.connect(func() -> void:
			var res: Dictionary = GameState.claim_clan_chest(cap_i)
			if not res.is_empty():
				AudioManager.play_purchase()
				_rebuild()
		)
		ch_row.add_child(cb)
	cvb.add_child(ch_row)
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


func _build_browse_or_create_view() -> void:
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
		vb.add_child(ThemeManager.make_label("YENİ KLAN KUR (ÜCRETSİZ)", 22, "gold_light", true))

		_name_input = LineEdit.new()
		_name_input.placeholder_text = ThemeManager.localize("Klan adını yaz")
		_name_input.max_length = 22
		_name_input.custom_minimum_size = Vector2(0, 54)
		_name_input.add_theme_font_size_override("font_size", 20)
		vb.add_child(_name_input)

		vb.add_child(ThemeManager.make_label("AMBLEM RENGİ", 15, "text_dim"))
		var pal_row := HBoxContainer.new()
		pal_row.add_theme_constant_override("separation", 8)
		for p in ["jade", "amber", "amethyst", "ruby", "sapphire"]:
			var pb := ThemeManager.make_button("", 16, "gold" if _selected_palette == p else "stone", 10)
			pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pb.custom_minimum_size = Vector2(0, 54)
			var cap_p: String = p
			var ic := Control.new()
			ic.set_anchors_preset(Control.PRESET_CENTER)
			ic.custom_minimum_size = Vector2(32, 32)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ic.draw.connect(func() -> void:
				PieceLibrary.draw_relic_tile(ic, Rect2(Vector2.ZERO, Vector2(32, 32)), cap_p, _selected_rune, 1.0, 0.3)
			)
			pb.add_child(ic)
			pb.pressed.connect(func() -> void:
				AudioManager.play_sfx("ui_click")
				_selected_palette = cap_p
				_rebuild()
			)
			pal_row.add_child(pb)
		vb.add_child(pal_row)

		var create_btn := ThemeManager.make_button("KLANI KUR", 24, "emerald", 16, "check")
		create_btn.custom_minimum_size = Vector2(0, 68)
		create_btn.pressed.connect(func() -> void:
			var cname: String = _name_input.text.strip_edges() if _name_input != null else ""
			if cname.length() < 2:
				cname = "Mistik Lonca"
			if GameState.create_clan(cname, _selected_palette, _selected_rune):
				AudioManager.play_purchase()
				_active_tab = 0
				_rebuild()
		)
		vb.add_child(create_btn)
		card.add_child(vb)
		_main_vbox.add_child(card)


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
	vb.add_child(ThemeManager.make_label("%d LP  ·  %d/15 Üye" % [int(cl["points"]), int(cl["members"])], 14, "text_dim"))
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


func _make_member_row_old(entry: Dictionary) -> PanelContainer:
	var is_me: bool = bool(entry["is_player"])
	var td: Dictionary = ThemeManager.get_theme_data()
	var bg_col: Color = ThemeManager.variant_bg("amber_solid", Color("#2D210B")) if is_me else td["card_bg"]
	var border_col: Color = td["border_gold"] if is_me else td["border_stone"]
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ThemeManager.make_card_style(bg_col, border_col, 12, 14, 10))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	var r_lbl := ThemeManager.make_label("#%d" % int(entry["rank"]), 20, "gold_light" if is_me else "text_dim")
	r_lbl.custom_minimum_size = Vector2(48, 0)
	hb.add_child(r_lbl)

	var n_lbl := ThemeManager.make_label(str(entry["name"]), 18, "gold_light" if is_me else "text_main")
	n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(n_lbl)

	hb.add_child(ThemeManager.make_label("%d LP" % int(entry["points"]), 20, "gold_light" if is_me else Color("#34D399")))
	panel.add_child(hb)
	return panel


func _make_clan_rank_row(cl: Dictionary) -> PanelContainer:
	return ClayArt.make_row(int(cl["rank"]), 0, ThemeManager.localize(str(cl["name"])), "%d LP" % int(cl["points"]), bool(cl["is_mine"]), str(cl["palette"]), int(cl["rune"]))


func _make_clan_rank_row_old(cl: Dictionary) -> PanelContainer:
	var is_mine: bool = bool(cl["is_mine"])
	var td: Dictionary = ThemeManager.get_theme_data()
	var bg_col: Color = ThemeManager.variant_bg("amber_solid", Color("#2D210B")) if is_mine else td["card_bg"]
	var border_col: Color = td["border_gold"] if is_mine else td["border_stone"]
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ThemeManager.make_card_style(bg_col, border_col, 12, 14, 10))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	var r_lbl := ThemeManager.make_label("#%d" % int(cl["rank"]), 20, "gold_light" if is_mine else "text_dim")
	r_lbl.custom_minimum_size = Vector2(46, 0)
	hb.add_child(r_lbl)

	var badge := Control.new()
	badge.custom_minimum_size = Vector2(32, 32)
	var pal: String = str(cl["palette"])
	var rn: int = int(cl["rune"])
	badge.draw.connect(func() -> void:
		PieceLibrary.draw_relic_tile(badge, Rect2(Vector2(1, 1), Vector2(30, 30)), pal, rn, 1.0, 0.4 if is_mine else 0.0)
	)
	hb.add_child(badge)

	var n_lbl := ThemeManager.make_label(ThemeManager.localize(str(cl["name"])) + (ThemeManager.localize(" (Senin)") if is_mine else ""), 18, "gold_light" if is_mine else "text_main")
	n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(n_lbl)

	hb.add_child(ThemeManager.make_label("%d LP" % int(cl["points"]), 20, "gold_light" if is_mine else Color("#C084FC")))
	panel.add_child(hb)
	return panel
