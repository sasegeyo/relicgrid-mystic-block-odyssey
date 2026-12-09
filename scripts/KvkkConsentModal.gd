extends Control
## İlk Açılış KVKK (6698) & Google Play Gizlilik Onay Penceresi (Çok Dilli + Kısa Özet + Detaylar).

signal decided(granted: bool)


func _ready() -> void:
	# UMP (AB/İngiltere) zaten onay kararını aldıysa kullanıcıya ikinci kez sorma.
	if AnalyticsManager.has_consent_decision:
		decided.emit(AnalyticsManager.consent_granted)
		queue_free()
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 65
	_build_ui()


func _build_ui() -> void:
	var is_tr: bool = (ThemeManager.lang == "tr")

	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.80) if not ThemeManager.is_light_theme() else Color(0.16, 0.11, 0.07, 0.65)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := ThemeManager.make_card_panel(true, 26, 26)
	dialog.custom_minimum_size = Vector2(656, 0)
	center.add_child(dialog)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	dialog.add_child(vb)

	var title_str: String = "KVKK & GİZLİLİK ONAYI" if is_tr else "PRIVACY & DATA CONSENT"
	vb.add_child(ThemeManager.make_title(title_str, 30, "gold_light", true))

	var summary_str: String = (
		"Oyun deneyimini ve dengesini iyileştirmek için yalnızca anonim oyun verileri (skor, kombo, tema, süre) işlenir. Ad, telefon, rehber veya konum KESİNLİKLE toplanmaz."
		if is_tr else
		"To improve gameplay balance and performance, we only process anonymous gameplay metrics (score, combo, theme, session time). Personal identity, contacts, or location are NEVER collected."
	)
	var sum_lbl := ThemeManager.make_label(summary_str, 18, "text_main", false)
	sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sum_lbl)

	# Açılır/Kapanır Detaylı Aydınlatma Metni (ilk açılışta ekranı boğmaz)
	var details_box := PanelContainer.new()
	details_box.add_theme_stylebox_override("panel", ThemeManager.make_card_style(ThemeManager.get_color("card_dark"), ThemeManager.get_color("border_stone"), 14, 14, 12))
	details_box.custom_minimum_size = Vector2(0, 290)
	details_box.visible = false

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeManager.enable_touch_scroll(scroll)

	var full_text: String = (
		"6698 sayılı KVKK ve Google Play Gizlilik Politikası kapsamında:\n\n"
		+ "• Toplanan Veriler: Skor, rekor, kombo/satır sayıları, oyun süresi, mod/tema/dil, kullanılan jokerler, Battle Pass ilerlemesi ve anonim rastgele oyuncu kimliği (UUID).\n\n"
		+ "• Toplanmayan Veriler: Gerçek ad, T.C. kimlik, telefon, rehber veya kesin konum kesinlikle toplanmaz.\n\n"
		+ "• Amaç: Oyun dengesi, performans iyileştirme, Google UMP onay yönetimi, Google AdMob (onay yoksa yalnızca kişiselleştirilmemiş reklam) ve Google Play Faturalandırma.\n\n"
		+ "• Haklarınız (KVKK m.11): Ayarlar > KVKK & Gizlilik ekranından onayınızı her zaman değiştirebilir veya yerel verilerinizi silebilirsiniz."
		if is_tr else
		"Under Google Play Privacy Policy & Data Protection laws:\n\n"
		+ "• Collected Gameplay Data: Scores, best records, combos/lines cleared, session duration, mode/theme/language, boosters used, Battle Pass progress, and an anonymous random UUID.\n\n"
		+ "• Never Collected: Real name, phone number, contacts, camera/mic, or precise location.\n\n"
		+ "• Purpose: Gameplay balancing, performance optimization, Google UMP consent management, Google AdMob (non-personalized ads only if declined), and Google Play Billing.\n\n"
		+ "• Your Rights: You can change consent or wipe local telemetry anytime in Settings > Privacy."
	)
	var body := ThemeManager.make_label(full_text, 16, "text_main", false)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(body)
	details_box.add_child(scroll)

	var toggle_lbl_show: String = "DETAYLARI GÖSTER" if is_tr else "SHOW FULL DETAILS"
	var toggle_lbl_hide: String = "DETAYLARI GİZLE" if is_tr else "HIDE DETAILS"
	var details_btn := ThemeManager.make_button(toggle_lbl_show, 16, "stone", 12)
	details_btn.custom_minimum_size = Vector2(0, 48)
	details_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		details_box.visible = not details_box.visible
		details_btn.text = toggle_lbl_hide if details_box.visible else toggle_lbl_show
	)
	vb.add_child(details_btn)
	vb.add_child(details_box)

	var accept_btn := ThemeManager.make_button("ONAYLA VE OYNA" if is_tr else "ACCEPT & PLAY", 24, "emerald", 18, "check")
	accept_btn.custom_minimum_size = Vector2(0, 80)
	accept_btn.pressed.connect(func() -> void:
		AudioManager.play_pickup()
		AnalyticsManager.set_consent(true)
		decided.emit(true)
		queue_free()
	)
	vb.add_child(accept_btn)

	# İki seçenek eşit boyutta ve ağırlıkta (onay ekranı yönlendirmesin).
	var essential_btn := ThemeManager.make_button("SADECE ZORUNLU VERİLER" if is_tr else "ESSENTIAL ONLY", 24, "stone", 18)
	essential_btn.custom_minimum_size = Vector2(0, 80)
	essential_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		AnalyticsManager.set_consent(false)
		decided.emit(false)
		queue_free()
	)
	vb.add_child(essential_btn)
