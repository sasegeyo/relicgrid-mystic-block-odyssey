extends Control
const RelicHall := preload("res://scripts/RelicHall.gd")
## Lig ekranı (hamur tasarım): lig madalyası başlığı, ilk 3 için podyum,
## yükselme / düşme bölgeleri renkli bantlarla, tombul satırlar ve büyük OYNA butonu.
## TODO: Lig sıralamaları şu an yerel simülasyon rakipleri kullanır — ileride sunucuya taşınacak.

enum LeagueScope {
	WEEKLY = 0,
	MONTHLY = 1,
	TOP_ALL = 2
}

const PROMOTE_COUNT: int = 5
const DEMOTE_FROM: int = 13

var _scope: int = LeagueScope.WEEKLY
var _viewing_tier: int = 0
var _bg_rect: ColorRect
var _scope_buttons: Array[Button] = []
var _tier_tabs_row: HBoxContainer
var _tier_buttons: Array[Button] = []

var _league_lbl: Label
var _rank_lbl: Label
var _pts_lbl: Label
var _medal: Control
var _medal_col: Color = Color("#CD7F32")
var _podium: Control
var _podium_top: Array = []
var _rows_vbox: VBoxContainer


func _ready() -> void:
	_viewing_tier = GameState.cohort_tier_index
	_bg_rect = ColorRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)
	move_child(_bg_rect, 0)

	_build_ui()
	if has_node("SafeMargin"):
		ThemeManager.apply_safe_area_margins($SafeMargin)
	_refresh_standings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		AudioManager.play_sfx("ui_click")
		ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")


func _build_ui() -> void:
	var td: Dictionary = ThemeManager.get_theme_data()
	_bg_rect.color = td["bg_deep"]

	var main_vbox: VBoxContainer = $SafeMargin/MainVBox
	main_vbox.add_theme_constant_override("separation", 12)

	# Üst Bar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	var back_btn := ThemeManager.make_back_button(func() -> void:
		ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")
	)
	top_bar.add_child(back_btn)
	var title_lbl := ThemeManager.make_title("LİG", 36, "gold_light", true)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_lbl)
	var timer_pill := ThemeManager.make_button("", 18, "purple", 18)
	timer_pill.custom_minimum_size = Vector2(150, 56)
	timer_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_pill.text = GameState.get_week_remaining_label()
	top_bar.add_child(timer_pill)
	main_vbox.add_child(top_bar)
	_timer_pill = timer_pill

	# Dönem sekmeleri
	var scope_row := HBoxContainer.new()
	scope_row.add_theme_constant_override("separation", 8)
	_scope_buttons.clear()
	for sd in [[LeagueScope.WEEKLY, "HAFTALIK"], [LeagueScope.MONTHLY, "AYLIK"], [LeagueScope.TOP_ALL, "TOP LİG"]]:
		var sid: int = int(sd[0])
		var sb_btn := ThemeManager.make_button(str(sd[1]), 17, "stone", 18)
		sb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb_btn.custom_minimum_size = Vector2(0, 50)
		sb_btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			_scope = sid
			_refresh_standings()
		)
		_scope_buttons.append(sb_btn)
		scope_row.add_child(sb_btn)
	main_vbox.add_child(scope_row)

	# Madalya başlığı: lig adı, sıra, puan
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	head.alignment = BoxContainer.ALIGNMENT_BEGIN
	_medal = Control.new()
	_medal.custom_minimum_size = Vector2(76, 76)
	_medal.draw.connect(func() -> void: ClayArt.medal(_medal, Vector2(38, 36), 32.0, _medal_col))
	head.add_child(_medal)
	var head_vb := VBoxContainer.new()
	head_vb.add_theme_constant_override("separation", 0)
	head_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_league_lbl = ThemeManager.make_label("", 17, Color("#F1D89A"))
	head_vb.add_child(_league_lbl)
	_rank_lbl = ThemeManager.make_title("", 38, Color("#FFF2D3"), false)
	head_vb.add_child(_rank_lbl)
	_pts_lbl = ThemeManager.make_label("", 20, Color("#E1F0EF"))
	head_vb.add_child(_pts_lbl)
	if GameState.player_title != "":
		var title_chip := ThemeManager.make_label("✦ %s" % ThemeManager.localize(GameState.player_title), 15, "accent_secondary")
		head_vb.add_child(title_chip)
	head.add_child(head_vb)
	main_vbox.add_child(RelicHall.make(RelicHall.Hall.ARENA, 178, head))

	# Lig sekmeleri (sadece haftalık): küçük renkli çipler
	_tier_tabs_row = HBoxContainer.new()
	_tier_tabs_row.add_theme_constant_override("separation", 6)
	_tier_buttons.clear()
	for i in range(GameState.LEAGUE_TIERS.size()):
		var t_cfg: Dictionary = GameState.LEAGUE_TIERS[i]
		var tb := ThemeManager.make_button(ThemeManager.tr_upper(ThemeManager.localize(str(t_cfg["name"]))), 13, "stone", 16)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 40)
		var cap_i: int = i
		tb.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			_viewing_tier = cap_i
			_refresh_standings()
		)
		_tier_buttons.append(tb)
		_tier_tabs_row.add_child(tb)
	main_vbox.add_child(_tier_tabs_row)

	# Liste (podyum listenin en üstünde, birlikte kayar)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeManager.enable_touch_scroll(scroll)
	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 8)
	_podium = Control.new()
	_podium.custom_minimum_size = Vector2(0, 260)
	_podium.draw.connect(_draw_podium)
	list_vb.add_child(_podium)
	_rows_vbox = VBoxContainer.new()
	_rows_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_vbox.add_theme_constant_override("separation", 8)
	list_vb.add_child(_rows_vbox)
	scroll.add_child(list_vb)
	main_vbox.add_child(scroll)

	# Alt: büyük OYNA + klan
	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 12)
	var clan_btn := ThemeManager.make_button("KLAN", 20, "purple", 22, "trophy")
	clan_btn.custom_minimum_size = Vector2(170, 70)
	clan_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		ThemeManager.change_scene_smooth("res://scenes/ClanScene.tscn")
	)
	bot_row.add_child(clan_btn)
	var play_btn := ThemeManager.make_button("OYNA", 28, "danger", 22, "play")
	play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_btn.custom_minimum_size = Vector2(0, 70)
	play_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		GameState.active_mode = GameState.PlayMode.CAMPAIGN
		GameState.selected_stage = GameState.unlocked_stage
		ThemeManager.change_scene_smooth("res://scenes/GameScene.tscn")
	)
	bot_row.add_child(play_btn)
	main_vbox.add_child(bot_row)


var _timer_pill: Button


func _style_tab(btn: Button, selected: bool, sel_variant: String = "amber_solid") -> void:
	var td: Dictionary = ThemeManager.get_theme_data()
	var v: Dictionary = td.get("variants", {})
	var bg: Color = (v[sel_variant][0] if v.has(sel_variant) else Color("#F59E0B")) if selected else td["card_bg"]
	var fg: Color = (v[sel_variant][2] if v.has(sel_variant) else Color("#140E04")) if selected else td["text_dim"]
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(18)
	sb.border_color = bg.darkened(0.16)
	sb.border_width_bottom = 5 if selected else 3
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.anti_aliasing = true
	for st in ["normal", "hover", "pressed"]:
		btn.add_theme_stylebox_override(st, sb)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)


func _refresh_standings() -> void:
	for si in range(_scope_buttons.size()):
		_style_tab(_scope_buttons[si], si == _scope)
	_tier_tabs_row.visible = (_scope == LeagueScope.WEEKLY)

	var standings: Array[Dictionary] = []
	if _scope == LeagueScope.WEEKLY:
		var tier_cfg: Dictionary = GameState.LEAGUE_TIERS[_viewing_tier]
		_medal_col = tier_cfg["accent"]
		standings = GameState.get_cohort_standings(_viewing_tier)
		_timer_pill.text = ThemeManager.localize(GameState.get_week_remaining_label())
		for i in range(_tier_buttons.size()):
			_style_tab(_tier_buttons[i], i == _viewing_tier, "purple")
		_league_lbl.text = ThemeManager.localize("SENİN LİGİN") if _viewing_tier == GameState.cohort_tier_index else ThemeManager.localize("LİG")
		_rank_lbl.text = ThemeManager.tr_upper(ThemeManager.localize(str(tier_cfg["name"])))
		if _viewing_tier == GameState.cohort_tier_index:
			_pts_lbl.text = "#%d  ·  %d LP" % [_find_player_rank(standings), GameState.weekly_points]
		else:
			# Puan eşiğiyle terfi kalktı: lige hafta sonu sıralamasıyla çıkılır
			_pts_lbl.text = ThemeManager.localize("Haftalık ilk 5 terfi eder")
	elif _scope == LeagueScope.MONTHLY:
		_medal_col = Color("#86D39A")
		standings = GameState.get_monthly_standings()
		_timer_pill.text = ThemeManager.localize(GameState.get_month_remaining_label())
		_league_lbl.text = ThemeManager.localize("AYLIK")
		_rank_lbl.text = "#%d" % _find_player_rank(standings)
		_pts_lbl.text = "%d LP" % GameState.monthly_points
	else:
		_medal_col = Color("#B08DE6")
		standings = GameState.get_top_league_standings()
		_timer_pill.text = ThemeManager.localize("GENEL")
		_league_lbl.text = ThemeManager.localize("TOP LİG")
		_rank_lbl.text = "#%d" % _find_player_rank(standings)
		_pts_lbl.text = "%d LP" % GameState.all_time_points
	_medal.queue_redraw()

	_podium_top = standings.slice(0, 3)
	_podium.queue_redraw()

	for ch in _rows_vbox.get_children():
		ch.queue_free()

	var weekly: bool = (_scope == LeagueScope.WEEKLY)
	var viewing_own_weekly: bool = weekly and _viewing_tier == GameState.cohort_tier_index
	var shielded: bool = viewing_own_weekly and GameState.has_demotion_shield()
	var trial: bool = viewing_own_weekly and GameState.is_in_trial_week()
	var can_demote: bool = weekly and _viewing_tier > 0 and not shielded and not trial
	# Dürüstlük: listedeki rakipler gerçek oyuncu değil, bunu açıkça söyle.
	_rows_vbox.add_child(ThemeManager.make_bot_notice("Rakipler bilgisayar tarafından oynatılır. Sıralaman gerçek puanınla hesaplanır."))
	if shielded:
		_rows_vbox.add_child(_zone_band("DÜŞME KORUMASI AKTİF  ·  BU HAFTA DÜŞMEZSİN", "emerald"))
	elif trial:
		_rows_vbox.add_child(_zone_band("DENEME HAFTASI  ·  İLK HAFTANDA DÜŞME YOK", "emerald"))
	if weekly:
		_rows_vbox.add_child(_build_weekly_rewards_table(_find_player_rank(standings) if _viewing_tier == GameState.cohort_tier_index else -1))
		_rows_vbox.add_child(_zone_band("▲  YÜKSELME BÖLGESİ  ·  İLK %d ÜST LİGE ÇIKAR" % PROMOTE_COUNT, "emerald"))
	for entry in standings:
		var rnk: int = int(entry["rank"])
		if rnk <= 3:
			continue
		if can_demote and rnk == DEMOTE_FROM:
			_rows_vbox.add_child(_zone_band("▼  DÜŞME BÖLGESİ  ·  ALT LİGE İNER", "danger"))
		_rows_vbox.add_child(_create_row(entry, weekly and rnk <= PROMOTE_COUNT, can_demote and rnk >= DEMOTE_FROM))


func _find_player_rank(standings: Array[Dictionary]) -> int:
	for e in standings:
		if bool(e["is_player"]):
			return int(e["rank"])
	return standings.size()


func _build_weekly_rewards_table(player_rank: int) -> PanelContainer:
	var card := ThemeManager.make_card_panel(false, 12, 10)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.add_child(ThemeManager.make_label("HAFTALIK ÖDÜLLER", 15, "gold_light", true))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var td: Dictionary = ThemeManager.get_theme_data()
	var v: Dictionary = td.get("variants", {})

	var prev_max: int = 0
	for i in range(GameState.LEAGUE_WEEK_REWARDS.size()):
		var r_cfg: Dictionary = GameState.LEAGUE_WEEK_REWARDS[i]
		var cur_max: int = int(r_cfg["max_rank"])
		var min_r: int = prev_max + 1
		var rank_txt: String = "%d." % cur_max if cur_max == min_r else (("%d+" % min_r) if cur_max >= 50 else ("%d-%d." % [min_r, cur_max]))
		var coin_amt: int = GameState.league_week_reward(cur_max, _viewing_tier)
		var active_bracket: bool = player_rank >= min_r and player_rank <= cur_max

		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = (v["amber_solid"][0] if v.has("amber_solid") else Color("#362508")) if active_bracket else td["card_dark"]
		sb.border_color = td["border_gold"] if active_bracket else td["border_stone"]
		sb.set_border_width_all(2 if active_bracket else 1)
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		cell.add_theme_stylebox_override("panel", sb)

		var cvb := VBoxContainer.new()
		cvb.alignment = BoxContainer.ALIGNMENT_CENTER
		cvb.add_theme_constant_override("separation", 2)
		var txt_col: Variant = (v["amber_solid"][2] if v.has("amber_solid") else "gold_light") if active_bracket else "text_dim"
		cvb.add_child(ThemeManager.make_label(rank_txt, 14, txt_col, true))
		var chb := HBoxContainer.new()
		chb.alignment = BoxContainer.ALIGNMENT_CENTER
		chb.add_theme_constant_override("separation", 3)
		chb.add_child(ThemeManager.make_icon("coin", 15, Color.WHITE))
		chb.add_child(ThemeManager.make_label("%d" % coin_amt, 15, txt_col if active_bracket else "gold_light", true))
		cvb.add_child(chb)
		cell.add_child(cvb)
		row.add_child(cell)
		prev_max = cur_max

	vb.add_child(row)
	card.add_child(vb)
	return card


func _zone_band(txt: String, variant: String) -> PanelContainer:
	var td: Dictionary = ThemeManager.get_theme_data()
	var v: Dictionary = td.get("variants", {})
	var bg: Color = v[variant][0] if v.has(variant) else td["card_bg"]
	var fg: Color = v[variant][2] if v.has(variant) else td["text_main"]
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(16)
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(ThemeManager.make_label(txt, 15, fg, true))
	return p


func _create_row(entry: Dictionary, promote: bool, demote: bool) -> PanelContainer:
	var is_me: bool = bool(entry["is_player"])
	var rnk: int = int(entry["rank"])
	var td: Dictionary = ThemeManager.get_theme_data()
	var v: Dictionary = td.get("variants", {})

	var bg_col: Color = (v["amber_solid"][0] if v.has("amber_solid") else Color("#2D210B")) if is_me else td["card_bg"]
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.set_corner_radius_all(20)
	sb.border_color = bg_col.darkened(0.12)
	sb.border_width_bottom = 4
	sb.content_margin_left = 10
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	sb.anti_aliasing = true
	panel.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)

	# Sıra rozeti
	var rank_badge := Control.new()
	rank_badge.custom_minimum_size = Vector2(40, 40)
	var badge_col: Color = (v["emerald"][0] if v.has("emerald") else Color("#2F6B4F")) if promote else ((v["danger"][0] if v.has("danger") else Color("#6B2F2F")) if demote else td["card_dark"])
	rank_badge.draw.connect(func() -> void:
		ClayArt.round_rect(rank_badge, Rect2(Vector2(2, 4), Vector2(36, 34)), badge_col.darkened(0.15), 12)
		ClayArt.round_rect(rank_badge, Rect2(Vector2(2, 2), Vector2(36, 32)), badge_col, 12)
	)
	var r_lbl := ThemeManager.make_label(str(rnk), 18, "text_main", true)
	r_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	r_lbl.offset_bottom = -4
	r_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rank_badge.add_child(r_lbl)
	hb.add_child(rank_badge)

	var av := Control.new()
	av.custom_minimum_size = Vector2(40, 42)
	var bseed: int = int(entry.get("badge_seed", 1))
	av.draw.connect(func() -> void: ClayArt.avatar(av, Vector2(20, 18), 15.0, bseed))
	hb.add_child(av)

	var n_lbl := ThemeManager.make_label(str(entry["name"]), 19, "text_main")
	n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(n_lbl)

	var pts_panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = td["bg_deep"] if not is_me else bg_col.lightened(0.25)
	psb.set_corner_radius_all(14)
	psb.content_margin_left = 12
	psb.content_margin_right = 12
	psb.content_margin_top = 3
	psb.content_margin_bottom = 3
	pts_panel.add_theme_stylebox_override("panel", psb)
	pts_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pts_panel.add_child(ThemeManager.make_label("%d" % int(entry["points"]), 19, "text_main", true))
	hb.add_child(pts_panel)
	panel.add_child(hb)
	return panel


## İlk 3: ortada 1., solda 2., sağda 3.; hamur basamaklar, üstünde figürler, altında puan.
func _draw_podium() -> void:
	if _podium_top.is_empty():
		return
	var sz: Vector2 = _podium.size
	var td: Dictionary = ThemeManager.get_theme_data()
	var font: Font = ThemeManager.font_display if ThemeManager.font_display != null else ThemeDB.fallback_font
	var body_font: Font = ThemeManager.font_body if ThemeManager.font_body != null else ThemeDB.fallback_font
	var col_w: float = sz.x / 3.0
	var order: Array = [1, 0, 2]
	var heights: Array = [116.0, 92.0, 80.0]
	var colors: Array = [Color("#F6CB47"), Color("#B9A7E8"), Color("#F4A26B")]
	for slot in range(3):
		var idx: int = order[slot]
		if idx >= _podium_top.size():
			continue
		var e: Dictionary = _podium_top[idx]
		var h: float = heights[idx]
		var x0: float = slot * col_w + 8.0
		var w: float = col_w - 16.0
		var step := Rect2(Vector2(x0, sz.y - h - 8.0), Vector2(w, h))
		ClayArt.round_rect(_podium, step, colors[idx].darkened(0.72), 9.0)
		_podium.draw_line(step.position + Vector2(9, 2), Vector2(step.end.x - 9, step.position.y + 2), colors[idx], 3.0)
		_podium.draw_line(step.position + Vector2(9, 8), Vector2(step.end.x - 9, step.position.y + 8), colors[idx].darkened(0.45), 1.0)
		_podium.draw_string(font, Vector2(x0, step.position.y + h * 0.5 + 6.0), str(idx + 1), HORIZONTAL_ALIGNMENT_CENTER, w, 34, colors[idx].lightened(0.22))
		_podium.draw_string(body_font, Vector2(x0, step.position.y + h - 10.0), "%d" % int(e["points"]), HORIZONTAL_ALIGNMENT_CENTER, w, 17, Color("#EFE6D0"))
		var av_r: float = 30.0 if idx == 0 else 25.0
		var av_c := Vector2(x0 + w * 0.5, step.position.y - av_r * 1.35)
		ClayArt.avatar(_podium, av_c, av_r, int(e.get("badge_seed", 1)), idx == 0)
		var name_txt: String = ThemeManager.localize(str(e["name"]))
		if name_txt.length() > 12:
			name_txt = name_txt.substr(0, 11) + "…"
		_podium.draw_string(body_font, Vector2(x0 - 6.0, av_c.y - av_r - (22.0 if idx == 0 else 8.0)), name_txt, HORIZONTAL_ALIGNMENT_CENTER, w + 12.0, 15, td["text_main"])
