extends Control
## Ana Menü Ayarlar paneli: Oyuncu Adı, Ses & Oynanış akordeonu,
## Dil (Türkçe / English) ve Gizlilik Politikası penceresi.

signal closed

var _privacy_overlay: ColorRect = null
var _conflict_overlay: ColorRect = null
var _cloud_status_lbl: Label = null
var _closed_once: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 42
	if CloudAccountManager != null:
		if not CloudAccountManager.sign_in_changed.is_connected(_on_cloud_sign_in_changed):
			CloudAccountManager.sign_in_changed.connect(_on_cloud_sign_in_changed)
		if not CloudAccountManager.sync_completed.is_connected(_on_cloud_sync_completed):
			CloudAccountManager.sync_completed.connect(_on_cloud_sync_completed)
		if not CloudAccountManager.conflict_detected.is_connected(_on_cloud_conflict):
			CloudAccountManager.conflict_detected.connect(_on_cloud_conflict)
	_build_ui()


func _exit_tree() -> void:
	if CloudAccountManager != null:
		if CloudAccountManager.sign_in_changed.is_connected(_on_cloud_sign_in_changed):
			CloudAccountManager.sign_in_changed.disconnect(_on_cloud_sign_in_changed)
		if CloudAccountManager.sync_completed.is_connected(_on_cloud_sync_completed):
			CloudAccountManager.sync_completed.disconnect(_on_cloud_sync_completed)
		if CloudAccountManager.conflict_detected.is_connected(_on_cloud_conflict):
			CloudAccountManager.conflict_detected.disconnect(_on_cloud_conflict)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _conflict_overlay != null and is_instance_valid(_conflict_overlay) and _conflict_overlay.visible:
			_conflict_overlay.visible = false
		elif _privacy_overlay != null and is_instance_valid(_privacy_overlay) and _privacy_overlay.visible:
			_privacy_overlay.visible = false
		else:
			_close_panel()


func _close_panel() -> void:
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

	var dialog := ThemeManager.make_card_panel(true, 28, 26)
	dialog.custom_minimum_size = Vector2(640, 0)
	center.add_child(dialog)
	ThemeManager.bind_backdrop_close(center, dialog, _close_panel)
	ThemeManager.animate_modal_open(dialog, bg)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vp_h: float = get_viewport_rect().size.y if get_viewport() != null else 1280.0
	scroll.custom_minimum_size = Vector2(584, minf(maxf(vp_h - 160.0, 620.0), 1020.0))
	dialog.add_child(scroll)
	var TouchScroll = load("res://scripts/TouchScrollHelper.gd")
	if TouchScroll != null:
		var ts: Node = TouchScroll.new()
		scroll.add_child(ts)
		ts.attach(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 16)
	scroll.add_child(vb)

	var seq_items: Array[Control] = []

	# Başlık + kapatma
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	var title := ThemeManager.make_title(ThemeManager.t("settings"), 42, "gold_light", false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)

	var close_btn := ThemeManager.make_button("", 24, "stone", 16, "close")
	close_btn.custom_minimum_size = Vector2(64, 64)
	close_btn.pressed.connect(_close_panel)
	header.add_child(close_btn)
	vb.add_child(header)
	seq_items.append(header)

	# 1) Oyuncu Adı (Ayda 1 değiştirilebilir, benzersiz #kod, hakaret/yetkili korumalı)
	var name_card := _make_inset_box()
	var name_vb := VBoxContainer.new()
	name_vb.add_theme_constant_override("separation", 8)
	var name_head := HBoxContainer.new()
	var nh_lbl := ThemeManager.make_label(ThemeManager.t("player_name"), 18, "text_dim")
	nh_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_head.add_child(nh_lbl)
	name_head.add_child(ThemeManager.make_label(GameState.get_player_tag(), 17, "gold_light"))
	name_vb.add_child(name_head)

	var name_hb := HBoxContainer.new()
	name_hb.add_theme_constant_override("separation", 10)
	var name_edit := LineEdit.new()
	name_edit.text = ThemeManager.localize(GameState.player_callsign) if GameState.player_callsign == "Mistik Mimar" else GameState.player_callsign
	name_edit.max_length = 16
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.custom_minimum_size = Vector2(0, 62)
	name_edit.add_theme_font_size_override("font_size", 24)
	name_edit.add_theme_color_override("font_color", ThemeManager.get_color("text_main"))
	var le_sb := StyleBoxFlat.new()
	le_sb.bg_color = ThemeManager.get_color("bg_deep")
	le_sb.border_color = ThemeManager.get_color("border_stone")
	le_sb.set_border_width_all(2)
	le_sb.set_corner_radius_all(14)
	le_sb.content_margin_left = 14
	le_sb.content_margin_right = 14
	name_edit.add_theme_stylebox_override("normal", le_sb)
	var le_focus: StyleBoxFlat = le_sb.duplicate()
	le_focus.border_color = ThemeManager.get_color("border_gold")
	name_edit.add_theme_stylebox_override("focus", le_focus)
	var days_left_name: int = GameState.days_until_name_change()
	name_edit.editable = (days_left_name <= 0)
	name_hb.add_child(name_edit)

	var name_feedback := ThemeManager.make_label(
		(ThemeManager.localize("İsmini %d gün sonra değiştirebilirsin.") % days_left_name) if days_left_name > 0 else ThemeManager.localize("Ayda 1 kez değiştirilebilir."),
		14, "text_dim"
	)
	name_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var save_btn := ThemeManager.make_button(ThemeManager.t("save"), 20, "emerald" if days_left_name <= 0 else "stone", 14)
	save_btn.custom_minimum_size = Vector2(142, 62)
	save_btn.disabled = (days_left_name > 0)
	save_btn.pressed.connect(func() -> void:
		var res: Dictionary = GameState.validate_and_set_callsign(name_edit.text)
		if bool(res.get("ok", false)):
			AudioManager.play_purchase()
			save_btn.text = ThemeManager.t("saved")
			save_btn.disabled = true
			name_edit.editable = false
			name_feedback.text = ThemeManager.localize("İsmini %d gün sonra değiştirebilirsin.") % GameState.NAME_CHANGE_COOLDOWN_DAYS
			name_feedback.add_theme_color_override("font_color", Color("#34D399"))
		else:
			AudioManager.play_invalid()
			var err_t: String = str(res.get("error", ""))
			var dl: int = int(res.get("days_left", 0))
			name_feedback.text = (ThemeManager.localize(err_t) % dl) if dl > 0 else ThemeManager.localize(err_t)
			name_feedback.add_theme_color_override("font_color", Color("#F87171"))
	)
	name_hb.add_child(save_btn)
	name_vb.add_child(name_hb)
	name_vb.add_child(name_feedback)
	name_card.add_child(name_vb)
	vb.add_child(name_card)
	seq_items.append(name_card)

	# 1b) Google Play Oyunlar · Bulut Kayıt Hesabı
	var cloud_card := _make_cloud_account_card()
	vb.add_child(cloud_card)
	seq_items.append(cloud_card)

	# 2) Açılır Akordeon: SES & OYNANIŞ
	var prefs_open: Array = [false]
	var prefs_btn := ThemeManager.make_button(ThemeManager.t("audio_and_play") + "   ▾", 25, "stone", 18, "sound")
	prefs_btn.custom_minimum_size = Vector2(0, 80)
	vb.add_child(prefs_btn)
	seq_items.append(prefs_btn)

	var prefs_drawer := _make_inset_box()
	prefs_drawer.visible = false
	var prefs_vb := VBoxContainer.new()
	prefs_vb.add_theme_constant_override("separation", 12)

	var mus_btn := _make_toggle_row(ThemeManager.localize("MÜZİK"), not AudioManager.music_muted)
	mus_btn.pressed.connect(func() -> void:
		AudioManager.toggle_music()
		_update_toggle_row(mus_btn, ThemeManager.localize("MÜZİK"), not AudioManager.music_muted)
	)
	prefs_vb.add_child(mus_btn)

	var snd_btn := _make_toggle_row(ThemeManager.localize("BLOK KOYMA EFEKTLERİ"), not AudioManager.block_sfx_muted)
	snd_btn.pressed.connect(func() -> void:
		AudioManager.toggle_block_sfx()
		_update_toggle_row(snd_btn, ThemeManager.localize("BLOK KOYMA EFEKTLERİ"), not AudioManager.block_sfx_muted)
	)
	prefs_vb.add_child(snd_btn)

	var hap_btn := _make_toggle_row(ThemeManager.t("haptics"), not AudioManager.haptics_muted)
	hap_btn.pressed.connect(func() -> void:
		AudioManager.toggle_haptics()
		_update_toggle_row(hap_btn, ThemeManager.t("haptics"), not AudioManager.haptics_muted)
	)
	prefs_vb.add_child(hap_btn)

	var cb_btn := _make_toggle_row(ThemeManager.t("colorblind"), ThemeManager.colorblind_mode)
	cb_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		var cb_on: bool = ThemeManager.toggle_colorblind_mode()
		_update_toggle_row(cb_btn, ThemeManager.t("colorblind"), cb_on)
	)
	prefs_vb.add_child(cb_btn)

	var rm_btn := _make_toggle_row(ThemeManager.t("reduced_motion"), ThemeManager.reduced_motion)
	rm_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		var rm_on: bool = ThemeManager.toggle_reduced_motion()
		_update_toggle_row(rm_btn, ThemeManager.t("reduced_motion"), rm_on)
	)
	prefs_vb.add_child(rm_btn)

	var dm_btn := ThemeManager.make_button("%s   ·   %s" % [ThemeManager.localize("TEMA"), ThemeManager.get_appearance_label()], 22, "emerald" if ThemeManager.dark_mode else "stone", 16)
	dm_btn.custom_minimum_size = Vector2(0, 70)
	dm_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		ThemeManager.toggle_dark_mode()
		# Ayarlar panelini kapatmadan yerinde yeni tema renkleriyle yenile
		for ch in get_children():
			remove_child(ch)
			ch.queue_free()
		_privacy_overlay = null
		_build_ui()
	)
	prefs_vb.add_child(dm_btn)

	prefs_drawer.add_child(prefs_vb)
	vb.add_child(prefs_drawer)

	# 3) Dil Seçimi (Top 10 Mobil Oyun Dili — açılır 2 sütunlu seçici)
	var lang_open: Array = [false]
	var lang_btn := ThemeManager.make_button("%s   ·   %s   ▾" % [ThemeManager.t("language"), ThemeManager.t("lang_name")], 24, "gold", 18)
	lang_btn.custom_minimum_size = Vector2(0, 78)
	vb.add_child(lang_btn)
	seq_items.append(lang_btn)

	var lang_drawer := _make_inset_box()
	lang_drawer.visible = false
	var lang_grid := GridContainer.new()
	lang_grid.columns = 2
	lang_grid.add_theme_constant_override("h_separation", 10)
	lang_grid.add_theme_constant_override("v_separation", 10)
	for code_var in ThemeManager.LANG_ORDER:
		var code: String = str(code_var)
		var is_cur: bool = (code == ThemeManager.lang)
		var lb := ThemeManager.make_button(str(ThemeManager.LANG_NAMES[code]), 20, "emerald" if is_cur else "stone", 14)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.custom_minimum_size = Vector2(0, 56)
		lb.pressed.connect(func() -> void:
			AudioManager.play_ui_click()
			ThemeManager.set_language(code)
			for ch in get_children():
				remove_child(ch)
				ch.queue_free()
			_privacy_overlay = null
			_build_ui()
		)
		lang_grid.add_child(lb)
	lang_drawer.add_child(lang_grid)
	vb.add_child(lang_drawer)

	prefs_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		prefs_open[0] = not bool(prefs_open[0])
		prefs_drawer.visible = bool(prefs_open[0])
		prefs_btn.text = ThemeManager.t("audio_and_play") + ("   ▴" if bool(prefs_open[0]) else "   ▾")
		if bool(prefs_open[0]):
			lang_open[0] = false
			lang_drawer.visible = false
			lang_btn.text = "%s   ·   %s   ▾" % [ThemeManager.t("language"), ThemeManager.t("lang_name")]
			_animate_sequence(prefs_vb.get_children())
	)

	lang_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		lang_open[0] = not bool(lang_open[0])
		lang_drawer.visible = bool(lang_open[0])
		lang_btn.text = "%s   ·   %s   %s" % [ThemeManager.t("language"), ThemeManager.t("lang_name"), "▴" if bool(lang_open[0]) else "▾"]
		if bool(lang_open[0]):
			prefs_open[0] = false
			prefs_drawer.visible = false
			prefs_btn.text = ThemeManager.t("audio_and_play") + "   ▾"
			_animate_sequence(lang_grid.get_children())
	)

	# 4) Gizlilik Politikası
	var priv_btn := ThemeManager.make_button(ThemeManager.t("privacy_policy"), 23, "stone", 18)
	priv_btn.custom_minimum_size = Vector2(0, 74)
	priv_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		_show_privacy_modal()
	)
	vb.add_child(priv_btn)
	seq_items.append(priv_btn)

	_animate_sequence(seq_items)


func _rebuild_in_place() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_privacy_overlay = null
	_conflict_overlay = null
	_cloud_status_lbl = null
	_build_ui()


func _on_cloud_sign_in_changed(_signed_in: bool) -> void:
	_rebuild_in_place.call_deferred()


func _on_cloud_sync_completed(ok: bool, message: String) -> void:
	if _cloud_status_lbl != null and is_instance_valid(_cloud_status_lbl):
		_cloud_status_lbl.text = ThemeManager.localize(message)
		_cloud_status_lbl.add_theme_color_override("font_color", Color("#34D399") if ok else Color("#F87171"))
	if ok:
		AudioManager.play_purchase()
		_rebuild_in_place.call_deferred()
	else:
		AudioManager.play_invalid()


func _on_cloud_conflict(local_sum: Dictionary, cloud_sum: Dictionary) -> void:
	_show_conflict_modal(local_sum, cloud_sum)


func _make_cloud_account_card() -> PanelContainer:
	var card := _make_inset_box()
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 8)

	var head := HBoxContainer.new()
	var title_lbl := ThemeManager.make_label(ThemeManager.localize("GOOGLE PLAY OYUNLAR · BULUT KAYIT"), 16, "gold_light")
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_lbl)

	var mode_tag: String = ""
	if CloudAccountManager.get_backend_mode() == "debug_sim":
		mode_tag = " (" + ThemeManager.localize("Test") + ")"
	var badge_txt: String = (ThemeManager.localize("BAĞLI") + mode_tag) if CloudAccountManager.is_signed_in else ThemeManager.localize("BAĞLI DEĞİL")
	var badge_lbl := ThemeManager.make_label(badge_txt, 14, "emerald_light" if CloudAccountManager.is_signed_in else "text_dim")
	head.add_child(badge_lbl)
	cvb.add_child(head)

	if not CloudAccountManager.is_signed_in:
		var info := ThemeManager.make_label(
			ThemeManager.localize("İlerlemeni Google Play Oyunlar hesabına yedekle, başka cihazda kaldığın yerden devam et."),
			15, "text_dim"
		)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cvb.add_child(info)

		var connect_btn := ThemeManager.make_button(ThemeManager.localize("GOOGLE PLAY OYUNLAR İLE BAĞLAN"), 19, "emerald", 14)
		connect_btn.custom_minimum_size = Vector2(0, 62)
		connect_btn.pressed.connect(func() -> void:
			AudioManager.play_ui_click()
			CloudAccountManager.sign_in_google_play()
		)
		cvb.add_child(connect_btn)
	else:
		var sub := ThemeManager.make_label(
			"%s  ·  %s: %s" % [
				CloudAccountManager.display_name,
				ThemeManager.localize("Son yedek"),
				CloudAccountManager.get_last_sync_label()
			],
			15, "text_main"
		)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cvb.add_child(sub)

		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 8)

		var up_btn := ThemeManager.make_button(ThemeManager.localize("BULUTA YEDEKLE"), 16, "emerald", 12)
		up_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		up_btn.custom_minimum_size = Vector2(0, 52)
		up_btn.pressed.connect(func() -> void:
			AudioManager.play_ui_click()
			CloudAccountManager.upload_progress_now()
		)
		btn_row.add_child(up_btn)

		var down_btn := ThemeManager.make_button(ThemeManager.localize("BULUTTAN YÜKLE"), 16, "gold", 12)
		down_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		down_btn.custom_minimum_size = Vector2(0, 52)
		down_btn.pressed.connect(func() -> void:
			AudioManager.play_ui_click()
			CloudAccountManager.pull_progress_now()
		)
		btn_row.add_child(down_btn)

		var out_btn := ThemeManager.make_button(ThemeManager.localize("ÇIKIŞ"), 16, "stone", 12)
		out_btn.custom_minimum_size = Vector2(96, 52)
		out_btn.pressed.connect(func() -> void:
			AudioManager.play_ui_click()
			CloudAccountManager.sign_out()
		)
		btn_row.add_child(out_btn)
		cvb.add_child(btn_row)

	_cloud_status_lbl = ThemeManager.make_label(
		ThemeManager.localize(CloudAccountManager.last_status_message) if CloudAccountManager.last_status_message != "" else "",
		14, "text_dim"
	)
	_cloud_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cloud_status_lbl.visible = (_cloud_status_lbl.text != "")
	cvb.add_child(_cloud_status_lbl)

	card.add_child(cvb)
	return card


func _show_conflict_modal(local_sum: Dictionary, cloud_sum: Dictionary) -> void:
	if _conflict_overlay != null and is_instance_valid(_conflict_overlay):
		_conflict_overlay.queue_free()
	_conflict_overlay = ColorRect.new()
	_conflict_overlay.color = Color(0.01, 0.03, 0.02, 0.94)
	_conflict_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_conflict_overlay.z_index = 48

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_conflict_overlay.add_child(center)

	var card := ThemeManager.make_card_panel(true, 26, 24)
	card.custom_minimum_size = Vector2(620, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)

	vb.add_child(ThemeManager.make_title(ThemeManager.localize("BULUT KAYDI SEÇİMİ"), 30, "gold_light", true))
	var desc := ThemeManager.make_label(
		ThemeManager.localize("Bu cihazda ve bulutta farklı ilerlemeler bulundu. Hangisiyle devam etmek istersin? (VIP ve reklamsız hakların her iki durumda da korunur.)"),
		17, "text_main"
	)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)

	var local_txt: String = "%s\n%s %d  ·  %d %s  ·  %s: %d" % [
		ThemeManager.localize("BU CİHAZ"),
		ThemeManager.localize("Bölüm"), int(local_sum.get("unlocked_stage", 1)),
		int(local_sum.get("coins", 0)), ThemeManager.localize("Altın"),
		ThemeManager.localize("Rekor"), int(local_sum.get("best_endless", 0))
	]
	var cloud_txt: String = "%s\n%s %d  ·  %d %s  ·  %s: %d" % [
		ThemeManager.localize("BULUT KAYDI"),
		ThemeManager.localize("Bölüm"), int(cloud_sum.get("unlocked_stage", 1)),
		int(cloud_sum.get("coins", 0)), ThemeManager.localize("Altın"),
		ThemeManager.localize("Rekor"), int(cloud_sum.get("best_endless", 0))
	]

	var local_btn := ThemeManager.make_button(local_txt, 18, "stone", 16)
	local_btn.custom_minimum_size = Vector2(0, 86)
	local_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		_conflict_overlay.queue_free()
		_conflict_overlay = null
		CloudAccountManager.resolve_conflict("local")
	)
	vb.add_child(local_btn)

	var cloud_btn := ThemeManager.make_button(cloud_txt, 18, "emerald", 16)
	cloud_btn.custom_minimum_size = Vector2(0, 86)
	cloud_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		_conflict_overlay.queue_free()
		_conflict_overlay = null
		CloudAccountManager.resolve_conflict("cloud")
	)
	vb.add_child(cloud_btn)

	card.add_child(vb)
	center.add_child(card)
	add_child(_conflict_overlay)


func _show_privacy_modal() -> void:
	if _privacy_overlay != null and is_instance_valid(_privacy_overlay):
		_privacy_overlay.visible = true
		return
	_privacy_overlay = ColorRect.new()
	_privacy_overlay.color = Color(0.01, 0.03, 0.02, 0.94)
	_privacy_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_privacy_overlay.z_index = 45

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_privacy_overlay.add_child(center)

	var card := ThemeManager.make_card_panel(true, 26, 24)
	card.custom_minimum_size = Vector2(630, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)

	vb.add_child(ThemeManager.make_title(ThemeManager.t("privacy_title"), 34, "gold_light", true))

	var body := ThemeManager.make_label(ThemeManager.t("privacy_body"), 20, "text_main")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(body)

	var consent_btn := _make_toggle_row(ThemeManager.localize("KVKK VERİ ONAYI"), AnalyticsManager.consent_granted)
	consent_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		AnalyticsManager.set_consent(not AnalyticsManager.consent_granted)
		_update_toggle_row(consent_btn, ThemeManager.localize("KVKK VERİ ONAYI"), AnalyticsManager.consent_granted)
	)
	vb.add_child(consent_btn)

	var ok_btn := ThemeManager.make_button(ThemeManager.t("close"), 24, "gold", 16)
	ok_btn.custom_minimum_size = Vector2(0, 72)
	ok_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		_privacy_overlay.visible = false
	)
	vb.add_child(ok_btn)
	card.add_child(vb)
	center.add_child(card)
	ThemeManager.bind_backdrop_close(center, card, func() -> void:
		AudioManager.play_ui_click()
		_privacy_overlay.visible = false
	)
	add_child(_privacy_overlay)


func _make_inset_box() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeManager.get_color("card_dark")
	sb.border_color = ThemeManager.get_color("border_stone")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_toggle_row(label_txt: String, is_on: bool) -> Button:
	var btn := ThemeManager.make_button("", 23, "emerald" if is_on else "stone", 16)
	btn.custom_minimum_size = Vector2(0, 70)
	_update_toggle_row(btn, label_txt, is_on)
	return btn


func _update_toggle_row(btn: Button, label_txt: String, is_on: bool) -> void:
	var sample := ThemeManager.make_button("", 23, "emerald" if is_on else "stone", 16)
	for st in ["normal", "hover", "pressed", "disabled"]:
		btn.add_theme_stylebox_override(st, sample.get_theme_stylebox(st))
	sample.free()
	btn.text = "%s   ·   %s" % [label_txt, ThemeManager.t("on") if is_on else ThemeManager.t("off")]


func _animate_sequence(items: Array) -> void:
	if ThemeManager.reduced_motion:
		for item in items:
			var ctrl := item as Control
			if ctrl != null and is_instance_valid(ctrl):
				ctrl.modulate.a = 1.0
		return
	for i in range(items.size()):
		var ctrl := items[i] as Control
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		ctrl.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(float(i) * 0.045)
		tw.tween_property(ctrl, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
