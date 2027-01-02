extends Control
## 7 Günlük Giriş Ödülü Takvimi: İlk girişte otomatik açılır, büyük ve sade kartlar.

signal closed

var _claim_btn: Button
var _claimed_today: bool = false
var _closed_once: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 44
	_claimed_today = not GameState.can_claim_daily_login()
	_build_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_close()


func _close() -> void:
	if _closed_once:
		return
	_closed_once = true
	AudioManager.play_ui_click()
	closed.emit()
	queue_free()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.05, 0.04, 0.92)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := ThemeManager.make_card_panel(true, 26, 26)
	dialog.custom_minimum_size = Vector2(654, 0)
	center.add_child(dialog)
	ThemeManager.bind_backdrop_close(center, dialog, _close)
	ThemeManager.animate_modal_open(dialog, bg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	dialog.add_child(vb)

	# Başlık + kapatma
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	var title := ThemeManager.make_title("GÜNLÜK ÖDÜL", 40, "gold_light", false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)

	var close_btn := ThemeManager.make_button("", 24, "stone", 16, "close")
	close_btn.custom_minimum_size = Vector2(60, 60)
	close_btn.pressed.connect(_close)
	header.add_child(close_btn)
	vb.add_child(header)

	var cur_idx: int = posmod(GameState.login_streak_day, GameState.LOGIN_REWARDS.size())
	if _claimed_today:
		cur_idx = posmod(GameState.login_streak_day - 1, GameState.LOGIN_REWARDS.size())

	# Gün 1..6 (3x2 Izgara)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	for i in range(6):
		grid.add_child(_make_day_card(i, cur_idx))
	vb.add_child(grid)

	# Gün 7 Büyük Hazine Sandığı Kartı
	vb.add_child(_make_day7_card(cur_idx))

	# Alt aksiyon butonu
	if _claimed_today:
		_claim_btn = ThemeManager.make_button("KAPAT", 26, "stone", 18)
		_claim_btn.custom_minimum_size = Vector2(0, 78)
		_claim_btn.pressed.connect(_close)
	else:
		_claim_btn = ThemeManager.make_button("ÖDÜLÜ AL", 28, "amber_solid", 18, "gift")
		_claim_btn.custom_minimum_size = Vector2(0, 82)
		_claim_btn.pressed.connect(_claim_today.bind(_claim_btn))
	vb.add_child(_claim_btn)


func _claim_today(origin_ctrl: Control = null) -> void:
	if _claimed_today:
		return
	var res: Dictionary = GameState.claim_daily_login()
	if not res.is_empty():
		AudioManager.play_purchase()
		var src: Control = origin_ctrl if is_instance_valid(origin_ctrl) else _claim_btn
		if int(res.get("coins", 0)) > 0 and is_instance_valid(src):
			ThemeManager.spawn_flying_coins(src.global_position + src.size * 0.5, Vector2(96.0, 56.0), 6)
		_claimed_today = true
		for ch in get_children():
			remove_child(ch)
			ch.queue_free()
		_build_ui()


func _make_day_card(day_idx: int, cur_idx: int) -> PanelContainer:
	var rew: Dictionary = GameState.LOGIN_REWARDS[day_idx]
	var is_past: bool = (day_idx < cur_idx) or (day_idx == cur_idx and _claimed_today)
	var is_today: bool = (day_idx == cur_idx and not _claimed_today)

	var td: Dictionary = ThemeManager.get_theme_data()
	var border_col: Color = Color("#FDE047") if is_today else (Color("#34D399") if is_past else td["border_stone"])
	var bg_col: Color = ThemeManager.variant_bg("amber_solid", Color("#34260C")) if is_today else (ThemeManager.variant_bg("emerald", Color("#132A20")) if is_past else td["card_dark"])

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", ThemeManager.make_card_style(bg_col, border_col, 16, 10, 12))
	if is_past:
		card.modulate = Color(0.84, 0.94, 0.88, 0.78)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)

	vb.add_child(ThemeManager.make_label(ThemeManager.localize("%d. GÜN") % (day_idx + 1), 17, "gold_light" if is_today else "text_dim", true))

	var art := TextureRect.new()
	art.texture = ThemeManager.get_icon("check") if is_past else ThemeManager.get_art(str(rew.get("art", "icon_coin")))
	art.custom_minimum_size = Vector2(54, 54)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if is_past:
		art.modulate = Color("#4ADE80")
	vb.add_child(art)

	vb.add_child(ThemeManager.make_label(str(rew["label"]), 18, "gold_light" if is_today else "text_main", true))
	card.add_child(vb)
	if is_today:
		ThemeManager.bind_card_tap(card, _claim_today.bind(card))
	return card


func _make_day7_card(cur_idx: int) -> PanelContainer:
	var rew: Dictionary = GameState.LOGIN_REWARDS[6]
	var is_past: bool = (6 == cur_idx and _claimed_today)
	var is_today: bool = (6 == cur_idx and not _claimed_today)

	var border_col: Color = Color("#FDE047") if is_today else (Color("#34D399") if is_past else Color("#B47A24"))
	var bg_col: Color = ThemeManager.variant_bg("amber_solid", Color("#3A290D")) if is_today else ThemeManager.variant_bg("amber_solid", Color("#241B0B"))

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ThemeManager.make_card_style(bg_col, border_col, 18, 18, 14))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	card.add_child(hb)

	var art := TextureRect.new()
	art.texture = ThemeManager.get_art("coin_chest")
	art.custom_minimum_size = Vector2(88, 72)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(art)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 4)
	info.add_child(ThemeManager.make_title(ThemeManager.localize("%d. GÜN") % 7 + "  ·  " + ThemeManager.localize("HAZİNE SANDIĞI"), 21, "gold_light", false))
	info.add_child(ThemeManager.make_label(str(rew["label"]), 22, "text_main"))
	hb.add_child(info)

	if is_past:
		hb.add_child(ThemeManager.make_icon("check", 34, Color("#4ADE80")))
	if is_today:
		ThemeManager.bind_card_tap(card, _claim_today.bind(card))
	return card
