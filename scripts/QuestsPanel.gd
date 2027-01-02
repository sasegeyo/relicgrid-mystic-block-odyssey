extends Control
## Günlük Görevler penceresi (ana menüden açılır). Sade, büyük ve ferah tasarım.

signal closed

var _list_vb: VBoxContainer
var _timer_lbl: Label
var _done_count_lbl: Label
var _first_build: bool = true
var _closed_once: bool = false


func _close_panel() -> void:
	if _closed_once:
		return
	_closed_once = true
	AudioManager.play_ui_click()
	closed.emit()
	queue_free()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 40

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.05, 0.04, 0.92)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := ThemeManager.make_card_panel(true, 28, 28)
	dialog.custom_minimum_size = Vector2(664, 0)
	center.add_child(dialog)
	ThemeManager.bind_backdrop_close(center, dialog, _close_panel)
	ThemeManager.animate_modal_open(dialog, bg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 20)
	dialog.add_child(vb)

	# Başlık + büyük kapatma butonu
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	var title := ThemeManager.make_title("GÖREVLER", 42, "gold_light", false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)

	var close_btn := ThemeManager.make_button("", 24, "stone", 16, "close")
	close_btn.custom_minimum_size = Vector2(64, 64)
	close_btn.pressed.connect(_close_panel)
	header.add_child(close_btn)
	vb.add_child(header)

	# Sade alt bilgi satırı: Kalan süre + Tamamlanan sayısı
	var sub_hb := HBoxContainer.new()
	sub_hb.add_theme_constant_override("separation", 10)
	sub_hb.add_child(ThemeManager.make_icon("clock", 22, "text_dim"))
	_timer_lbl = ThemeManager.make_label("", 20, "text_dim")
	_timer_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_hb.add_child(_timer_lbl)
	_done_count_lbl = ThemeManager.make_label("", 20, "gold_light")
	sub_hb.add_child(_done_count_lbl)
	vb.add_child(sub_hb)

	_list_vb = VBoxContainer.new()
	_list_vb.add_theme_constant_override("separation", 16)
	vb.add_child(_list_vb)

	DailyQuests.quests_updated.connect(_rebuild)
	_rebuild()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_close_panel()


func _rebuild() -> void:
	if not is_instance_valid(_list_vb):
		return
	_timer_lbl.text = ThemeManager.localize("Yenilenme: " + DailyQuests.get_time_left_label())

	var qs: Array = DailyQuests.get_quests()
	var claimed_n: int = 0
	for q in qs:
		if bool(q["claimed"]):
			claimed_n += 1
	_done_count_lbl.text = ThemeManager.localize("%d / %d Tamam" % [claimed_n, qs.size()])

	for ch in _list_vb.get_children():
		_list_vb.remove_child(ch)
		ch.queue_free()

	var cards: Array[Control] = []
	for i in range(qs.size()):
		var c := _make_quest_card(i, qs[i])
		_list_vb.add_child(c)
		cards.append(c)

	var bonus_card := _make_bonus_card(claimed_n, qs.size())
	_list_vb.add_child(bonus_card)
	cards.append(bonus_card)

	if _first_build:
		_first_build = false
		_animate_entrance(cards)


func _animate_entrance(cards: Array[Control]) -> void:
	if ThemeManager.reduced_motion:
		return
	for i in range(cards.size()):
		var c: Control = cards[i]
		c.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(float(i) * 0.055)
		tw.tween_property(c, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _make_quest_card(i: int, q: Dictionary) -> PanelContainer:
	var td: Dictionary = ThemeManager.get_theme_data()
	var done: bool = DailyQuests.is_done(i)
	var claimed: bool = bool(q["claimed"])
	var border: Color = td["border_gold"] if (done and not claimed) else (Color("#34D399") if claimed else td["border_stone"])

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ThemeManager.make_card_style(td["card_bg"], border, 18, 20, 18))
	if claimed:
		card.modulate = Color(0.82, 0.90, 0.86, 0.65)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	# Üst satır: Büyük görev metni + İlerleme oranı
	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 12)
	var desc_lbl := ThemeManager.make_label(DailyQuests.quest_text(q), 25, "text_main")
	desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_hb.add_child(desc_lbl)

	var disp: Dictionary = DailyQuests.get_display_progress(q)
	var disp_prog: int = int(disp["progress"])
	var disp_target: int = int(disp["target"])

	var ratio_col: Variant = Color("#34D399") if done else "gold_light"
	var ratio_lbl := ThemeManager.make_label("%d / %d" % [disp_prog, disp_target], 24, ratio_col)
	top_hb.add_child(ratio_lbl)
	vb.add_child(top_hb)

	# Kalın, sade ilerleme çubuğu
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = disp_target
	bar.value = disp_prog
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 18)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = td["card_dark"]
	bg_sb.set_corner_radius_all(9)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("#34D399") if done else td["border_gold"]
	fill_sb.set_corner_radius_all(9)
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	vb.add_child(bar)

	# Alt satır: Sade ödül özeti + Büyük aksiyon butonu
	var bot_hb := HBoxContainer.new()
	bot_hb.add_theme_constant_override("separation", 12)

	var rew_lbl := ThemeManager.make_label("+%d XP   ·   +%d Altın" % [int(q["xp"]), int(q["coins"])], 21, "gold_light")
	rew_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rew_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bot_hb.add_child(rew_lbl)

	if claimed:
		var done_btn := ThemeManager.make_button("ALINDI", 20, "emerald", 14, "check")
		done_btn.custom_minimum_size = Vector2(146, 56)
		done_btn.disabled = true
		bot_hb.add_child(done_btn)
	elif done:
		var claim_quest := func() -> void:
			if DailyQuests.claim(i):
				AudioManager.play_purchase()
		var claim_btn := ThemeManager.make_button("ÖDÜLÜ AL", 22, "amber_solid", 14, "gift")
		claim_btn.custom_minimum_size = Vector2(170, 60)
		claim_btn.pressed.connect(claim_quest)
		bot_hb.add_child(claim_btn)
		ThemeManager.bind_card_tap(card, claim_quest)
	else:
		var wait_lbl := ThemeManager.make_label("DEVAM EDİYOR", 17, "text_dim")
		wait_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bot_hb.add_child(wait_lbl)

	vb.add_child(bot_hb)
	return card


func _make_bonus_card(claimed_n: int, total_n: int) -> PanelContainer:
	var td: Dictionary = ThemeManager.get_theme_data()
	var bonus_ready: bool = DailyQuests.can_claim_bonus()
	var card := PanelContainer.new()
	var border_col: Color = Color("#F59E0B") if bonus_ready else (Color("#34D399") if DailyQuests.bonus_claimed else td["border_stone"])
	card.add_theme_stylebox_override("panel", ThemeManager.make_card_style(td["variants"]["amber_solid"][0] if td.has("variants") else Color("#261B09"), border_col, 18, 20, 18))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	card.add_child(hb)

	var icon := ThemeManager.make_icon("bomb", 46, "gold_light")
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 4)
	info.add_child(ThemeManager.make_label("GÜNÜN BONUSU  ·  +1 BOMBA", 23, "gold_light"))
	var sub_txt: String = "Tüm görevler tamamlandı!" if claimed_n >= total_n else "%d / %d görev tamamlandı" % [claimed_n, total_n]
	info.add_child(ThemeManager.make_label(sub_txt, 19, "text_dim"))
	hb.add_child(info)

	if DailyQuests.bonus_claimed:
		var done_btn := ThemeManager.make_button("ALINDI", 20, "emerald", 14, "check")
		done_btn.custom_minimum_size = Vector2(140, 60)
		done_btn.disabled = true
		hb.add_child(done_btn)
	elif bonus_ready:
		var claim_bonus := func() -> void:
			if DailyQuests.claim_bonus():
				AudioManager.play_purchase()
		var claim_btn := ThemeManager.make_button("AL", 24, "amber_solid", 14)
		claim_btn.custom_minimum_size = Vector2(130, 64)
		claim_btn.pressed.connect(claim_bonus)
		hb.add_child(claim_btn)
		ThemeManager.bind_card_tap(card, claim_bonus)

	return card
