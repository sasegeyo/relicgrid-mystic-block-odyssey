extends Control
## Ana Menü: Tok ve sade arayüz, Pazar & Altın barı, 7 günlük rün şeridi
## ve 2'li Sonsuz Mod (Normal / Özel) seçim penceresi.

const DAY_LETTERS: Array = ["P", "S", "Ç", "P", "C", "C", "P"]
const DAY_LETTERS_EN: Array = ["M", "T", "W", "T", "F", "S", "S"] # Türkçe dışındaki dillerde haftanın günleri

const QuestsPanelScript := preload("res://scripts/QuestsPanel.gd")
const ScenePreloaderScript := preload("res://scripts/ScenePreloader.gd")
const SettingsPanelScript := preload("res://scripts/SettingsPanel.gd")
const DailyLoginPanelScript := preload("res://scripts/DailyLoginPanel.gd")
const AchievementsPanelScript := preload("res://scripts/AchievementsPanel.gd")
const FriendsPanelScript := preload("res://scripts/FriendsPanel.gd")
const ThemePickerModalScript := preload("res://scripts/ThemePickerModal.gd")
const KvkkConsentModalScript := preload("res://scripts/KvkkConsentModal.gd")

var _time_acc: float = 0.0
var _redraw_acc: float = 0.0
var _dust_particles: CPUParticles2D = null
var _backdrop_canvas: Control
var _endless_orb: Control
var _mosaic_strip: Control
var _endless_modal: ColorRect
var _exit_modal: ColorRect
var _active_overlay: Control = null

## --- Açılış pencere sırası ---
## Aynı anda tek pencere, sabit öncelik: günlük giriş > hafta özeti > kalıcı ödül
## bildirimi > günlük hediye > başlangıç paketi. Oturum başına en fazla
## MAX_SESSION_MODALS pencere; kalanlar sonraki açılışa/menü dönüşüne kalır.
## Ödüller hiçbir zaman kaybolmaz: hafta özeti ve bildirimler gösterilene kadar
## kaynağında bekler; günlük hediye zaten hesaba eklenmiştir, sadece notu bekler.
## (KVKK onayı ve ilk tema seçimi zorunlu kurulum adımıdır, sınıra sayılmaz.)
const MAX_SESSION_MODALS: int = 3
static var _session_modals: int = 0


const NoticeModalScript := preload("res://scripts/NoticeModal.gd")


func _ready() -> void:
	# 0 Saniye Başlangıç: KVKK + Tema seçildiyse ve ilk oyunsa doğrudan tahtaya girer.
	if AnalyticsManager.has_consent_decision and ThemeManager.has_chosen_appearance and not GameState.first_launch_done and DisplayServer.get_name() != "headless":
		_start_first_session()
		return

	_backdrop_canvas = $BackdropCanvas
	_backdrop_canvas.draw.connect(_draw_mystic_backdrop)

	var dust := CPUParticles2D.new()
	dust.position = Vector2(360, 640)
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(360, 640)
	dust.amount = 24
	dust.lifetime = 4.5
	dust.gravity = Vector2(0, -14)
	dust.initial_velocity_min = 4.0
	dust.initial_velocity_max = 15.0
	dust.scale_amount_min = 2.0
	dust.scale_amount_max = 4.5
	dust.color = Color(0.99, 0.90, 0.54, 0.22)
	dust.emitting = not ThemeManager.reduced_motion
	dust.visible = not ThemeManager.reduced_motion
	_dust_particles = dust
	add_child(dust)
	move_child(dust, 1)

	ThemeManager.theme_changed.connect(_on_theme_changed)
	ThemeManager.apply_safe_area_margins($SafeMargin)
	get_viewport().size_changed.connect(_apply_tall_screen_balance)
	_rebuild_menu()
	if not AnalyticsManager.has_consent_decision and DisplayServer.get_name() != "headless":
		_open_kvkk_consent_popup.call_deferred()
	elif GameState.first_launch_done and not ThemeManager.has_chosen_appearance and DisplayServer.get_name() != "headless":
		_open_theme_picker_popup.call_deferred()
	elif GameState.can_claim_daily_login() and modal_budget_left():
		_open_daily_login_popup.call_deferred()
	elif DisplayServer.get_name() != "headless":
		_show_menu_extras.call_deferred()


static func modal_budget_left() -> bool:
	return _session_modals < MAX_SESSION_MODALS


static func note_modal_shown(modal_name: String) -> void:
	_session_modals += 1
	AnalyticsManager.log_event("menu_modal_shown", {"name": modal_name, "n": _session_modals})


static func note_modal_deferred(modal_name: String) -> void:
	AnalyticsManager.log_event("menu_modal_deferred", {"name": modal_name})


## İlk oturum: oyuncu rehberli Macera 1'e girer (adım adım el ile gösterim, ardından "MACERA 2").
## Eskiden doğrudan Sonsuz moda giriyordu: hedef ve rehber yoktu, ilk dakikada ne yapacağı belli değildi.
## Sonsuz modun kendi el rehberi, oyuncu Sonsuz'u ilk açtığında yine gösterilir.
func _start_first_session() -> void:
	# first_launch_done oyuncu ilk bölüme (GameScene) GİRDİKTEN sonra kaydedilir.
	GameState.active_mode = GameState.PlayMode.CAMPAIGN
	GameState.selected_stage = 1
	GameState.campaign_page = 0
	AnalyticsManager.log_event("first_launch_instant_play", {"mode": "campaign_1"})
	get_tree().change_scene_to_file.call_deferred("res://scenes/GameScene.tscn")


func _open_kvkk_consent_popup() -> void:
	if _active_overlay != null and is_instance_valid(_active_overlay):
		return
	var kv: Control = KvkkConsentModalScript.new()
	_active_overlay = kv
	kv.decided.connect(func(_granted: bool) -> void:
		_active_overlay = null
		# İlk açılışta çift modal duvarını önle: doğrudan oyuna gir, tema seçiciyi ilk dönüşe bırak
		if not GameState.first_launch_done:
			_start_first_session()
		elif not ThemeManager.has_chosen_appearance:
			_open_theme_picker_popup.call_deferred()
		else:
			_continue_post_onboarding_flow()
	)
	add_child(kv)


func _open_theme_picker_popup() -> void:
	if _active_overlay != null and is_instance_valid(_active_overlay):
		return
	var tp: Control = ThemePickerModalScript.new()
	_active_overlay = tp
	tp.chosen.connect(func(_mode: String) -> void:
		_active_overlay = null
		if not GameState.first_launch_done:
			_start_first_session()
		else:
			_continue_post_onboarding_flow()
	)
	add_child(tp)


func _continue_post_onboarding_flow() -> void:
	_rebuild_menu.call_deferred()
	if GameState.can_claim_daily_login() and modal_budget_left():
		_open_daily_login_popup.call_deferred()
	elif DisplayServer.get_name() != "headless":
		_show_menu_extras.call_deferred()


func _open_daily_login_popup() -> void:
	if _active_overlay != null and is_instance_valid(_active_overlay):
		return
	var dl: Control = DailyLoginPanelScript.new()
	_active_overlay = dl
	note_modal_shown("daily_login")
	dl.closed.connect(func() -> void:
		_active_overlay = null
		_rebuild_menu.call_deferred()
		_show_menu_extras.call_deferred()
	)
	add_child(dl)


func _on_theme_changed(_tid: String) -> void:
	_rebuild_menu.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Bildirim penceresi (NoticeModal) açıksa geri tuşunu o kendisi işler
		for ch in get_children():
			if ch.get_script() == NoticeModalScript:
				return
		if _active_overlay != null and is_instance_valid(_active_overlay):
			# Zorunlu KVKK onay penceresi geri tuşuyla atlanamaz; diğer tüm paneller kapanır
			if _active_overlay.get_script() == KvkkConsentModalScript:
				return
			AudioManager.play_ui_click()
			var was_theme_picker: bool = (_active_overlay.get_script() == ThemePickerModalScript)
			var was_daily_login: bool = (_active_overlay.get_script() == DailyLoginPanelScript)
			_active_overlay.queue_free()
			_active_overlay = null
			if was_theme_picker:
				ThemeManager.set_appearance_mode(ThemeManager.appearance_mode, true)
				_continue_post_onboarding_flow()
			elif was_daily_login and DisplayServer.get_name() != "headless":
				_rebuild_menu.call_deferred()
				_show_menu_extras.call_deferred()
			else:
				_rebuild_menu.call_deferred()
			return
		if _endless_modal != null and is_instance_valid(_endless_modal) and _endless_modal.visible:
			AudioManager.play_ui_click()
			_endless_modal.visible = false
			return
		if _exit_modal != null and is_instance_valid(_exit_modal):
			AudioManager.play_ui_click()
			_exit_modal.visible = not _exit_modal.visible


func _process(delta: float) -> void:
	if _dust_particles != null and is_instance_valid(_dust_particles):
		var want_dust: bool = not ThemeManager.reduced_motion
		if _dust_particles.emitting != want_dust:
			_dust_particles.emitting = want_dust
			_dust_particles.visible = want_dust
	if ThemeManager.reduced_motion:
		return
	if _active_overlay != null and is_instance_valid(_active_overlay) and _active_overlay.visible:
		return
	if _endless_modal != null and is_instance_valid(_endless_modal) and _endless_modal.visible:
		return
	if _exit_modal != null and is_instance_valid(_exit_modal) and _exit_modal.visible:
		return
	_time_acc += delta
	_redraw_acc += delta
	if _redraw_acc < 0.05:
		return
	_redraw_acc = 0.0
	if _backdrop_canvas != null:
		_backdrop_canvas.queue_redraw()
	if _endless_orb != null and is_instance_valid(_endless_orb):
		_endless_orb.queue_redraw()
	if _mosaic_strip != null and is_instance_valid(_mosaic_strip):
		_mosaic_strip.queue_redraw()


func _apply_tall_screen_balance() -> void:
	var margin: MarginContainer = get_node_or_null("SafeMargin")
	if margin == null:
		return
	var vp_h: float = get_viewport_rect().size.y
	var extra_h: float = maxf(0.0, vp_h - 1280.0)
	var pad_add: int = int(round(minf(extra_h * 0.14, 48.0)))
	ThemeManager.apply_safe_area_margins(margin, 24, 24 + pad_add, 24, 22 + pad_add)
	var main_vbox: VBoxContainer = get_node_or_null("SafeMargin/MainVBox")
	if main_vbox != null:
		main_vbox.add_theme_constant_override("separation", 18 + int(round(minf(extra_h * 0.04, 14.0))))


func _rebuild_menu() -> void:
	var main_vbox: VBoxContainer = $SafeMargin/MainVBox
	_apply_tall_screen_balance()
	for ch in main_vbox.get_children():
		ch.queue_free()
	if _endless_modal != null and is_instance_valid(_endless_modal):
		_endless_modal.queue_free()
		_endless_modal = null
	if _exit_modal != null and is_instance_valid(_exit_modal):
		_exit_modal.queue_free()
		_exit_modal = null

	# 1) SADE ÜST BAR (Sadece 3 öğe: Altın + Pazar + Ayarlar)
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	var coin_p: PanelContainer = ThemeManager.make_coin_pill(GameState.coins, 22)["panel"]
	coin_p.custom_minimum_size = Vector2(124, 60)
	top_bar.add_child(coin_p)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	var shop_btn := ThemeManager.make_button(ThemeManager.t("shop"), 20, "amber_solid", 16, "shop")
	shop_btn.custom_minimum_size = Vector2(132, 60)
	shop_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		ScenePreloaderScript.wait_done()
		ThemeManager.change_scene_smooth("res://scenes/ShopScene.tscn")
	)
	top_bar.add_child(shop_btn)

	var friends_btn := ThemeManager.make_button("", 22, "emerald", 16, "share")
	friends_btn.custom_minimum_size = Vector2(60, 60)
	friends_btn.tooltip_text = ThemeManager.localize("ARKADAŞLAR")
	friends_btn.pressed.connect(func() -> void:
		if _active_overlay != null and is_instance_valid(_active_overlay):
			return
		AudioManager.play_sfx("ui_click")
		var fp: Control = FriendsPanelScript.new()
		_active_overlay = fp
		fp.closed.connect(func() -> void:
			_active_overlay = null
			_rebuild_menu.call_deferred()
		)
		add_child(fp)
	)
	top_bar.add_child(friends_btn)

	var settings_btn := ThemeManager.make_button("", 22, "stone", 16, "settings")
	settings_btn.custom_minimum_size = Vector2(60, 60)
	settings_btn.pressed.connect(func() -> void:
		if _active_overlay != null and is_instance_valid(_active_overlay):
			return
		AudioManager.play_sfx("ui_click")
		var sp: Control = SettingsPanelScript.new()
		_active_overlay = sp
		sp.closed.connect(func() -> void:
			_active_overlay = null
			_rebuild_menu.call_deferred()
		)
		add_child(sp)
	)
	top_bar.add_child(settings_btn)
	main_vbox.add_child(top_bar)

	# 2) MERKEZ ODAK: HARAKETLİ 2 ALTIN ORAN HALKASI ORTASINDA RELICGRID LOGOSU (TAM ORTALI)
	var hero_vb := VBoxContainer.new()
	hero_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_vb.add_theme_constant_override("separation", 10)

	var orb_center := CenterContainer.new()
	orb_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_endless_orb = Control.new()
	_endless_orb.custom_minimum_size = Vector2(190, 170)
	_endless_orb.draw.connect(func() -> void:
		var c: Vector2 = _endless_orb.size * 0.5 + Vector2(0, sin(_time_acc * 1.6) * 4.0)
		var tdl: Dictionary = ThemeManager.get_theme_data()
		var tray := Rect2(c - Vector2(78, 72), Vector2(156, 150))
		ClayArt.puffy(_endless_orb, tray, tdl["card_dark"], 30.0, 9.0)
		var pals: Array = ["ruby", "", "amber", "jade", "sapphire", "", "amethyst", "jade", "amber"]
		var cell: float = 42.0
		var gap: float = 6.0
		var start: Vector2 = c - Vector2(cell * 1.5 + gap, cell * 1.5 + gap) - Vector2(0, 4)
		for k in range(9):
			var r := Rect2(start + Vector2(float(k % 3) * (cell + gap), float(k / 3) * (cell + gap)), Vector2(cell, cell))
			if str(pals[k]) == "":
				ClayArt.round_rect(_endless_orb, r.grow(-2.0), tdl["cell_stroke"], 11.0)
			else:
				PieceLibrary.draw_relic_tile(_endless_orb, r, str(pals[k]), k, 1.0, 0.0)
	)
	orb_center.add_child(_endless_orb)
	hero_vb.add_child(orb_center)
	var ribbon := Control.new()
	ribbon.custom_minimum_size = Vector2(0, 96)
	var ribbon_col: Color = ThemeManager.variant_bg("danger", Color("#F0857A"))
	ribbon.draw.connect(func() -> void:
		var rw: float = minf(ribbon.size.x, 520.0)
		var rr := Rect2(Vector2((ribbon.size.x - rw) * 0.5, 8), Vector2(rw, 76))
		ClayArt.puffy(ribbon, rr, ribbon_col, 38.0, 9.0)
	)
	var title_lbl := ThemeManager.make_title("RelicGrid", 60, Color("#FFFFFF"))
	title_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_lbl.offset_bottom = -6
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.add_theme_color_override("font_outline_color", ribbon_col.darkened(0.45))
	title_lbl.add_theme_constant_override("outline_size", 10)
	ribbon.add_child(title_lbl)
	hero_vb.add_child(ribbon)

	# Rekor rozeti
	var best_val: int = maxi(GameState.best_normal_endless, GameState.best_special_endless)
	var best_center := CenterContainer.new()
	var best_pill := _make_flat_card()
	var bp_hb := HBoxContainer.new()
	bp_hb.add_theme_constant_override("separation", 8)
	bp_hb.add_child(ThemeManager.make_icon("trophy", 22, "gold_light"))
	bp_hb.add_child(ThemeManager.make_label("%s: %d" % [ThemeManager.localize("EN İYİ"), best_val], 20, "gold_light", true))
	if GameState.vip:
		var vip_tag := ThemeManager.make_label("· ★ VIP", 18, Color("#FDE047"), true)
		bp_hb.add_child(vip_tag)
	if GameState.player_title != "":
		var title_tag := ThemeManager.make_label("· ✦ %s" % ThemeManager.localize(GameState.player_title), 16, "accent_secondary", true)
		bp_hb.add_child(title_tag)
	best_pill.add_child(bp_hb)
	best_center.add_child(best_pill)
	hero_vb.add_child(best_center)
	main_vbox.add_child(hero_vb)

	# 3) ANA BUTON: SONSUZ MOD (ara verildiğinde kaldığı yerden anında devam eder!)
	var action_vb := VBoxContainer.new()
	action_vb.add_theme_constant_override("separation", 14)

	var saved: Dictionary = BoardSaveManager.get_latest_run()
	var saved_endless_mode: int = -1
	var saved_endless_score: int = 0
	if not saved.is_empty():
		var sm: int = int(saved.get("mode", -1))
		if sm == int(GameState.PlayMode.MODE_NORMAL_ENDLESS) or sm == int(GameState.PlayMode.MODE_SPECIAL_ENDLESS):
			saved_endless_mode = sm
			saved_endless_score = int(saved.get("score", 0))

	var endless_btn_txt: String = ThemeManager.t("endless")
	if saved_endless_mode != -1 and saved_endless_score > 0:
		endless_btn_txt = "%s  ·  %d" % [ThemeManager.t("endless"), saved_endless_score]

	var endless_row := HBoxContainer.new()
	endless_row.add_theme_constant_override("separation", 10)
	var btn_endless := ThemeManager.make_button(endless_btn_txt, 36, "danger", 30, "play")
	btn_endless.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_endless.custom_minimum_size = Vector2(0, 112)
	btn_endless.pressed.connect(func() -> void:
		AudioManager.play_pickup()
		if saved_endless_mode != -1:
			# Oyuncu ara verdiyse Sonsuz Modda kaldığı yerden anında devam eder
			GameState.active_mode = saved_endless_mode as GameState.PlayMode
			ThemeManager.change_scene_smooth("res://scenes/GameScene.tscn")
		else:
			_endless_modal.visible = true
	)
	endless_row.add_child(btn_endless)

	# Kayıtlı oyun varken de Normal/Özel Sonsuz seçimine erişim sağlayan kompakt mod butonu
	if saved_endless_mode != -1:
		var btn_switch := ThemeManager.make_button("MOD", 18, "purple", 26, "refresh")
		btn_switch.custom_minimum_size = Vector2(114, 112)
		btn_switch.pressed.connect(func() -> void:
			AudioManager.play_ui_click()
			_endless_modal.visible = true
		)
		endless_row.add_child(btn_switch)
	action_vb.add_child(endless_row)

	# 2'li temiz yan modlar: MACERA + GÜNLÜK
	var sub_grid := GridContainer.new()
	sub_grid.columns = 2
	sub_grid.add_theme_constant_override("h_separation", 14)

	var btn_camp := _make_mode_button("%s%d/%d" % [ThemeManager.t("adventure_prefix"), GameState.unlocked_stage, GameState.MAX_CAMPAIGN_STAGE], "sword", "emerald", func() -> void:
		GameState.campaign_page = int((GameState.unlocked_stage - 1) / 20)
		ThemeManager.change_scene_smooth("res://scenes/CampaignMap.tscn")
	)
	sub_grid.add_child(btn_camp)

	var daily_done: bool = GameState.is_daily_completed_today()
	var btn_daily := _make_mode_button(ThemeManager.t("daily"), "check" if daily_done else "sun", "amber_solid", func() -> void:
		GameState.active_mode = GameState.PlayMode.DAILY_MOSAIC
		ThemeManager.change_scene_smooth("res://scenes/GameScene.tscn")
	)
	sub_grid.add_child(btn_daily)
	action_vb.add_child(sub_grid)

	# 7 Günlük Mozaik Rün Şeridi (kompakt seri takibi + tıklanınca Günlük Bulmaca kısayolu)
	var mosaic_card := _make_flat_card()
	mosaic_card.mouse_filter = Control.MOUSE_FILTER_STOP
	mosaic_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mosaic_card.gui_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (ev as InputEventMouseButton).pressed) \
				or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed):
			AudioManager.play_ui_click()
			GameState.active_mode = GameState.PlayMode.DAILY_MOSAIC
			ThemeManager.change_scene_smooth("res://scenes/GameScene.tscn")
	)
	var mosaic_vb := VBoxContainer.new()
	mosaic_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mosaic_vb.add_theme_constant_override("separation", 4)
	var mosaic_head := HBoxContainer.new()
	mosaic_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mosaic_title := ThemeManager.make_label("HAFTALIK MOZAİK", 15, "gold_light")
	mosaic_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mosaic_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mosaic_head.add_child(mosaic_title)
	if GameState.daily_streak > 0:
		var streak_lbl := ThemeManager.make_label(ThemeManager.localize("%d gün seri") % GameState.daily_streak, 14, "text_dim")
		streak_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mosaic_head.add_child(streak_lbl)
	mosaic_vb.add_child(mosaic_head)
	_mosaic_strip = Control.new()
	_mosaic_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mosaic_strip.custom_minimum_size = Vector2(0, 62)
	_mosaic_strip.draw.connect(_draw_weekly_mosaic_strip)
	mosaic_vb.add_child(_mosaic_strip)
	mosaic_card.add_child(mosaic_vb)
	action_vb.add_child(mosaic_card)
	main_vbox.add_child(action_vb)

	# Uzun ekranlarda (ör. 20:9) aksiyon bloğu ile alt menü arasında dengeli nefes alanı
	var mid_spacer := Control.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_spacer.size_flags_stretch_ratio = 0.25
	main_vbox.add_child(mid_spacer)

	# 4) ALT GEZİNTİ ÇUBUĞU (5 eşit simetrik sekme: Görev · Sezon · Lig · Klan · Profil)
	var nav_bar := HBoxContainer.new()
	nav_bar.add_theme_constant_override("separation", 10)

	var nav_quest := _make_nav_tab("quest", "emerald", DailyQuests.get_claimable_count(), func() -> void:
		if _active_overlay != null and is_instance_valid(_active_overlay):
			return
		var panel: Control = QuestsPanelScript.new()
		_active_overlay = panel
		panel.closed.connect(func() -> void:
			_active_overlay = null
			_rebuild_menu.call_deferred()
		)
		add_child(panel)
	)
	nav_bar.add_child(nav_quest)

	var nav_pass := _make_nav_tab("medal", "gold", BattlePass.get_claimable_count(), func() -> void:
		ThemeManager.change_scene_smooth("res://scenes/BattlePassScene.tscn")
	)
	nav_bar.add_child(nav_pass)

	var league_badge: Dictionary = GameState.get_league_badge_info()
	var nav_league := _make_nav_tab("trophy", "purple", int(league_badge.get("count", 0)), func() -> void:
		ThemeManager.change_scene_smooth("res://scenes/WeeklyCohort.tscn")
	, str(league_badge.get("text", "")))
	nav_bar.add_child(nav_league)

	var nav_clan := _make_nav_tab("star", "emerald", GameState.get_claimable_clan_chest_count(), func() -> void:
		ThemeManager.change_scene_smooth("res://scenes/ClanScene.tscn")
	)
	nav_bar.add_child(nav_clan)

	var nav_ach := _make_nav_tab("flame", "amber_solid", GameState.get_unclaimed_achievement_count(), func() -> void:
		if _active_overlay != null and is_instance_valid(_active_overlay):
			return
		var ap: Control = AchievementsPanelScript.new()
		_active_overlay = ap
		ap.closed.connect(func() -> void:
			_active_overlay = null
			_rebuild_menu.call_deferred()
		)
		add_child(ap)
	)
	nav_bar.add_child(nav_ach)
	main_vbox.add_child(nav_bar)

	# 5) REKLAM YER TUTUCU (NO ADS alındığında kalıcı gizlenir)
	if not GameState.no_ads:
		var ad_bar := ThemeManager.make_button("REKLAM  ·  NO ADS", 17, "stone", 12, "noads")
		ad_bar.custom_minimum_size = Vector2(0, 52)
		ad_bar.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			ScenePreloaderScript.wait_done()
			ThemeManager.change_scene_smooth("res://scenes/ShopScene.tscn")
		)
		main_vbox.add_child(ad_bar)

	_build_endless_selector_modal()
	_build_exit_confirm_modal()


func _make_nav_tab(icon_name: String, variant: String, badge_count: int, on_press: Callable, badge_text: String = "") -> Control:
	var names: Dictionary = {"quest": "GÖREV", "medal": "SEZON", "trophy": "LİG", "star": "KLAN", "flame": "BAŞARIM"}
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	var b := ThemeManager.make_button("", 28, variant, 26, icon_name)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 74)
	col.add_child(b)
	col.add_child(ThemeManager.make_label(str(names.get(icon_name, "")), 17, "text_main", true))
	b.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		on_press.call()
	)
	if badge_count > 0 or badge_text != "":
		b.add_child(_make_badge(badge_count, badge_text))
	return col


func _make_mode_button(txt: String, icon_name: String, variant: String, on_press: Callable) -> Button:
	var b := ThemeManager.make_button(txt, 24, variant, 18, icon_name)
	b.custom_minimum_size = Vector2(0, 82)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ThemeManager.autofit_text(b, 24, 15)
	b.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		on_press.call()
	)
	return b


## Butonun sağ üst köşesindeki kırmızı sayı/işaret rozeti.
func _make_badge(n: int, label_override: String = "") -> Control:
	var badge := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#DC2626")
	sb.set_corner_radius_all(14)
	sb.border_color = ThemeManager.get_color("bg_deep")
	sb.set_border_width_all(2)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	badge.add_theme_stylebox_override("panel", sb)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var txt: String = label_override if label_override != "" else str(n)
	badge.add_child(ThemeManager.make_label(txt, 15, Color.WHITE, true))
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left = -20
	badge.offset_top = -10
	return badge


## İnce taş kenarlı düz kart (istatistik ve mozaik için).
func _make_flat_card() -> PanelContainer:
	var td: Dictionary = ThemeManager.get_theme_data()
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = td["card_bg"]
	sb.border_color = td["border_stone"]
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	return p


func _build_endless_selector_modal() -> void:
	_endless_modal = ColorRect.new()
	_endless_modal.color = Color(0.02, 0.05, 0.04, 0.88)
	_endless_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_endless_modal.z_index = 35
	_endless_modal.visible = false

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_endless_modal.add_child(center)

	var dialog := ThemeManager.make_card_panel(true, 22, 20)
	dialog.custom_minimum_size = Vector2(620, 0)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)

	var header := HBoxContainer.new()
	var h_lbl := ThemeManager.make_title("SONSUZ MOD", 34, "gold_light", false)
	h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(h_lbl)

	var close_btn := ThemeManager.make_button("", 20, "stone", 14, "close")
	close_btn.custom_minimum_size = Vector2(50, 48)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_endless_modal.visible = false
	)
	header.add_child(close_btn)
	vb.add_child(header)

	# 2'li Seçim Kartları (Normal Sonsuz vs Özel Sonsuz)
	var cards_hb := HBoxContainer.new()
	cards_hb.add_theme_constant_override("separation", 16)

	cards_hb.add_child(_make_endless_mode_card(
		"infinity",
		"NORMAL",
		"Klasik 8x8 tahta",
		GameState.best_normal_endless,
		"emerald",
		func() -> void:
			AudioManager.play_sfx("ui_click")
			GameState.active_mode = GameState.PlayMode.MODE_NORMAL_ENDLESS
			ThemeManager.change_scene_smooth("res://scenes/GameScene.tscn")
	))

	cards_hb.add_child(_make_endless_mode_card(
		"star",
		"ÖZEL",
		"Değişen tahta · +%20 lig puanı",
		GameState.best_special_endless,
		"amber_solid",
		func() -> void:
			AudioManager.play_sfx("ui_click")
			GameState.active_mode = GameState.PlayMode.MODE_SPECIAL_ENDLESS
			ThemeManager.change_scene_smooth("res://scenes/GameScene.tscn")
	))

	vb.add_child(cards_hb)
	dialog.add_child(vb)
	center.add_child(dialog)
	ThemeManager.bind_backdrop_close(center, dialog, func() -> void:
		AudioManager.play_sfx("ui_click")
		_endless_modal.visible = false
	)
	add_child(_endless_modal)


func _build_exit_confirm_modal() -> void:
	_exit_modal = ColorRect.new()
	_exit_modal.color = Color(0.02, 0.05, 0.04, 0.90)
	_exit_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_exit_modal.z_index = 45
	_exit_modal.visible = false

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_exit_modal.add_child(center)

	var dialog := ThemeManager.make_card_panel(true, 28, 24)
	dialog.custom_minimum_size = Vector2(580, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)

	vb.add_child(ThemeManager.make_title(ThemeManager.t("exit_title"), 38, "gold_light", true))
	vb.add_child(ThemeManager.make_label(ThemeManager.t("exit_body"), 21, "text_dim", true))

	var btn_hb := HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 14)

	var cancel_btn := ThemeManager.make_button(ThemeManager.t("cancel"), 23, "stone", 16)
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.custom_minimum_size = Vector2(0, 74)
	cancel_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		_exit_modal.visible = false
	)
	btn_hb.add_child(cancel_btn)

	var quit_btn := ThemeManager.make_button(ThemeManager.t("exit_confirm"), 23, "danger", 16)
	quit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit_btn.custom_minimum_size = Vector2(0, 74)
	quit_btn.pressed.connect(func() -> void:
		GameState.save_game()
		get_tree().quit()
	)
	btn_hb.add_child(quit_btn)
	vb.add_child(btn_hb)

	dialog.add_child(vb)
	center.add_child(dialog)
	ThemeManager.bind_backdrop_close(center, dialog, func() -> void:
		AudioManager.play_ui_click()
		_exit_modal.visible = false
	)
	add_child(_exit_modal)


func _make_endless_mode_card(
	icon_txt: String,
	mode_title: String,
	badge_txt: String,
	best_val: int,
	btn_variant: String,
	on_play: Callable
) -> PanelContainer:
	var card := ThemeManager.make_card_panel(true, 16, 18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)

	var ic := ThemeManager.make_icon(icon_txt, 48, "gold_light")
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(ic)
	vb.add_child(ThemeManager.make_label(mode_title, 26, "text_main", true))
	vb.add_child(ThemeManager.make_label(badge_txt, 14, "text_dim", true))

	var best_box := ThemeManager.make_card_panel(false, 10, 8)
	var b_vb := VBoxContainer.new()
	b_vb.add_theme_constant_override("separation", 2)
	b_vb.add_child(ThemeManager.make_label("EN İYİ", 15, "text_dim", true))
	b_vb.add_child(ThemeManager.make_label("%d" % best_val, 28, "gold_light", true))
	best_box.add_child(b_vb)
	vb.add_child(best_box)

	var play_btn := ThemeManager.make_button("OYNA", 22, btn_variant, 14, "play")
	play_btn.custom_minimum_size = Vector2(0, 56)
	play_btn.pressed.connect(on_play)
	vb.add_child(play_btn)

	card.add_child(vb)
	return card


func _draw_mystic_backdrop() -> void:
	var td: Dictionary = ThemeManager.get_theme_data()
	var sz: Vector2 = _backdrop_canvas.size
	_backdrop_canvas.draw_rect(Rect2(Vector2.ZERO, sz), td["bg_deep"], true)

	if bool(td.get("clay", false)):
		var dark: bool = not bool(td.get("is_light", true))
		var g: Color = Color("#BFE3A0") if not dark else Color("#36503F")
		ClayArt.hill(_backdrop_canvas, Vector2(sz.x * 0.15, sz.y + 40), sz.x * 0.9, 190.0, g.darkened(0.05))
		ClayArt.hill(_backdrop_canvas, Vector2(sz.x * 0.85, sz.y + 60), sz.x * 0.9, 210.0, g)
		if not dark:
			var drift: float = fmod(_time_acc * 8.0, sz.x + 200.0)
			ClayArt.cloud(_backdrop_canvas, Vector2(fmod(120.0 + drift, sz.x + 200.0) - 100.0, sz.y * 0.08), 70.0)
			ClayArt.cloud(_backdrop_canvas, Vector2(fmod(sz.x * 0.7 + drift * 0.6, sz.x + 200.0) - 100.0, sz.y * 0.3), 56.0)
		return
	var center := Vector2(sz.x * 0.5, sz.y * 0.21)
	var wave: float = sin(_time_acc * 1.2) * 6.0
	_backdrop_canvas.draw_arc(center, 175.0 + wave, 0.0, TAU, 48, Color(0.96, 0.62, 0.04, 0.06), 2.0, true)
	var sec_col: Color = td["accent_secondary"]
	_backdrop_canvas.draw_arc(center, 250.0 - wave, 0.0, TAU, 64, Color(sec_col.r, sec_col.g, sec_col.b, 0.05), 1.5, true)


func _draw_weekly_mosaic_strip() -> void:
	var w: float = _mosaic_strip.size.x
	var gap: float = 10.0
	var tile_w: float = minf(58.0, (w - gap * 6.0) / 7.0)
	var start_x: float = (w - (tile_w * 7.0 + gap * 6.0)) * 0.5
	var today_idx: int = GameState.get_today_weekday_index()
	var pulse: float = 0.5 + 0.5 * sin(_time_acc * 4.5)
	var font: Font = ThemeManager.font_body if ThemeManager.font_body != null else ThemeDB.fallback_font
	var td: Dictionary = ThemeManager.get_theme_data()

	for i in range(7):
		var x: float = start_x + float(i) * (tile_w + gap)
		var r := Rect2(Vector2(x, 2.0), Vector2(tile_w, tile_w))
		var lit: bool = GameState.mosaic_week_days[i]
		if lit:
			var pals: Array = ["jade", "amber", "amethyst", "ruby", "sapphire", "jade", "amber"]
			PieceLibrary.draw_relic_tile(_mosaic_strip, r, str(pals[i]), i, 1.0, 0.45 + 0.45 * pulse)
		else:
			var rim: Color = td["border_gold"] if i == today_idx else td["border_stone"]
			if bool(td.get("clay", false)):
				ClayArt.round_rect(_mosaic_strip, r, rim, 14.0)
				ClayArt.round_rect(_mosaic_strip, r.grow(-3.0 if i == today_idx else -1.5), td["card_dark"], 12.0)
			else:
				_mosaic_strip.draw_rect(r, td["card_dark"], true)
				_mosaic_strip.draw_rect(r, rim, false, 2.0 if i == today_idx else 1.2)
			PieceLibrary.draw_rune_glyph(_mosaic_strip, r.get_center(), 9.0, i, Color(0.95, 0.93, 0.88, 0.20))

		if font != null:
			var day_col: Color = td["gold_light"] if (lit or i == today_idx) else td["text_dim"]
			_mosaic_strip.draw_string(
				font,
				Vector2(x, tile_w + 26.0),
				str((DAY_LETTERS if ThemeManager.lang == "tr" else DAY_LETTERS_EN)[i]),
				HORIZONTAL_ALIGNMENT_CENTER,
				tile_w,
				18,
				day_col
			)


# --- Menü açılışı: günlük bedava güçlendiriciler, açılan kalıcı ödüller, başlangıç paketi ---

func _show_menu_extras() -> void:
	if _active_overlay != null and is_instance_valid(_active_overlay):
		return
	# Günlük hediye her gün ilk menü açılışında hesaba eklenir (gecikse bile kaybolmasın);
	# penceresi ise sıraya girer.
	var perks: Array = AdManager.claim_daily_perks()
	if not perks.is_empty():
		AdManager.push_gift_notice({"title": "GÜNLÜK HEDİYEN", "lines": perks + [ThemeManager.localize("Reklam Yolu ödülü, her gün yenilenir.")], "icon": "gift", "name": "daily_gift"})
	_run_extras_queue(build_extras_queue())


## Gösterilecek pencere türleri, öncelik sırasıyla. İçerik gösterim anında alınır.
static func build_extras_queue() -> Array:
	var queue: Array = []
	if not GameState.week_summary.is_empty():
		queue.append("week")
	# VIP'nin günlük çarkı (satın alınmış hak: kaçmasın diye açılışta sunulur)
	if GameState.is_vip_wheel_available():
		queue.append("vip_wheel")
	if not AdManager._pending_notices.is_empty():
		queue.append("notices")
	for _i in range(AdManager.gift_backlog.size()):
		queue.append("gift")
	if GameState.should_auto_show_starter_pack():
		queue.append("starter")
	return queue


## Hafta kapanışı penceresi: lig sırası, terfi/düşme, ödüller.
func _week_summary_item(ws: Dictionary) -> Dictionary:
	var tiers: Array = GameState.LEAGUE_TIERS
	var from_i: int = clampi(int(ws.get("from", 0)), 0, tiers.size() - 1)
	var to_i: int = clampi(int(ws.get("to", 0)), 0, tiers.size() - 1)
	var is_trial: bool = bool(ws.get("trial_week", false))
	var lines: Array = []
	var title: String = "HAFTA BİTTİ"
	if is_trial:
		title = "TERFİ!" if to_i > from_i else "HOŞ GELDİN!"
		lines.append(ThemeManager.localize("İlk haftan! Asıl lig pazartesi başlıyor."))
		if to_i > from_i:
			lines.append(ThemeManager.localize("Yeni ligin: %s") % ThemeManager.localize(str(tiers[to_i]["name"])))
	else:
		if int(ws.get("points", 0)) > 0:
			lines.append(ThemeManager.localize("%s Ligi'nde %d. oldun") % [ThemeManager.localize(str(tiers[from_i]["name"])), int(ws.get("rank", 0))])
		else:
			lines.append(ThemeManager.localize("Geçen hafta hiç oynamadın."))
		if to_i > from_i:
			title = "TERFİ!"
			lines.append(ThemeManager.localize("Yeni ligin: %s") % ThemeManager.localize(str(tiers[to_i]["name"])))
		elif to_i < from_i:
			lines.append(ThemeManager.localize("Bu hafta %s Ligi'ndesin. İlk 5'e gir, geri dön!") % ThemeManager.localize(str(tiers[to_i]["name"])))
		elif bool(ws.get("shield_saved", false)):
			lines.append(ThemeManager.localize("Düşme koruman sayesinde ligde kaldın!"))
		else:
			lines.append(ThemeManager.localize("Ligde kaldın. İlk 5 bir üst lige çıkar."))
	if bool(ws.get("shield_granted", false)):
		lines.append(ThemeManager.localize("Bu hafta düşmeye karşı korunuyorsun"))
	if int(ws.get("coins", 0)) > 0:
		lines.append(ThemeManager.localize("Lig ödülü: +%d altın") % int(ws.get("coins", 0)))
	if int(ws.get("bp_xp", 0)) > 0:
		lines.append(ThemeManager.localize("Terfi bonusu: +%d Sezon XP") % int(ws.get("bp_xp", 0)))
	var title_unlocked: String = str(ws.get("title_unlocked", ""))
	if title_unlocked != "":
		lines.append(ThemeManager.localize("Kalıcı unvan açıldı: %s") % ThemeManager.localize(title_unlocked))
	if int(ws.get("clan_coins", 0)) > 0:
		lines.append(ThemeManager.localize("Açılmamış klan sandıkların: +%d altın") % int(ws.get("clan_coins", 0)))
	var clan_boosters: Variant = ws.get("clan_boosters", [])
	if typeof(clan_boosters) == TYPE_ARRAY and not (clan_boosters as Array).is_empty():
		var b_names: Dictionary = {"hammer": "Çekiç", "rotate": "Döndür", "refresh": "Yenile", "bomb": "Bomba"}
		var parts: Array = []
		for bid in clan_boosters:
			var bkey: String = str(bid)
			parts.append("+1 " + ThemeManager.localize(str(b_names.get(bkey, bkey))))
		lines.append(ThemeManager.localize("Klan sandığı güçlendiricileri: %s") % ", ".join(parts))
	return {"title": title, "lines": lines, "icon": "star"}


func _run_extras_queue(queue: Array) -> void:
	if queue.is_empty():
		return
	if not modal_budget_left():
		# Oturum sınırı doldu: kalanlar kaynağında bekler, sonraki açılışta gösterilir.
		for k in queue:
			note_modal_deferred(str(k))
		return
	var kind: String = str(queue.pop_front())
	var item: Dictionary = {}
	match kind:
		"week":
			var ws: Dictionary = GameState.pop_week_summary()
			if not ws.is_empty():
				item = _week_summary_item(ws)
		"notices":
			var notes: Array = AdManager.pop_notices()
			if not notes.is_empty():
				var lines: Array = []
				for n in notes:
					lines.append(ThemeManager.localize(str(n)))
				item = {"title": "KALICI ÖDÜL AÇILDI!", "lines": lines, "icon": "star"}
		"gift":
			item = AdManager.pop_gift_notice()
		"vip_wheel":
			if AdManager.show_vip_wheel(func() -> void:
				_rebuild_menu.call_deferred()
				_run_extras_queue(queue)
			):
				note_modal_shown("vip_wheel")
				return
		"starter":
			GameState.mark_starter_pack_shown()
			note_modal_shown("starter")
			_active_overlay = open_starter_pack_modal(self, func() -> void:
				_active_overlay = null
				_rebuild_menu.call_deferred()
				_run_extras_queue(queue)
			)
			return
	if item.is_empty():
		_run_extras_queue(queue)
		return
	note_modal_shown(kind)
	var m: Control = NoticeModalScript.new()
	m.title_text = str(item["title"])
	m.body_lines = item["lines"]
	m.primary_text = "HARİKA"
	m.icon_name = str(item.get("icon", "gift"))
	_active_overlay = m
	m.closed.connect(func() -> void:
		_active_overlay = null
		_rebuild_menu.call_deferred()
		_run_extras_queue(queue)
	)
	add_child(m)


## Başlangıç paketi teklifi. Mağaza da bunu kullanır. Pencereyi döndürür.
static func open_starter_pack_modal(parent: Node, on_closed: Callable) -> Control:
	var m: Control = NoticeModalScript.new()
	m.title_text = "BAŞLANGIÇ PAKETİ"
	m.body_lines = [
		ThemeManager.localize("%d Altın + her güçlendiriciden %d tane") % [GameState.STARTER_PACK_COINS, GameState.STARTER_PACK_BOOSTERS],
		ThemeManager.localize("Sadece bir kez · %d gün kaldı") % GameState.starter_pack_days_left(),
	]
	m.primary_text = ThemeManager.localize("SATIN AL") + " " + BillingManager.get_formatted_price(BillingManager.SKU_STARTER_PACK, BillingManager.STARTER_PACK_PRICE_LABEL)
	m.secondary_text = "Belki sonra"
	m.icon_name = "gift"
	m.primary_pressed.connect(func() -> void:
		AnalyticsManager.log_event("starter_pack_buy_tapped")
		BillingManager.purchase_product(BillingManager.SKU_STARTER_PACK, func(ok: bool) -> void:
			if ok and GameState.starter_pack_bought:  # paketi _grant_entitlement zaten verdi
				AudioManager.play_sfx("purchase")
		)
	)
	m.secondary_pressed.connect(func() -> void: AnalyticsManager.log_event("starter_pack_dismissed"))
	m.closed.connect(on_closed)
	AnalyticsManager.log_event("starter_pack_shown")
	parent.add_child(m)
	return m
