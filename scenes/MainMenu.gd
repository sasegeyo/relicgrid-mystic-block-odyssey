extends "res://scripts/MenuPage.gd"
const RelicHall := preload("res://scripts/RelicHall.gd")
## Ana Menü: Tok ve sade arayüz, Pazar & Altın barı, 7 günlük rün şeridi
## ve son oynanan moda hızlı erişim.

const DAY_LETTERS: Array = ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]
const DAY_LETTERS_EN: Array = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"] # Türkçe dışındaki dillerde haftanın günleri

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
var _mosaic_strip: Control
var _selected_mode: int = -1
var _selected_stage: int = 1
var _exit_modal: ColorRect
var _active_overlay: Control = null
var _shop_btn: Button = null
var _nav_clan_btn: Button = null


func _open_shop() -> void:
	AudioManager.play_sfx("ui_click")
	ScenePreloaderScript.wait_done()
	if not slide_to_page("res://scenes/ShopScene.tscn"):
		ThemeManager.change_scene_smooth("res://scenes/ShopScene.tscn")


func _open_clan() -> void:
	if not slide_to_page("res://scenes/ClanScene.tscn"):
		ThemeManager.change_scene_smooth("res://scenes/ClanScene.tscn")


func _on_page_scroll_progress(progress: float) -> void:
	# Clash Royale tarzı alt menü / Pazar sekme ölçek senkronu.
	var clan_weight := clampf(progress, 0.0, 1.0)
	var shop_weight := clampf(-progress, 0.0, 1.0)
	if is_instance_valid(_nav_clan_btn):
		_nav_clan_btn.pivot_offset = _nav_clan_btn.size * 0.5
		_nav_clan_btn.scale = Vector2.ONE * lerpf(1.0, 1.16, clan_weight)
	if is_instance_valid(_shop_btn):
		_shop_btn.pivot_offset = _shop_btn.size * 0.5
		_shop_btn.scale = Vector2.ONE * lerpf(1.0, 1.12, shop_weight)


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
	var cfg := ConfigFile.new()
	cfg.load(ThemeManager.SETTINGS_PATH)
	if not AnalyticsManager.has_consent_decision or not cfg.get_value("play", "menu_seen", GameState.first_launch_done):
		Engine.set_meta("first_menu_session", true)
		cfg.set_value("play", "menu_seen", true)
		cfg.save(ThemeManager.SETTINGS_PATH)
	var saved := BoardSaveManager.get_latest_run()
	_selected_mode = int(cfg.get_value("play", "mode", saved.get("mode", GameState.PlayMode.MODE_NORMAL_ENDLESS)))
	if not GameState.PlayMode.values().has(_selected_mode):
		_selected_mode = GameState.PlayMode.MODE_NORMAL_ENDLESS
	_selected_stage = clampi(int(cfg.get_value("play", "stage", saved.get("stage", 1))), 1, GameState.unlocked_stage)

	_backdrop_canvas = $BackdropCanvas
	_backdrop_canvas.draw.connect(_draw_mystic_backdrop)

	var dust := CPUParticles2D.new()
	dust.position = Vector2(360, 640)
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(360, 640)
	dust.amount = 6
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
	if not _preview:
		_page_entered()


func _page_entered() -> void:
	if not AnalyticsManager.has_consent_decision and DisplayServer.get_name() != "headless":
		_open_kvkk_consent_popup.call_deferred()
	elif Engine.has_meta("first_menu_session"):
		return
	elif not ThemeManager.has_chosen_appearance and DisplayServer.get_name() != "headless":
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


func _open_kvkk_consent_popup() -> void:
	if _active_overlay != null and is_instance_valid(_active_overlay):
		return
	var kv: Control = KvkkConsentModalScript.new()
	_active_overlay = kv
	kv.decided.connect(func(_granted: bool) -> void:
		_active_overlay = null
		_rebuild_menu.call_deferred()
	)
	add_child(kv)


func _open_theme_picker_popup() -> void:
	if _active_overlay != null and is_instance_valid(_active_overlay):
		return
	var tp: Control = ThemePickerModalScript.new()
	_active_overlay = tp
	tp.chosen.connect(func(_mode: String) -> void:
		_active_overlay = null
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


func _page_blocked() -> bool:
	return (is_instance_valid(_active_overlay) and _active_overlay.visible) or (is_instance_valid(_exit_modal) and _exit_modal.visible)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _paging():
		return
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
		if _exit_modal != null and is_instance_valid(_exit_modal):
			AudioManager.play_ui_click()
			_exit_modal.visible = not _exit_modal.visible


func _process(delta: float) -> void:
	if _dust_particles != null and is_instance_valid(_dust_particles):
		var want_dust: bool = not ThemeManager.reduced_motion
		if _dust_particles.emitting != want_dust:
			_backdrop_canvas.queue_redraw()
			_dust_particles.emitting = want_dust
			_dust_particles.visible = want_dust
	if ThemeManager.reduced_motion:
		return
	if _active_overlay != null and is_instance_valid(_active_overlay) and _active_overlay.visible:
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
	if _mosaic_strip != null and is_instance_valid(_mosaic_strip):
		_mosaic_strip.queue_redraw()


func _apply_tall_screen_balance() -> void:
	if not is_inside_tree():
		return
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
	if _exit_modal != null and is_instance_valid(_exit_modal):
		_exit_modal.queue_free()
		_exit_modal = null

	# 1) SADE ÜST BAR (Metalik kalıntı dilinde Altın + Pazar + Arkadaşlar + Ayarlar)
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	var coin_data: Dictionary = ThemeManager.make_coin_pill(GameState.coins, 22)
	var coin_p: PanelContainer = coin_data["panel"]
	var coin_l: Label = coin_data["label"]
	ThemeManager.apply_tabular_num(coin_l, 0 if ThemeManager.is_light_theme() else 3)
	coin_p.custom_minimum_size = Vector2(132, 58)
	top_bar.add_child(coin_p)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	var shop_btn := ThemeManager.make_button(ThemeManager.t("shop"), 19, "amber_solid", 10, "shop")
	shop_btn.custom_minimum_size = Vector2(132, 58)
	shop_btn.pressed.connect(_open_shop)
	_shop_btn = shop_btn
	top_bar.add_child(shop_btn)

	var friends_btn := ThemeManager.make_button("", 22, "stone", 10, "share")
	friends_btn.custom_minimum_size = Vector2(58, 58)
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

	var settings_btn := ThemeManager.make_button("", 22, "stone", 10, "settings")
	settings_btn.custom_minimum_size = Vector2(58, 58)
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

	# 2) BİRLEŞİK BAŞLIK + REKABETÇİ STATÜ KARTI (İlk saniyede: Rekor · Lig/Sıralama · Seri · VIP)
	var hero_vb := VBoxContainer.new()
	hero_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_vb.add_theme_constant_override("separation", 8)

	var hero_inner := VBoxContainer.new()
	hero_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero_inner.alignment = BoxContainer.ALIGNMENT_END
	hero_inner.add_theme_constant_override("separation", 10)

	var title_box := VBoxContainer.new()
	title_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 2)

	var title_lbl := ThemeManager.make_title("RelicGrid", 52, Color("#FFF0C2"), false)
	title_lbl.add_theme_color_override("font_outline_color", Color("#08131E"))
	title_lbl.add_theme_constant_override("outline_size", 6)
	title_box.add_child(title_lbl)

	if GameState.player_title != "":
		var sub_title := ThemeManager.make_label("✦ %s" % ThemeManager.localize(GameState.player_title), 15, Color("#5EEAD4"), false)
		sub_title.add_theme_color_override("font_outline_color", Color("#07101C"))
		sub_title.add_theme_constant_override("outline_size", 3)
		title_box.add_child(sub_title)
	hero_inner.add_child(title_box)

	# Kart içine gömülü rekabetçi statü şeridi: EN İYİ + LİG/SIRALAMA + SERİ + VIP
	var status_dock := PanelContainer.new()
	var sdsb := StyleBoxFlat.new()
	sdsb.bg_color = Color(0.04, 0.09, 0.14, 0.84)
	sdsb.border_color = Color(0.79, 0.64, 0.36, 0.58)
	sdsb.set_border_width_all(1)
	sdsb.border_width_top = 2
	sdsb.set_corner_radius_all(10)
	sdsb.content_margin_left = 12
	sdsb.content_margin_right = 12
	sdsb.content_margin_top = 8
	sdsb.content_margin_bottom = 8
	status_dock.add_theme_stylebox_override("panel", sdsb)

	var status_hb := HBoxContainer.new()
	status_hb.add_theme_constant_override("separation", 10)
	status_hb.alignment = BoxContainer.ALIGNMENT_CENTER

	# Rekor
	var best_val: int = maxi(GameState.best_normal_endless, GameState.best_special_endless)
	var best_hb := HBoxContainer.new()
	best_hb.add_theme_constant_override("separation", 5)
	best_hb.add_child(ThemeManager.make_icon("trophy", 19, Color("#F5C443")))
	var best_lbl := ThemeManager.make_label("%s: %d" % [ThemeManager.localize("EN İYİ"), best_val], 17, Color("#FFE799"), false)
	ThemeManager.apply_tabular_num(best_lbl, 3)
	best_hb.add_child(best_lbl)
	status_hb.add_child(best_hb)

	var div1 := ColorRect.new()
	div1.color = Color(1.0, 1.0, 1.0, 0.16)
	div1.custom_minimum_size = Vector2(1, 20)
	status_hb.add_child(div1)

	# Lig & Sıralama (ör: Altın · #4)
	var tier_idx: int = clampi(GameState.cohort_tier_index, 0, GameState.LEAGUE_TIERS.size() - 1)
	var tier_info: Dictionary = GameState.LEAGUE_TIERS[tier_idx]
	var league_rank: int = GameState.compute_player_rank_in_cohort(GameState.weekly_key, tier_idx, GameState.weekly_points)
	var tier_col: Color = tier_info.get("accent", Color("#F5C443"))
	var league_hb := HBoxContainer.new()
	league_hb.add_theme_constant_override("separation", 5)
	league_hb.add_child(ThemeManager.make_icon("medal", 18, tier_col))
	var league_lbl := ThemeManager.make_label("%s · #%d" % [ThemeManager.localize(str(tier_info["name"])), league_rank], 16, tier_col.lightened(0.22), false)
	ThemeManager.apply_tabular_num(league_lbl, 3)
	league_hb.add_child(league_lbl)
	status_hb.add_child(league_hb)

	var div2 := ColorRect.new()
	div2.color = Color(1.0, 1.0, 1.0, 0.16)
	div2.custom_minimum_size = Vector2(1, 20)
	status_hb.add_child(div2)

	# Seri alevi
	var streak_hb := HBoxContainer.new()
	streak_hb.add_theme_constant_override("separation", 4)
	streak_hb.add_child(ThemeManager.make_icon("flame", 18, Color("#FB923C") if GameState.daily_streak > 0 else Color("#64748B")))
	var st_lbl := ThemeManager.make_label("%d" % GameState.daily_streak, 16, Color("#FED7AA") if GameState.daily_streak > 0 else Color("#94A3B8"), false)
	ThemeManager.apply_tabular_num(st_lbl, 3)
	streak_hb.add_child(st_lbl)
	status_hb.add_child(streak_hb)

	if GameState.vip:
		var vip_pill := PanelContainer.new()
		var vsb := StyleBoxFlat.new()
		vsb.bg_color = Color("#4C1D95")
		vsb.border_color = Color("#FACC15")
		vsb.set_border_width_all(1)
		vsb.set_corner_radius_all(7)
		vsb.content_margin_left = 7
		vsb.content_margin_right = 7
		vsb.content_margin_top = 2
		vsb.content_margin_bottom = 2
		vip_pill.add_theme_stylebox_override("panel", vsb)
		var vip_tag := ThemeManager.make_label("★ VIP", 14, Color("#FDE047"), true)
		ThemeManager.apply_tabular_num(vip_tag, 2)
		vip_pill.add_child(vip_tag)
		status_hb.add_child(vip_pill)

	status_dock.add_child(status_hb)
	hero_inner.add_child(status_dock)
	hero_vb.add_child(RelicHall.make(RelicHall.Hall.SANCTUARY, 248, hero_inner))
	main_vbox.add_child(hero_vb)

	# 3) ANA AKSİYON (Rekabetçi Dereceli başlatma) + TEK ÇERÇEVELİ SEGMENT MOD SEÇİCİ
	var action_vb := VBoxContainer.new()
	action_vb.add_theme_constant_override("separation", 12)

	var play := ThemeManager.make_button("OYNA", 36, "emerald", 14, "play")
	play.custom_minimum_size = Vector2(0, 108)
	var play_sb := StyleBoxFlat.new()
	play_sb.bg_color = Color("#1A6B54")
	play_sb.border_color = Color("#2DD4BF")
	play_sb.border_width_left = 2
	play_sb.border_width_right = 2
	play_sb.border_width_top = 2
	play_sb.border_width_bottom = 5
	play_sb.set_corner_radius_all(12)
	play_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.36)
	play_sb.shadow_size = 6
	play_sb.shadow_offset = Vector2(0, 3)
	var play_hover := play_sb.duplicate() as StyleBoxFlat
	play_hover.bg_color = Color("#218065")
	var play_press := play_sb.duplicate() as StyleBoxFlat
	play_press.bg_color = Color("#145240")
	play_press.border_width_top = 4
	play_press.border_width_bottom = 2
	play.add_theme_stylebox_override("normal", play_sb)
	play.add_theme_stylebox_override("hover", play_hover)
	play.add_theme_stylebox_override("pressed", play_press)
	play.add_theme_stylebox_override("focus", play_sb)
	play.add_theme_color_override("font_color", Color("#FFF9E6"))
	play.add_theme_color_override("font_outline_color", Color("#061310"))
	play.add_theme_constant_override("outline_size", 5)
	play.pressed.connect(func() -> void:
		AudioManager.play_pickup()
		GameState.active_mode = _selected_mode as GameState.PlayMode
		if _selected_mode == GameState.PlayMode.CAMPAIGN:
			GameState.selected_stage = _selected_stage
			GameState.campaign_page = int((_selected_stage - 1) / 20)
		ThemeManager.change_scene_smooth("res://scenes/GameScene.tscn")
	)
	action_vb.add_child(play)

	# Tek çerçeve içinde segment kontrol: NORMAL | ÖZEL (başlatma ile mod seçimi karışmaz)
	var seg_shell := PanelContainer.new()
	var seg_sb := StyleBoxFlat.new()
	var is_lt: bool = ThemeManager.is_light_theme()
	seg_sb.bg_color = Color("#DDD5C5") if is_lt else Color("#0B1626")
	seg_sb.border_color = Color("#B5A48A") if is_lt else Color("#284363")
	seg_sb.set_border_width_all(2)
	seg_sb.set_corner_radius_all(10)
	seg_sb.content_margin_left = 4
	seg_sb.content_margin_right = 4
	seg_sb.content_margin_top = 4
	seg_sb.content_margin_bottom = 4
	seg_shell.add_theme_stylebox_override("panel", seg_sb)

	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 4)
	seg_shell.add_child(modes)
	action_vb.add_child(seg_shell)

	var options := {GameState.PlayMode.MODE_NORMAL_ENDLESS: "NORMAL", GameState.PlayMode.MODE_SPECIAL_ENDLESS: "ÖZEL"}
	for mode in options:
		var selected: bool = mode == _selected_mode
		var chip := ThemeManager.make_button(options[mode], 19, "stone", 8, "check" if selected else "")
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size = Vector2(0, 52)
		var csb := StyleBoxFlat.new()
		if selected:
			csb.bg_color = Color("#1F475E") if not is_lt else Color("#216354")
			csb.border_color = Color("#E8B94B")
			csb.border_width_left = 1
			csb.border_width_right = 1
			csb.border_width_top = 1
			csb.border_width_bottom = 3
			csb.set_corner_radius_all(7)
			chip.add_theme_color_override("font_color", Color("#FFF6D6"))
			chip.add_theme_color_override("font_outline_color", Color("#07101C"))
			chip.add_theme_constant_override("outline_size", 3)
		else:
			csb.bg_color = Color(0, 0, 0, 0)
			csb.set_border_width_all(0)
			csb.set_corner_radius_all(7)
			chip.add_theme_color_override("font_color", Color("#5B4E3F") if is_lt else Color("#8EA6C2"))
		chip.add_theme_stylebox_override("normal", csb)
		chip.add_theme_stylebox_override("hover", csb)
		chip.add_theme_stylebox_override("pressed", csb)
		chip.add_theme_stylebox_override("focus", csb)
		chip.pressed.connect(_select_mode.bind(mode))
		modes.add_child(chip)

	if _selected_mode == GameState.PlayMode.CAMPAIGN:
		play.text = ThemeManager.localize("OYNA") + " · " + ThemeManager.localize("Macera %d") % _selected_stage
	elif _selected_mode == GameState.PlayMode.DAILY_MOSAIC:
		play.text = ThemeManager.localize("OYNA") + " · " + ThemeManager.t("daily")
	else:
		var saved := BoardSaveManager.load_run(_selected_mode)
		var action := "LİG OYNA" if saved.is_empty() else "DEVAM ET"
		play.text = ThemeManager.localize(action) + " · " + ThemeManager.localize(options[_selected_mode])

	# 2'li temiz yan modlar: MACERA + GÜNLÜK (tek metalik dil)
	var sub_grid := GridContainer.new()
	sub_grid.columns = 2
	sub_grid.add_theme_constant_override("h_separation", 12)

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

	# 7 Günlük Mozaik: açık gün kısaltmaları (Pzt..Paz) + haftalık ödül eşik çubuğu
	var mosaic_card := _make_flat_card()
	mosaic_card.mouse_filter = Control.MOUSE_FILTER_STOP
	mosaic_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mosaic_card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed \
				and not ev.canceled and Rect2(Vector2.ZERO, mosaic_card.size).has_point(ev.position):
			AudioManager.play_ui_click()
			GameState.active_mode = GameState.PlayMode.DAILY_MOSAIC
			ThemeManager.change_scene_smooth("res://scenes/GameScene.tscn")
	)
	var mosaic_vb := VBoxContainer.new()
	mosaic_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mosaic_vb.add_theme_constant_override("separation", 6)
	var mosaic_head := HBoxContainer.new()
	mosaic_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mosaic_title := ThemeManager.make_label("HAFTALIK MOZAİK", 15, "gold_light")
	mosaic_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mosaic_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mosaic_head.add_child(mosaic_title)
	var week_done_cnt: int = 0
	for d_lit in GameState.mosaic_week_days:
		if bool(d_lit):
			week_done_cnt += 1
	var goal_txt: String = "%s %d/7" % [ThemeManager.localize("Haftalık hedef"), week_done_cnt]
	if GameState.daily_streak > 0:
		goal_txt += " · " + (ThemeManager.localize("%d gün seri") % GameState.daily_streak)
	var streak_lbl := ThemeManager.make_label(goal_txt, 14, "accent_secondary" if week_done_cnt >= 7 else "text_dim")
	ThemeManager.apply_tabular_num(streak_lbl, 0 if is_lt else 2)
	streak_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mosaic_head.add_child(streak_lbl)
	mosaic_vb.add_child(mosaic_head)

	# Haftalık ödül / eşik çubuğu
	var week_bar := ProgressBar.new()
	week_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	week_bar.min_value = 0.0
	week_bar.max_value = 7.0
	week_bar.value = float(week_done_cnt)
	week_bar.show_percentage = false
	week_bar.custom_minimum_size = Vector2(0, 8)
	var wb_bg := StyleBoxFlat.new()
	wb_bg.bg_color = Color("#C9BFA9") if is_lt else Color("#0B1624")
	wb_bg.set_corner_radius_all(4)
	var wb_fill := StyleBoxFlat.new()
	wb_fill.bg_color = Color("#2DD4BF") if week_done_cnt < 7 else Color("#F5C443")
	wb_fill.set_corner_radius_all(4)
	week_bar.add_theme_stylebox_override("background", wb_bg)
	week_bar.add_theme_stylebox_override("fill", wb_fill)
	mosaic_vb.add_child(week_bar)

	_mosaic_strip = Control.new()
	_mosaic_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mosaic_strip.custom_minimum_size = Vector2(0, 72)
	_mosaic_strip.draw.connect(_draw_weekly_mosaic_strip)
	mosaic_vb.add_child(_mosaic_strip)
	mosaic_card.add_child(mosaic_vb)
	action_vb.add_child(mosaic_card)
	main_vbox.add_child(action_vb)

	# Uzun ekranlarda dengeli nefes alanı
	var mid_spacer := Control.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_spacer.size_flags_stretch_ratio = 0.20
	main_vbox.add_child(mid_spacer)

	# 4) ALT GEZİNTİ ÇUBUĞU — Tek metalik/koyu dil + kırmızı ünlem alan sekmeye aktif odak parıltısı
	var nav_bar := HBoxContainer.new()
	nav_bar.add_theme_constant_override("separation", 8)

	var nav_quest := _make_nav_tab("quest", "stone", DailyQuests.get_claimable_count(), func() -> void:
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

	var nav_pass := _make_nav_tab("medal", "stone", BattlePass.get_claimable_count(), func() -> void:
		ThemeManager.change_scene_smooth("res://scenes/BattlePassScene.tscn")
	)
	nav_bar.add_child(nav_pass)

	var league_badge: Dictionary = GameState.get_league_badge_info()
	var nav_league := _make_nav_tab("trophy", "stone", int(league_badge.get("count", 0)), func() -> void:
		ThemeManager.change_scene_smooth("res://scenes/WeeklyCohort.tscn")
	, str(league_badge.get("text", "")))
	nav_bar.add_child(nav_league)

	var nav_clan := _make_nav_tab("star", "stone", GameState.get_claimable_clan_chest_count(), _open_clan)
	_nav_clan_btn = nav_clan.get_child(0) as Button
	nav_bar.add_child(nav_clan)

	var nav_ach := _make_nav_tab("flame", "stone", GameState.get_unclaimed_achievement_count(), func() -> void:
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
		var ad_bar := ThemeManager.make_button("REKLAM  ·  NO ADS", 16, "stone", 10, "noads")
		ad_bar.custom_minimum_size = Vector2(0, 48)
		ad_bar.pressed.connect(_open_shop)
		main_vbox.add_child(ad_bar)

	_build_exit_confirm_modal()


func _make_nav_tab(icon_name: String, _variant: String, badge_count: int, on_press: Callable, badge_text: String = "") -> Control:
	var names: Dictionary = {"quest": "GÖREV", "medal": "SEZON", "trophy": "LİG", "star": "KLAN", "flame": "BAŞARIM"}
	var has_alert: bool = badge_count > 0 or badge_text != ""
	var is_lt: bool = ThemeManager.is_light_theme()
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	var b := ThemeManager.make_button("", 28, "stone", 10, icon_name)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 70)

	# Tek metalik/koyu dil; kırmızı ünlem alan sekmeye altın-turkuaz aktif odak vurgusu
	var sb := StyleBoxFlat.new()
	sb.bg_color = (Color("#E4D8C4") if is_lt else Color("#15253B")) if has_alert else (Color("#DDD4C3") if is_lt else Color("#101D2E"))
	sb.border_color = Color("#E8B94B") if has_alert else (Color("#B4A48A") if is_lt else Color("#2A4260"))
	sb.border_width_left = 2 if has_alert else 1
	sb.border_width_right = 2 if has_alert else 1
	sb.border_width_top = 2 if has_alert else 1
	sb.border_width_bottom = 4 if has_alert else 3
	sb.set_corner_radius_all(10)
	if has_alert:
		sb.shadow_color = Color(0.91, 0.72, 0.29, 0.28)
		sb.shadow_size = 6
	var psb := sb.duplicate() as StyleBoxFlat
	psb.bg_color = sb.bg_color.darkened(0.10)
	psb.border_width_bottom = 2
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", psb)
	b.add_theme_stylebox_override("focus", sb)
	col.add_child(b)

	var lbl := ThemeManager.make_label(str(names.get(icon_name, "")), 17, Color("#FDE68A") if (has_alert and not is_lt) else "text_main", true)
	col.add_child(lbl)
	b.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		on_press.call()
	)
	if has_alert:
		b.add_child(_make_badge(badge_count, badge_text))
		if not ThemeManager.reduced_motion and DisplayServer.get_name() != "headless":
			b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
			var tw := b.create_tween().set_loops()
			tw.tween_property(b, "scale", Vector2(1.045, 1.045), 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(b, "scale", Vector2.ONE, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return col


func _make_mode_button(txt: String, icon_name: String, variant: String, on_press: Callable) -> Button:
	var b := ThemeManager.make_button(txt, 22, variant, 10, icon_name)
	b.custom_minimum_size = Vector2(0, 74)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ThemeManager.autofit_text(b, 22, 15)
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
	badge.add_child(ThemeManager.apply_tabular_num(ThemeManager.make_label(txt, 14, Color.WHITE, true), 2))
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left = -20
	badge.offset_top = -10
	return badge


## İnce metalik kenarlı düz kart (haftalık mozaik için).
func _make_flat_card() -> PanelContainer:
	var td: Dictionary = ThemeManager.get_theme_data()
	var is_lt: bool = ThemeManager.is_light_theme()
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = td["card_bg"] if is_lt else Color("#111E2F")
	sb.border_color = td["border_stone"] if is_lt else Color("#284160")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	return p


func _select_mode(mode: int) -> void:
	AudioManager.play_ui_click()
	_selected_mode = mode
	_rebuild_menu()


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


func _draw_mystic_backdrop() -> void:
	var td: Dictionary = ThemeManager.get_theme_data()
	var sz: Vector2 = _backdrop_canvas.size
	var is_lt: bool = ThemeManager.is_light_theme()
	_backdrop_canvas.draw_rect(Rect2(Vector2.ZERO, sz), td["bg_deep"], true)

	# Turnuva lobisi derinliği: düşük opaklıklı taktik ızgara + kesik çapraz çizgiler + kalıntı kenar ışığı
	var grid_col := Color(0.28, 0.22, 0.14, 0.055) if is_lt else Color(0.25, 0.72, 0.78, 0.055)
	var step := 48.0
	var x := step
	while x < sz.x:
		_backdrop_canvas.draw_line(Vector2(x, 0.0), Vector2(x, sz.y), grid_col, 1.0)
		x += step
	var y := step
	while y < sz.y:
		_backdrop_canvas.draw_line(Vector2(0.0, y), Vector2(sz.x, y), grid_col, 1.0)
		y += step

	# İnce kesik çapraz turnuva çizgileri
	var dash_col := Color(0.68, 0.50, 0.22, 0.07) if is_lt else Color(0.91, 0.72, 0.29, 0.065)
	_backdrop_canvas.draw_dashed_line(Vector2(0.0, sz.y * 0.24), Vector2(sz.x, sz.y * 0.06), dash_col, 1.5, 14.0)
	_backdrop_canvas.draw_dashed_line(Vector2(0.0, sz.y * 0.78), Vector2(sz.x, sz.y * 0.62), dash_col, 1.5, 14.0)

	# Üst ve kenar kalıntı ışığı (bekleme değil turnuva lobisi atmosferi)
	var rim_gold := Color(0.91, 0.72, 0.29, 0.10 if not is_lt else 0.08)
	var rim_teal := Color(0.18, 0.83, 0.75, 0.08 if not is_lt else 0.05)
	_backdrop_canvas.draw_circle(Vector2(sz.x * 0.5, -60.0), sz.x * 0.58, rim_teal)
	_backdrop_canvas.draw_rect(Rect2(0.0, 0.0, 3.0, sz.y), rim_gold, true)
	_backdrop_canvas.draw_rect(Rect2(sz.x - 3.0, 0.0, 3.0, sz.y), rim_gold, true)
	_backdrop_canvas.draw_rect(Rect2(0.0, 0.0, sz.x, 3.0), rim_teal, true)

	if ThemeManager.reduced_motion:
		return
	var center := Vector2(sz.x * 0.5, sz.y * 0.22)
	var wave: float = sin(_time_acc * 1.1) * 5.0
	_backdrop_canvas.draw_arc(center, 185.0 + wave, 0.0, TAU, 56, Color(0.91, 0.72, 0.29, 0.07), 1.6, true)
	_backdrop_canvas.draw_arc(center, 260.0 - wave, 0.0, TAU, 64, Color(0.18, 0.83, 0.75, 0.055), 1.2, true)


func _draw_weekly_mosaic_strip() -> void:
	var w: float = _mosaic_strip.size.x
	var gap: float = 8.0
	var tile_w: float = minf(52.0, (w - gap * 6.0) / 7.0)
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
			var rim: Color = Color("#2DD4BF") if i == today_idx else td["border_stone"]
			ClayArt.round_rect(_mosaic_strip, r, rim, 9.0)
			ClayArt.round_rect(_mosaic_strip, r.grow(-2.5 if i == today_idx else -1.5), td["card_dark"], 7.5)
			PieceLibrary.draw_rune_glyph(_mosaic_strip, r.get_center(), 8.5, i, Color(0.95, 0.93, 0.88, 0.22))

		if font != null:
			var day_col: Color = Color("#5EEAD4") if i == today_idx else (td["gold_light"] if lit else td["text_dim"])
			_mosaic_strip.draw_string(
				font,
				Vector2(x - 3.0, tile_w + 21.0),
				str((DAY_LETTERS if ThemeManager.lang == "tr" else DAY_LETTERS_EN)[i]),
				HORIZONTAL_ALIGNMENT_CENTER,
				tile_w + 6.0,
				14,
				day_col
			)


# --- Menü açılışı: günlük bedava güçlendiriciler, açılan kalıcı ödüller, başlangıç paketi ---

func _show_menu_extras() -> void:
	if Engine.has_meta("first_menu_session"):
		return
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
	m.primary_text = BillingManager.get_formatted_price(BillingManager.SKU_STARTER_PACK, ThemeManager.localize("SATIN AL"))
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
