extends Control
## Oyun Sahnesi: Camera2D sarsıntı desteği, ayrı Kombo/Durum bildirim alanları,
## canlı Combo Grace HUD, All-Clear & Yeni Rekor, 4'lü Güçlendirici barı (Çekiç/Döndür/Yenile/Bomba),
## 1500 puan / 3+ hat ödül döngüsü, otomatik kayıt/devam, Revive ve Duraklatma/Titreşim kontrolleri.

const ShopScenePacked := preload("res://scenes/ShopScene.tscn")
const SafeAreaScript := preload("res://scripts/SafeArea.gd")
const InviteCardModalScript := preload("res://scripts/InviteCardModal.gd")
const DAY_LETTERS: Array = ["P", "S", "Ç", "P", "C", "C", "P"]
const DAY_LETTERS_EN: Array = ["M", "T", "W", "T", "F", "S", "S"] # Türkçe dışındaki dillerde haftanın günleri
const HYPE_WORDS: Array = ["HARİKA!", "MÜKEMMEL!", "EFSANE!", "DURDURULAMAZ!"]
const SNAPSHOT_VERSION: int = 2

var level_config: Dictionary = {}
var current_score: int = 0
var displayed_score: float = 0.0
var broken_obstacles: int = 0
var moves_used: int = 0  # Macera/Günlük yıldızları hamle sayısına göre (level_config.star_moves)
var _extra_moves: int = 0  # Hamle sınırlı bölümde ödüllü reklamla alınan ek hamle
var target_score: int = 0
var target_obstacles: int = 0
## Grup 12b hedefleri: satır/sütun temizleme ve mücevher toplama (0 = bu bölümde yok)
var target_lines: int = 0
var target_gems: int = 0
var lines_done: int = 0
var gems_collected: int = 0
## Özel Sonsuz'da kaldığın yerden devam ederken aynı tahta şekli (-1: yeni oyun, rastgele)
var _resume_arch: int = -1
var session_ended: bool = false
var is_paused: bool = false

var _revive_used: bool = false
## Oyun sonu ekranında ödüllü teklif (devam et / 2x altın) gösterildi mi, alındı mı?
var _offer_shown: bool = false
## Bu oyun günlük görevde 'oyun bitir' olarak sayıldı mı (revive sonrası tekrar sayılmasın)
var _quest_game_counted: bool = false
var _offer_taken: bool = false
# Revive öncesi Game Over'da ödülü verilmiş skor (aynı puanlar iki kez ödüllendirilmesin)
var _rewarded_score: int = 0
var _paid_coins_this_run: int = 0
var _paid_lp_this_run: int = 0
var _next_booster_score: int = 1500
var _free_boosters_given: int = 0
## Oyun içi bedava güçlendirici: 2.500, 6.000, 10.500 puanda (aralık her seferinde 1.000 büyür), oyun başına en fazla 3.
## Eskiden her 1.500 puanda bir veriliyordu: uzun oyunda düzinelerce, güçlendirici satın almanın anlamı kalmıyordu.
const FREE_BOOSTER_FIRST: int = 3000
const FREE_BOOSTER_GAP: int = 3500
const FREE_BOOSTER_GAP_GROWTH: int = 1000
const FREE_BOOSTERS_PER_GAME: int = 1
var _triple_line_booster_given: bool = false
var _run_initial_best: int = 0
var _new_best_announced: bool = false
var _record_zone_active: bool = false
var _record_banner: PanelContainer
var _record_banner_lbl: Label
var _tutorial_banner: PanelContainer
var _tutorial_title_lbl: Label
var _tutorial_tip_lbl: Label
## Adımlı öğretici: -1 = yok/bitti
var _tut_steps: Array = []
var _tut_step: int = -1
var _tut_hand: Control = null
var _tut_hand_tween: Tween = null
var _endless_hand_overlay: Control
var _endless_hand_tween: Tween

var grid_board: GridBoard
var piece_tray: PieceTray

# Üst Bar ve HUD
var _bg_rect: ColorRect
var _best_panel: PanelContainer = null
var _score_pill_tween: Tween = null
var _combo_tilt_sign: float = 1.0
var _score_holder: Control
var _combo_pause_announced: bool = false
var _combo_tip_shown: bool = false
var _fever_tip_shown: bool = false
var _title_lbl: Label
var _score_val_lbl: Label
var _goal_pill: HBoxContainer
var _best_val_lbl: Label
var _goal_info_lbl: Label
var _moves_lbl: Label  # Hamle sınırlı Macera: "Kalan hamle N" (5 ve altı kırmızı)
var _progress_bar_canvas: Control

# Canlı Combo Grace HUD + Ayrı Popup Alanları (Ezilme Bug Fix)
var _combo_grace_row: HBoxContainer
var _combo_hud_label: Label
var _combo_grace_bar: ProgressBar
var _fever_row: HBoxContainer
var _fever_lbl: Label
var _fever_bar: ProgressBar
var _combo_label: Label
var _status_label: Label
var _combo_tween: Tween = null
var _status_tween: Tween = null
## Durum bildirimleri üst üste binmesin: biri ekrandayken gelenler sıraya girer.
const STATUS_MIN_SHOW: float = 0.9
const STATUS_QUEUE_MAX: int = 2
var _status_queue: Array = []
var _status_shown_at: float = -100.0

# Joker (Güçlendirici) Butonları (_joker_toggle_btn test sözleşmesi için null tutulur)
var _joker_toggle_btn: Button
var _quick_booster_btns: Dictionary = {}
var _quick_booster_lbls: Array[Label] = []
var _ambient_motes: CPUParticles2D = null

# Modal Katmanı
var _modal_backdrop: ColorRect
var _modal_box: VBoxContainer
var _modal_pulse: float = 0.0
var _modal_mosaic_strip: Control = null


func _ready() -> void:
	_ensure_camera2d()
	_apply_safe_area_margins()
	get_viewport().size_changed.connect(_apply_safe_area_margins)
	_build_layout()
	GameState.state_updated.connect(_sync_economy_ui)
	DailyQuests.quest_completed.connect(_on_quest_completed)
	ThemeManager.theme_changed.connect(_on_theme_changed)

	if not _try_resume_saved_run():
		_start_configured_level(true)
	# İlk açılış bayrağı oyuncu ilk bölüme gerçekten GİRDİKTEN sonra kaydedilir.
	if not GameState.first_launch_done:
		GameState.first_launch_done = true
		GameState.save_game()


func _apply_safe_area_margins() -> void:
	var margin: MarginContainer = get_node_or_null("SafeMargin")
	if margin == null:
		return
	# Uzun ekranlarda (ör. 20:9) üst/alt boşluğu ve eleman aralığını dengele
	var vp_sz: Vector2 = get_viewport_rect().size
	var extra_h: float = maxf(0.0, vp_sz.y - 1280.0)
	var pad_add: int = 0
	if extra_h > 40.0:
		pad_add = int(round(minf(extra_h * 0.14, 48.0)))
		var root_vbox: VBoxContainer = get_node_or_null("SafeMargin/RootVBox")
		if root_vbox != null:
			root_vbox.add_theme_constant_override("separation", 6 + int(round(minf(extra_h * 0.04, 14.0))))
	# Yatayda geniş ekran (tablet 4:3): oyun sütunu ortada, makul genişlikte kalsın
	var side: int = 18
	if vp_sz.x > 760.0:
		side = 18 + int(round((vp_sz.x - 760.0) * 0.5))
	SafeAreaScript.apply(margin, side, 16 + pad_add, side, 12 + pad_add)


func _ensure_camera2d() -> void:
	var cam := Camera2D.new()
	cam.name = "GameCamera2D"
	# Sol üst köşeye sabitle: farklı ekran oranlarında (uzun telefonlar, tablet)
	# arayüz kaymasın ve dokunma koordinatları çizimle aynı kalsın.
	# Sarsıntı efekti sadece cam.offset ile çalışır.
	cam.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	cam.position = Vector2.ZERO
	cam.enabled = true
	add_child(cam)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not session_ended and grid_board != null and piece_tray != null:
			save_current_progress()
			BoardSaveManager._save_now()
		AdManager.note_session_interrupted()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Reklam/hediye penceresi açıksa geri tuşunu o pencere kendisi işler
		if AdManager.is_showing():
			return
		# Açık mağaza katmanı varsa önce onu kapat
		for ch in get_children():
			if ch.has_signal("shop_closed"):
				ch.emit_signal("shop_closed")
				ch.queue_free()
				return
		if not session_ended:
			toggle_pause()


func _exit_tree() -> void:
	JuicyEffectsManager.clear_active_fx()


func _process(delta: float) -> void:
	_modal_pulse += delta
	if _is_actively_playing():
		AdManager.add_play_time(delta)
	if absf(displayed_score - float(current_score)) > 0.4:
		displayed_score = lerpf(displayed_score, float(current_score), 1.0 if ThemeManager.reduced_motion else 1.0 - exp(-delta * 12.0))
		if absf(displayed_score - float(current_score)) < 1.0:
			displayed_score = float(current_score)
		_score_val_lbl.text = str(int(round(displayed_score)))
		if _score_holder != null:
			_score_holder.queue_redraw()
	if _ambient_motes != null and is_instance_valid(_ambient_motes):
		var want_motes: bool = not ThemeManager.reduced_motion
		_biome_bg.visible = want_motes
		if _ambient_motes.emitting != want_motes:
			_ambient_motes.emitting = want_motes
			_ambient_motes.visible = want_motes
	if _modal_mosaic_strip != null and is_instance_valid(_modal_mosaic_strip) and not JuicyEffectsManager.reduced_motion():
		_modal_mosaic_strip.queue_redraw()


var _biome_bg: Control = null


func _on_theme_changed(_tid: String) -> void:
	var is_lt: bool = ThemeManager.is_light_theme()
	if _bg_rect != null:
		_bg_rect.color = ThemeManager.get_color("bg_deep")
	if _biome_bg != null and is_instance_valid(_biome_bg):
		_biome_bg.queue_redraw()
	if _progress_bar_canvas != null:
		_progress_bar_canvas.queue_redraw()
	if is_instance_valid(_best_panel):
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color("#EDE2CE") if is_lt else Color("#14263D")
		bsb.border_color = Color("#C49D5A") if is_lt else Color("#D9A63B")
		bsb.set_border_width_all(2)
		bsb.set_corner_radius_all(18)
		bsb.content_margin_left = 12
		bsb.content_margin_right = 14
		bsb.content_margin_top = 7
		bsb.content_margin_bottom = 7
		_best_panel.add_theme_stylebox_override("panel", bsb)
	if is_instance_valid(_best_val_lbl):
		_best_val_lbl.add_theme_color_override("font_color", Color("#3B281B") if is_lt else Color("#FFE699"))
	if is_instance_valid(_score_val_lbl):
		_score_val_lbl.add_theme_color_override("font_color", Color("#2B1C12") if is_lt else Color("#FFFDF4"))
		_score_val_lbl.add_theme_color_override("font_outline_color", Color("#FFF8EB") if is_lt else Color("#0A1626"))
		_score_val_lbl.add_theme_constant_override("outline_size", 5 if is_lt else 7)
	for qlbl in _quick_booster_lbls:
		if is_instance_valid(qlbl):
			qlbl.add_theme_color_override("font_color", Color("#3D2B1E") if is_lt else Color("#E6EFFA"))
			qlbl.add_theme_color_override("font_outline_color", Color("#FAF4E8") if is_lt else Color("#08111E"))
			qlbl.add_theme_constant_override("outline_size", 3)


func _draw_biome_atmosphere() -> void:
	if _biome_bg == null or not is_instance_valid(_biome_bg):
		return
	var sz: Vector2 = _biome_bg.size
	if sz.x < 10.0 or sz.y < 10.0:
		return
	# 10 biyom (LevelGenerator.BIOME_NAMES sırasıyla birebir eşli)
	const BIOME_TINTS: Array = [
		Color("#2FA87A"), # 0 Zümrüt
		Color("#E59A38"), # 1 Kehribar
		Color("#4FA8E8"), # 2 Buzul
		Color("#3AB5B0"), # 3 Koridor
		Color("#9B6BF2"), # 4 Ametist
		Color("#D95B66"), # 5 Yakut
		Color("#5E83E8"), # 6 Safir
		Color("#94A3B8"), # 7 Obsidyen
		Color("#C98A42"), # 8 Dikilitaş
		Color("#F2C94C")  # 9 Ebedi
	]
	var accent: Color = ThemeManager.get_color("accent_secondary")
	var bi: int = 0
	if GameState.active_mode == GameState.PlayMode.CAMPAIGN:
		bi = clampi(int((maxi(1, GameState.selected_stage) - 1) / 20), 0, BIOME_TINTS.size() - 1)
		accent = BIOME_TINTS[bi]
	elif GameState.active_mode == GameState.PlayMode.MODE_SPECIAL_ENDLESS:
		bi = 4 # Ametist
	elif GameState.active_mode == GameState.PlayMode.DAILY_MOSAIC:
		bi = 6 # Safir
	var is_light: bool = ThemeManager.is_light_theme()
	var glow_a: float = 0.08 if is_light else 0.11
	# Yumuşak üst atmosfer halesi
	var top_c := Vector2(sz.x * 0.5, sz.y * 0.12)
	_biome_bg.draw_circle(top_c, sz.x * 0.62, Color(accent.r, accent.g, accent.b, glow_a * 0.55))
	_biome_bg.draw_circle(top_c, sz.x * 0.36, Color(accent.r, accent.g, accent.b, glow_a))
	# 10 biyoma özgü ince alt ufuk silueti (oyun tahtasını boğmadan atmosfer ayrımı verir)
	var sil_a: float = 0.055 if is_light else 0.08
	var sil_col := Color(accent.r, accent.g, accent.b, sil_a)
	var base_y: float = sz.y
	var hills: PackedVector2Array
	match bi:
		0: # Zümrüt — yumuşak tepeler + tapınak basamağı
			hills = PackedVector2Array([
				Vector2(0.0, base_y), Vector2(0.0, base_y - 110.0),
				Vector2(sz.x * 0.22, base_y - 165.0), Vector2(sz.x * 0.42, base_y - 130.0),
				Vector2(sz.x * 0.44, base_y - 162.0), Vector2(sz.x * 0.56, base_y - 162.0),
				Vector2(sz.x * 0.58, base_y - 130.0), Vector2(sz.x * 0.80, base_y - 170.0),
				Vector2(sz.x, base_y - 115.0), Vector2(sz.x, base_y)
			])
		1: # Kehribar — üçlü piramit silueti
			hills = PackedVector2Array([
				Vector2(0.0, base_y), Vector2(0.0, base_y - 95.0),
				Vector2(sz.x * 0.20, base_y - 185.0), Vector2(sz.x * 0.38, base_y - 105.0),
				Vector2(sz.x * 0.55, base_y - 210.0), Vector2(sz.x * 0.74, base_y - 105.0),
				Vector2(sz.x * 0.88, base_y - 165.0), Vector2(sz.x, base_y - 110.0), Vector2(sz.x, base_y)
			])
		2: # Buzul — keskin kristal dağ dişleri
			hills = PackedVector2Array([
				Vector2(0.0, base_y), Vector2(0.0, base_y - 130.0),
				Vector2(sz.x * 0.14, base_y - 205.0), Vector2(sz.x * 0.28, base_y - 135.0),
				Vector2(sz.x * 0.46, base_y - 220.0), Vector2(sz.x * 0.62, base_y - 140.0),
				Vector2(sz.x * 0.78, base_y - 198.0), Vector2(sz.x * 0.92, base_y - 130.0),
				Vector2(sz.x, base_y - 155.0), Vector2(sz.x, base_y)
			])
		3: # Koridor — düz tepeli tapınak koridor kemerleri
			hills = PackedVector2Array([
				Vector2(0.0, base_y), Vector2(0.0, base_y - 175.0),
				Vector2(sz.x * 0.24, base_y - 175.0), Vector2(sz.x * 0.30, base_y - 110.0),
				Vector2(sz.x * 0.42, base_y - 110.0), Vector2(sz.x * 0.48, base_y - 160.0),
				Vector2(sz.x * 0.68, base_y - 160.0), Vector2(sz.x * 0.74, base_y - 115.0),
				Vector2(sz.x * 0.84, base_y - 185.0), Vector2(sz.x, base_y - 185.0), Vector2(sz.x, base_y)
			])
		4: # Ametist — antik kubbeler + üst yıldız halkası
			_biome_bg.draw_arc(top_c, sz.x * 0.46, 0.0, TAU, 48, Color(accent.r, accent.g, accent.b, glow_a * 0.9), 2.0, true)
			hills = PackedVector2Array([
				Vector2(0.0, base_y), Vector2(0.0, base_y - 115.0),
				Vector2(sz.x * 0.18, base_y - 155.0), Vector2(sz.x * 0.36, base_y - 120.0),
				Vector2(sz.x * 0.50, base_y - 190.0), Vector2(sz.x * 0.64, base_y - 120.0),
				Vector2(sz.x * 0.82, base_y - 155.0), Vector2(sz.x, base_y - 115.0), Vector2(sz.x, base_y)
			])
		5: # Yakut — iki omuzlu yakut krater konisi
			hills = PackedVector2Array([
				Vector2(0.0, base_y), Vector2(0.0, base_y - 115.0),
				Vector2(sz.x * 0.28, base_y - 198.0), Vector2(sz.x * 0.42, base_y - 198.0),
				Vector2(sz.x * 0.50, base_y - 155.0), Vector2(sz.x * 0.58, base_y - 198.0),
				Vector2(sz.x * 0.72, base_y - 198.0), Vector2(sz.x, base_y - 115.0), Vector2(sz.x, base_y)
			])
		6: # Safir — çift yörünge halkası + gözlemevi ufku
			_biome_bg.draw_arc(top_c, sz.x * 0.30, 0.0, TAU, 40, Color(accent.r, accent.g, accent.b, glow_a), 2.0, true)
			_biome_bg.draw_arc(top_c, sz.x * 0.54, 0.0, TAU, 48, Color(accent.r, accent.g, accent.b, glow_a * 0.65), 1.5, true)
			hills = PackedVector2Array([
				Vector2(0.0, base_y), Vector2(0.0, base_y - 105.0),
				Vector2(sz.x * 0.32, base_y - 150.0), Vector2(sz.x * 0.50, base_y - 175.0),
				Vector2(sz.x * 0.68, base_y - 150.0), Vector2(sz.x, base_y - 105.0), Vector2(sz.x, base_y)
			])
		7: # Obsidyen — keskin bazalt kuleleri
			hills = PackedVector2Array([
				Vector2(0.0, base_y), Vector2(0.0, base_y - 125.0),
				Vector2(sz.x * 0.16, base_y - 192.0), Vector2(sz.x * 0.24, base_y - 192.0),
				Vector2(sz.x * 0.30, base_y - 122.0), Vector2(sz.x * 0.46, base_y - 208.0),
				Vector2(sz.x * 0.54, base_y - 208.0), Vector2(sz.x * 0.70, base_y - 122.0),
				Vector2(sz.x * 0.80, base_y - 184.0), Vector2(sz.x, base_y - 122.0), Vector2(sz.x, base_y)
			])
		8: # Dikilitaş — ikiz dikilitaş ve sütun dizisi
			hills = PackedVector2Array([
				Vector2(0.0, base_y), Vector2(0.0, base_y - 120.0),
				Vector2(sz.x * 0.12, base_y - 120.0), Vector2(sz.x * 0.14, base_y - 195.0),
				Vector2(sz.x * 0.22, base_y - 195.0), Vector2(sz.x * 0.24, base_y - 120.0),
				Vector2(sz.x * 0.76, base_y - 120.0), Vector2(sz.x * 0.78, base_y - 195.0),
				Vector2(sz.x * 0.86, base_y - 195.0), Vector2(sz.x * 0.88, base_y - 120.0),
				Vector2(sz.x, base_y - 120.0), Vector2(sz.x, base_y)
			])
		_: # Ebedi — taçlı simetrik zirve + kutsal hale
			_biome_bg.draw_arc(top_c, sz.x * 0.40, 0.0, TAU, 48, Color(accent.r, accent.g, accent.b, glow_a * 1.1), 2.5, true)
			hills = PackedVector2Array([
				Vector2(0.0, base_y), Vector2(0.0, base_y - 125.0),
				Vector2(sz.x * 0.20, base_y - 175.0), Vector2(sz.x * 0.36, base_y - 145.0),
				Vector2(sz.x * 0.50, base_y - 215.0), Vector2(sz.x * 0.64, base_y - 145.0),
				Vector2(sz.x * 0.80, base_y - 175.0), Vector2(sz.x, base_y - 125.0), Vector2(sz.x, base_y)
			])
	_biome_bg.draw_colored_polygon(hills, sil_col)
	# Biyoma özgü düşük opaklıklı ortam moteleri / yıldız parıltıları (sıfır ek kare maliyeti)
	var mote_a: float = 0.14 if is_light else 0.18
	for mi in range(8):
		var seed_f: float = float(bi * 17 + mi * 31 + 7)
		var mx: float = fmod(absf(sin(seed_f * 12.9898) * 43758.5453), 1.0) * sz.x
		var my: float = (0.04 + fmod(absf(sin(seed_f * 78.233) * 19341.123), 0.24)) * sz.y
		var mr: float = 2.0 + float(mi % 3) * 1.4
		_biome_bg.draw_circle(Vector2(mx, my), mr * 2.2, Color(accent.r, accent.g, accent.b, mote_a * 0.35))
		_biome_bg.draw_circle(Vector2(mx, my), mr, Color(accent.r, accent.g, accent.b, mote_a))


func _build_layout() -> void:
	_bg_rect = ColorRect.new()
	_bg_rect.color = ThemeManager.get_color("bg_deep")
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)
	move_child(_bg_rect, 0)

	_biome_bg = Control.new()
	_biome_bg.modulate.a = 0.24
	_biome_bg.name = "BiomeAtmosphere"
	_biome_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_biome_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_biome_bg.draw.connect(_draw_biome_atmosphere)
	_biome_bg.resized.connect(_biome_bg.queue_redraw)
	add_child(_biome_bg)
	move_child(_biome_bg, 1)

	# Huzurlu ortam: çok yavaş süzülen düşük opaklıklı ışık tozları (Az Hareket modunda kapalı)
	if DisplayServer.get_name() != "headless":
		var motes := CPUParticles2D.new()
		motes.position = Vector2(360, 640)
		motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		motes.emission_rect_extents = Vector2(360, 640)
		motes.amount = 4
		motes.lifetime = 7.5
		motes.gravity = Vector2(0, -7)
		motes.initial_velocity_min = 2.0
		motes.initial_velocity_max = 8.0
		motes.scale_amount_min = 2.0
		motes.scale_amount_max = 4.2
		motes.color = Color(0.99, 0.92, 0.70, 0.13)
		motes.emitting = not ThemeManager.reduced_motion
		motes.visible = not ThemeManager.reduced_motion
		_ambient_motes = motes
		add_child(motes)
		move_child(motes, 2)

	var root_vbox: VBoxContainer = $SafeMargin/RootVBox
	root_vbox.add_theme_constant_override("separation", 10)

	# =========================================================================
	# 1) HUZURLU ÜST HUD — gözü yormayan şeffaf rozetler, yüzen sade skor
	# =========================================================================
	var hud_zone := VBoxContainer.new()
	hud_zone.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud_zone.size_flags_stretch_ratio = 0.19
	hud_zone.alignment = BoxContainer.ALIGNMENT_CENTER
	hud_zone.add_theme_constant_override("separation", 4)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)

	# Sol üst: Altın kenarlı okunaklı En Yüksek Skor rozeti
	_joker_toggle_btn = null
	var best_panel := PanelContainer.new()
	best_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bsb := StyleBoxFlat.new()
	var is_lt: bool = ThemeManager.is_light_theme()
	bsb.bg_color = Color("#EDE2CE") if is_lt else Color("#14263D")
	bsb.border_color = Color("#C49D5A") if is_lt else Color("#D9A63B")
	bsb.set_border_width_all(2)
	bsb.set_corner_radius_all(18)
	bsb.content_margin_left = 12
	bsb.content_margin_right = 14
	bsb.content_margin_top = 7
	bsb.content_margin_bottom = 7
	bsb.anti_aliasing = true
	best_panel.add_theme_stylebox_override("panel", bsb)
	var best_pill := HBoxContainer.new()
	best_pill.add_theme_constant_override("separation", 6)
	var best_ic_col: Color = Color("#D97706") if is_lt else Color("#FCD34D")
	var best_txt_col: Color = Color("#3B281B") if is_lt else Color("#FFE699")
	best_pill.add_child(ThemeManager.make_icon("trophy", 22, best_ic_col))
	_best_val_lbl = ThemeManager.make_label("0", 21, best_txt_col)
	_best_val_lbl.add_theme_color_override("font_color", best_txt_col)
	best_pill.add_child(_best_val_lbl)
	best_panel.add_child(best_pill)
	_best_panel = best_panel
	top_bar.add_child(best_panel)

	# Orta üst: Macera/Günlük modlarda sade başlık + hedef/engel özeti (Sonsuz'da boş/temiz)
	_goal_pill = HBoxContainer.new()
	_goal_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_goal_pill.alignment = BoxContainer.ALIGNMENT_CENTER
	_goal_pill.add_theme_constant_override("separation", 8)
	_title_lbl = ThemeManager.make_label("", 22, "text_dim", true)
	_goal_pill.add_child(_title_lbl)

	# Rekor Bölgesi rozeti: top_bar ortasında yer alır -> tahtayı 0 px kaydırır, Fever/Kombo ile asla çakışmaz
	_record_banner = PanelContainer.new()
	_record_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_record_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_record_banner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rb_sb := StyleBoxFlat.new()
	rb_sb.bg_color = Color(0.21, 0.14, 0.03, 0.94)
	rb_sb.border_color = Color("#F59E0B")
	rb_sb.set_border_width_all(2)
	rb_sb.set_corner_radius_all(14)
	rb_sb.content_margin_left = 10
	rb_sb.content_margin_right = 10
	rb_sb.content_margin_top = 4
	rb_sb.content_margin_bottom = 4
	_record_banner.add_theme_stylebox_override("panel", rb_sb)
	var rb_hb := HBoxContainer.new()
	rb_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rb_hb.add_theme_constant_override("separation", 6)
	var rb_ic := ThemeManager.make_icon("flame", 18, Color("#FCD34D"))
	rb_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rb_hb.add_child(rb_ic)
	_record_banner_lbl = ThemeManager.make_label("", 15, Color("#FEF08A"))
	_record_banner_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_record_banner_lbl.clip_text = true
	_record_banner_lbl.custom_minimum_size = Vector2(0, 22)
	rb_hb.add_child(_record_banner_lbl)
	_record_banner.add_child(rb_hb)
	_record_banner.visible = false
	_goal_pill.add_child(_record_banner)
	hud_zone.add_child(_goal_pill)

	# Sağ üst: Sakin, yumuşak Ayarlar (Dişli SVG) butonu
	var settings_btn := ThemeManager.make_button("", 22, "stone", 24, "pause")
	settings_btn.custom_minimum_size = Vector2(96, 96)
	settings_btn.modulate.a = 0.86
	settings_btn.pressed.connect(toggle_pause)
	top_bar.add_child(settings_btn)
	hud_zone.add_child(top_bar)

	# Orta: Yüzen, keskin konturlu anlık skor (açık ve koyu temada yüksek kontrast)
	var score_holder := Control.new()
	score_holder.custom_minimum_size = Vector2(0, 74)
	var score_col: Color = Color("#2B1C12") if is_lt else Color("#FFFDF4")
	_score_val_lbl = ThemeManager.make_title("0", 62, score_col, true)
	_score_val_lbl.add_theme_color_override("font_color", score_col)
	_score_val_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_score_val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var soft_shadow: Color = Color(0.24, 0.18, 0.14, 0.25) if is_lt else Color(0.0, 0.0, 0.0, 0.55)
	_score_val_lbl.add_theme_color_override("font_shadow_color", soft_shadow)
	_score_val_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_score_val_lbl.add_theme_color_override("font_outline_color", Color("#FFF8EB") if is_lt else Color("#0A1626"))
	_score_val_lbl.add_theme_constant_override("outline_size", 5 if is_lt else 7)
	score_holder.add_child(_score_val_lbl)
	score_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(score_holder)
	top_bar.move_child(score_holder, 1)
	best_panel.custom_minimum_size.x = 96
	best_panel.resized.connect(func() -> void:
		settings_btn.custom_minimum_size.x = best_panel.size.x
	)
	_goal_pill.visible = false
	_score_holder = score_holder

	# Hedef satırı (Macera/Günlük): eskiden üst çubukta 17 punto açık yeşil yazıydı, telefonda okunmuyordu.
	_goal_info_lbl = ThemeManager.make_label("", 21, "text_main", true)
	_goal_info_lbl.visible = false
	# Uzun hedef satırı (satır + mücevher + yıldız) ekranı genişletmesin: sarılır.
	_goal_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal_info_lbl.custom_minimum_size = Vector2(0, 0)
	var objectives := HBoxContainer.new()
	objectives.add_theme_constant_override("separation", 16)
	hud_zone.add_child(objectives)
	_goal_info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	objectives.add_child(_goal_info_lbl)
	# Kalan hamle ayrı, iri satırda (hedef satırına sıkıştırılmaz).
	_moves_lbl = ThemeManager.make_title("", 22, "text_main", true)
	_moves_lbl.visible = false
	objectives.add_child(_moves_lbl)

	# Hedef ilerleme çubuğu (Grup 14: 6 -> 8 px, telefonda daha okunur)
	_progress_bar_canvas = Control.new()
	_progress_bar_canvas.custom_minimum_size = Vector2(0, 8)
	_progress_bar_canvas.draw.connect(_draw_goal_progress_bar)
	hud_zone.add_child(_progress_bar_canvas)

	# Canlı Combo Grace + FEVER tek kompakt satırda: tahta asla kaymaz ve ~28 px dikey alan kazanılır
	var combo_fever_strip := HBoxContainer.new()
	combo_fever_strip.add_theme_constant_override("separation", 12)
	combo_fever_strip.custom_minimum_size = Vector2(0, 22)

	_combo_grace_row = HBoxContainer.new()
	_combo_grace_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_combo_grace_row.size_flags_stretch_ratio = 1.35
	_combo_grace_row.add_theme_constant_override("separation", 6)
	# Grup 14: satır gizlenmez, saydamlaşır: yeri hep ayrılı kalır, kombo/fever gelince tahta kaymaz
	_combo_grace_row.modulate.a = 0.0

	_combo_hud_label = ThemeManager.make_title("", 20, "text_main", false)
	_combo_grace_row.add_child(_combo_hud_label)

	_combo_grace_bar = ProgressBar.new()
	_combo_grace_bar.min_value = 0.0
	_combo_grace_bar.max_value = 2.0
	_combo_grace_bar.value = 2.0
	_combo_grace_bar.show_percentage = false
	_combo_grace_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_combo_grace_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_combo_grace_bar.custom_minimum_size = Vector2(44, 8)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = ThemeManager.get_color("card_dark")
	bg_sb.set_corner_radius_all(4)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("#F59E0B")
	fill_sb.set_corner_radius_all(4)
	_combo_grace_bar.add_theme_stylebox_override("background", bg_sb)
	_combo_grace_bar.add_theme_stylebox_override("fill", fill_sb)
	_combo_grace_row.add_child(_combo_grace_bar)
	combo_fever_strip.add_child(_combo_grace_row)

	# FEVER / ATEŞ MODU Enerji Çubuğu (sağ yarıda, dolunca 5 hamle 2x puan + zincirleme blok patlatma!)
	_fever_row = HBoxContainer.new()
	_fever_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fever_row.size_flags_stretch_ratio = 1.0
	_fever_row.add_theme_constant_override("separation", 6)
	_fever_row.hide()
	_fever_lbl = ThemeManager.make_label("FEVER", 18, "text_main")
	_fever_row.add_child(_fever_lbl)
	_fever_bar = ProgressBar.new()
	_fever_bar.min_value = 0.0
	_fever_bar.max_value = 1.0
	_fever_bar.value = 0.0
	_fever_bar.show_percentage = false
	_fever_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fever_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fever_bar.custom_minimum_size = Vector2(44, 8)
	var f_bg := StyleBoxFlat.new()
	f_bg.bg_color = ThemeManager.get_color("card_dark")
	f_bg.set_corner_radius_all(4)
	var f_fill := StyleBoxFlat.new()
	f_fill.bg_color = Color("#F97316")
	f_fill.set_corner_radius_all(4)
	_fever_bar.add_theme_stylebox_override("background", f_bg)
	_fever_bar.add_theme_stylebox_override("fill", f_fill)
	_fever_row.add_child(_fever_bar)
	combo_fever_strip.add_child(_fever_row)
	combo_fever_strip.custom_minimum_size.y = 32

	root_vbox.add_child(hud_zone)

	_tutorial_banner = PanelContainer.new()
	var tb_sb := StyleBoxFlat.new()
	tb_sb.bg_color = ThemeManager.get_color("card_bg")
	tb_sb.border_color = ThemeManager.get_color("accent_secondary")
	tb_sb.set_border_width_all(2)
	tb_sb.set_corner_radius_all(12)
	tb_sb.content_margin_left = 12
	tb_sb.content_margin_right = 8
	tb_sb.content_margin_top = 6
	tb_sb.content_margin_bottom = 6
	_tutorial_banner.add_theme_stylebox_override("panel", tb_sb)
	var tb_hb := HBoxContainer.new()
	tb_hb.add_theme_constant_override("separation", 8)
	var tb_vb := VBoxContainer.new()
	tb_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_vb.add_theme_constant_override("separation", 1)
	_tutorial_title_lbl = ThemeManager.make_label("", 19, "accent_secondary")
	tb_vb.add_child(_tutorial_title_lbl)
	_tutorial_tip_lbl = ThemeManager.make_label("", 23, "text_main")
	_tutorial_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tb_vb.add_child(_tutorial_tip_lbl)
	tb_hb.add_child(tb_vb)
	var tb_close := ThemeManager.make_button("", 16, "stone", 10, "close")
	tb_close.custom_minimum_size = Vector2(48, 48)
	tb_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tb_close.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		skip_tutorial()
	)
	tb_hb.add_child(tb_close)
	_tutorial_banner.add_child(tb_hb)
	_tutorial_banner.visible = false
	root_vbox.add_child(_tutorial_banner)

	# =========================================================================
	# 2) 8x8 OYUN TAHTASI — ekranın ana kahramanı, ferah ve nefes alan yerleşim
	# =========================================================================
	grid_board = GridBoard.new()
	grid_board.name = "GridBoard"
	grid_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_board.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid_board.size_flags_stretch_ratio = 0.61
	grid_board.custom_minimum_size = Vector2(0, 684)
	grid_board.booster_executed.connect(_on_board_booster_executed)
	grid_board.combo_changed.connect(_on_combo_changed)
	grid_board.fever_changed.connect(_on_fever_changed)
	root_vbox.add_child(combo_fever_strip)
	root_vbox.add_child(grid_board)

	# =========================================================================
	# 3) PARÇA TEPSİSİ — tahtanın hemen altında engelsiz, tertemiz alan;
	#    sakin Joker şeridi tepsinin ALTINDA (tahta-tepsi arasında sıfır kalabalık!)
	# =========================================================================
	var tray_zone := VBoxContainer.new()
	tray_zone.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tray_zone.size_flags_stretch_ratio = 0.21
	tray_zone.add_theme_constant_override("separation", 8)

	piece_tray = PieceTray.new()
	piece_tray.name = "PieceTray"
	piece_tray.size_flags_vertical = Control.SIZE_EXPAND_FILL
	piece_tray.custom_minimum_size = Vector2(0, 146)
	piece_tray.z_index = 15
	piece_tray.piece_placed_from_tray.connect(_on_piece_placed)
	piece_tray.turn_finished.connect(_on_turn_finished)
	piece_tray.no_moves_remaining.connect(_on_no_moves_remaining)
	piece_tray.piece_rotated.connect(_on_piece_rotated)
	piece_tray.symmetric_rotate_rejected.connect(_on_symmetric_rotate_rejected)
	tray_zone.add_child(piece_tray)

	# Her biri kendi değerli taş renginde, 3B hacimli 4'lü Joker şeridi (48dp rahat dokunma)
	_quick_booster_btns.clear()
	_quick_booster_lbls.clear()
	var quick_boost_hb := HBoxContainer.new()
	quick_boost_hb.add_theme_constant_override("separation", 10)
	quick_boost_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	var boost_styles: Array = [
		["hammer", "hammer", "ÇEKİÇ", Color("#1F6B50"), Color("#43C794"), Color("#124231")],
		["rotate", "rotate", "DÖNDÜR", Color("#22569E"), Color("#5AA3FF"), Color("#123261")],
		["refresh", "refresh", "YENİLE", Color("#5B3399"), Color("#B17CFF"), Color("#361C61")],
		["bomb", "bomb", "BOMBA", Color("#8F2933"), Color("#FF6B78"), Color("#59151C")]
	]
	for qb in boost_styles:
		var qb_id: String = str(qb[0])
		var bg_c: Color = qb[3]
		var rim_c: Color = qb[4]
		var lip_c: Color = qb[5]
		var qb_col := VBoxContainer.new()
		qb_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb_col.add_theme_constant_override("separation", 4)
		var qbtn := ThemeManager.make_button("x0", 22, "stone", 16, str(qb[1]))
		var n_sb := StyleBoxFlat.new()
		n_sb.bg_color = bg_c
		n_sb.border_color = lip_c
		n_sb.border_width_left = 2
		n_sb.border_width_right = 2
		n_sb.border_width_top = 2
		n_sb.border_width_bottom = 6
		n_sb.set_corner_radius_all(16)
		n_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
		n_sb.shadow_size = 4
		n_sb.shadow_offset = Vector2(0, 2)
		var p_sb := n_sb.duplicate() as StyleBoxFlat
		p_sb.bg_color = bg_c.darkened(0.12)
		p_sb.border_width_top = 4
		p_sb.border_width_bottom = 2
		qbtn.add_theme_stylebox_override("normal", n_sb)
		qbtn.add_theme_stylebox_override("hover", n_sb)
		qbtn.add_theme_stylebox_override("pressed", p_sb)
		qbtn.add_theme_stylebox_override("focus", n_sb)
		qbtn.add_theme_color_override("font_color", Color("#FFF9E6"))
		qbtn.add_theme_color_override("font_outline_color", Color("#09111E"))
		qbtn.add_theme_constant_override("outline_size", 4)
		qbtn.add_theme_constant_override("icon_max_width", 48)
		qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qbtn.custom_minimum_size = Vector2(96, maxf(96, ThemeManager.hit_min_units()))
		# Üst parlak cam şeridi
		var q_gloss := ColorRect.new()
		q_gloss.color = Color(rim_c.r, rim_c.g, rim_c.b, 0.28)
		q_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
		q_gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
		q_gloss.offset_left = 10
		q_gloss.offset_right = -10
		q_gloss.offset_top = 4
		q_gloss.offset_bottom = 11
		qbtn.add_child(q_gloss)
		qbtn.pressed.connect(func() -> void: _on_booster_pressed(qb_id))
		_quick_booster_btns[qb_id] = qbtn
		qb_col.add_child(qbtn)
		var qlbl := ThemeManager.make_label(str(qb[2]), 16, Color("#3D2B1E") if is_lt else Color("#E6EFFA"), true)
		qlbl.add_theme_color_override("font_color", Color("#3D2B1E") if is_lt else Color("#E6EFFA"))
		qlbl.add_theme_color_override("font_outline_color", Color("#FAF4E8") if is_lt else Color("#08111E"))
		qlbl.add_theme_constant_override("outline_size", 3)
		qlbl.clip_text = true
		_quick_booster_lbls.append(qlbl)
		qb_col.add_child(qlbl)
		quick_boost_hb.add_child(qb_col)
	tray_zone.add_child(quick_boost_hb)

	root_vbox.add_child(tray_zone)

	# =========================================================================

	# Yüzen durum bildirimi (yer kaplamayan üst katman — tahtayı itmez)
	_status_label = ThemeManager.make_label("", 22, Color("#34D399"), true)
	_status_label.add_theme_color_override("font_outline_color", Color("#1E2A24"))
	_status_label.add_theme_constant_override("outline_size", 6)
	_status_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_status_label.offset_left = -260
	_status_label.offset_right = 260
	_status_label.offset_top = 152
	_status_label.offset_bottom = 182
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.z_index = 31
	_status_label.modulate.a = 0.0
	add_child(_status_label)

	# ÜST KOMBO / HYPE POPUP ETİKETİ (combo_label — status_label'dan bağımsız!)
	_combo_label = ThemeManager.make_title("", 34, "gold_light", true)
	_combo_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_combo_label.offset_left = -320
	_combo_label.offset_right = 320
	_combo_label.offset_top = 180
	_combo_label.offset_bottom = 250
	_combo_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_combo_label.add_theme_color_override("font_outline_color", Color("#06100C"))
	_combo_label.add_theme_constant_override("outline_size", 6)
	_combo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_label.z_index = 32
	_combo_label.modulate.a = 0.0
	add_child(_combo_label)
	# Bildirimler sabit piksel yerine tahtanın gerçek konumuna göre yerleşir
	# (uzun/kısa ekranlarda tahtayla birlikte kayar, tepsiye ve HUD'a binmez).
	grid_board.resized.connect(_layout_floating_labels)
	grid_board.item_rect_changed.connect(_layout_floating_labels)
	_layout_floating_labels.call_deferred()

	# 9) MODAL KATMANI
	_modal_backdrop = ColorRect.new()
	_modal_backdrop.color = Color(0.02, 0.05, 0.04, 0.90)
	_modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.z_index = 40
	_modal_backdrop.visible = false

	var center_wrap := CenterContainer.new()
	center_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.add_child(center_wrap)

	var modal_panel := ThemeManager.make_card_panel(true, 26, 24)
	modal_panel.custom_minimum_size = Vector2(630, 0)
	var modal_scroll := ScrollContainer.new()
	modal_scroll.custom_minimum_size = Vector2(578, 0)
	modal_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_scroll.follow_focus = false
	ThemeManager.enable_touch_scroll(modal_scroll)
	_modal_box = VBoxContainer.new()
	_modal_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_box.add_theme_constant_override("separation", 16)
	_modal_box.resized.connect(func() -> void:
		var max_h: float = maxf(480.0, get_viewport_rect().size.y - 160.0)
		modal_scroll.custom_minimum_size.y = minf(_modal_box.get_combined_minimum_size().y + 8.0, max_h)
	)
	modal_scroll.add_child(_modal_box)
	modal_panel.add_child(modal_scroll)
	center_wrap.add_child(modal_panel)
	ThemeManager.bind_backdrop_close(center_wrap, modal_panel, func() -> void:
		if is_paused and not session_ended and not _game_over_pending:
			toggle_pause()
	)
	add_child(_modal_backdrop)


func _start_configured_level(clear_save: bool = true) -> void:
	var prefs := ConfigFile.new()
	prefs.load(ThemeManager.SETTINGS_PATH)
	prefs.set_value("play", "mode", int(GameState.active_mode))
	prefs.set_value("play", "stage", GameState.selected_stage)
	prefs.save(ThemeManager.SETTINGS_PATH)
	if clear_save:
		BoardSaveManager.clear_saved_run(int(GameState.active_mode), GameState.selected_stage)
	AnalyticsManager.log_event("game_started", {"mode": int(GameState.active_mode), "stage": GameState.selected_stage, "resumed": not clear_save})

	session_ended = false
	_game_over_pending = false
	is_paused = false
	if grid_board != null and is_instance_valid(grid_board):
		grid_board.modulate = Color.WHITE
		grid_board.reset_game_over_curtain()
	if piece_tray != null and is_instance_valid(piece_tray):
		piece_tray.modulate = Color.WHITE
	_revive_used = false
	_quest_game_counted = false
	_rewarded_score = 0
	_paid_coins_this_run = 0
	_paid_lp_this_run = 0
	_next_booster_score = FREE_BOOSTER_FIRST
	_free_boosters_given = 0
	_triple_line_booster_given = false
	_new_best_announced = false
	_record_zone_active = false
	_update_record_banner()
	_hide_modal()

	match GameState.active_mode:
		GameState.PlayMode.CAMPAIGN:
			level_config = LevelGenerator.generate_campaign_level(GameState.selected_stage)
			_run_initial_best = GameState.get_stage_best_score(GameState.selected_stage)
		GameState.PlayMode.DAILY_MOSAIC:
			level_config = LevelGenerator.generate_daily_level(GameState.get_today_dict())
			_run_initial_best = 0
		GameState.PlayMode.MODE_NORMAL_ENDLESS:
			level_config = LevelGenerator.generate_normal_endless_level()
			_run_initial_best = GameState.best_normal_endless
		GameState.PlayMode.MODE_SPECIAL_ENDLESS:
			level_config = LevelGenerator.generate_special_endless_level(_resume_arch)
			_resume_arch = -1
			_run_initial_best = GameState.best_special_endless

	if _biome_bg != null and is_instance_valid(_biome_bg):
		_biome_bg.queue_redraw()
	current_score = 0
	displayed_score = 0.0
	broken_obstacles = 0
	moves_used = 0
	_extra_moves = 0
	lines_done = 0
	gems_collected = 0
	target_score = int(level_config.get("target_score", 0))
	target_obstacles = int(level_config.get("target_obstacles", 0))
	target_lines = int(level_config.get("target_lines", 0))
	target_gems = int(level_config.get("target_gems", 0))

	_title_lbl.text = str(level_config.get("title", "RELICGRID"))
	if bool(level_config.get("boss", false)):
		var b_pat: String = str(level_config.get("boss_pattern", ""))
		if b_pat != "":
			show_status(ThemeManager.localize("PATRON") + " · " + ThemeManager.localize(b_pat), Color("#F59E0B"))
	_score_val_lbl.text = "0"
	if _score_holder != null:
		_score_holder.queue_redraw()

	if _tutorial_banner != null:
		var tut_tip: String = str(level_config.get("tutorial_tip", ""))
		_tutorial_banner.visible = (tut_tip != "")
		if _tutorial_banner.visible:
			_tutorial_title_lbl.text = ThemeManager.localize(str(level_config.get("tutorial_title", "ÖĞRETİCİ")))
			_tutorial_tip_lbl.text = ThemeManager.localize(tut_tip)

	grid_board.setup_from_level(level_config)
	var is_special_mode: bool = (GameState.active_mode == GameState.PlayMode.MODE_SPECIAL_ENDLESS)
	piece_tray.setup_tray(
		grid_board,
		int(level_config.get("piece_seed", 12345)),
		int(level_config.get("max_shape_tier", 2)),
		is_special_mode,
		not clear_save
	)

	_sync_economy_ui()
	_refresh_hud()
	_tut_steps = level_config.get("tutorial_steps", [])
	_tut_step = -1
	if clear_save and not _tut_steps.is_empty():
		_start_tutorial_step.call_deferred(0)
	if clear_save and (GameState.active_mode == GameState.PlayMode.MODE_NORMAL_ENDLESS or GameState.active_mode == GameState.PlayMode.MODE_SPECIAL_ENDLESS) and not GameState.endless_tutorial_done:
		call_deferred("_show_endless_hand_tutorial")


# --- OTOMATİK KAYIT VE KALDIĞIN YERDEN DEVAM ---

func save_current_progress() -> void:
	if session_ended or grid_board == null or piece_tray == null:
		return
	var payload: Dictionary = {
		"snapshot_version": SNAPSHOT_VERSION,
		"mode": int(GameState.active_mode),
		"stage": GameState.selected_stage,
		"day_key": GameState.get_today_key(),
		"score": current_score,
		"rewarded_score": _rewarded_score,
		"paid_coins_this_run": _paid_coins_this_run,
		"paid_lp_this_run": _paid_lp_this_run,
		"run_initial_best": _run_initial_best,
		"quest_game_counted": _quest_game_counted,
		"best_score": maxi(_run_initial_best, current_score),
		"broken_obstacles": broken_obstacles,
		"moves_used": moves_used,
		"extra_moves": _extra_moves,
		"lines_done": lines_done,
		"gems_collected": gems_collected,
		"arch": int(level_config.get("arch", 0)),
		"combo_streak": grid_board.streak_count,
		"moves_since_clear": grid_board.moves_since_clear,
		"combo_paused": grid_board.combo_paused,
		"combo_rescue_used": grid_board.combo_rescue_used,
		"round_moves": grid_board.round_moves,
		"round_had_clear": grid_board.round_had_clear,
		"fever_charge": grid_board.fever_charge,
		"fever_moves_left": grid_board.fever_moves_left,
		"board_turn_counter": grid_board._turn_counter,
		"board_rng": grid_board.export_rng_state(),
		"tray_rng": piece_tray.export_rng_state(),
		"combo_rescue_piece_given": piece_tray._combo_rescue_piece_given,
		"current_moves_hint": piece_tray.current_moves_hint,
		"record_zone": piece_tray.record_zone,
		"tut_step": _tut_step,
		"hammer": GameState.get_booster_count("hammer"),
		"rotate": GameState.get_booster_count("rotate"),
		"refresh": GameState.get_booster_count("refresh"),
		"next_booster_score": _next_booster_score,
		"free_boosters_given": _free_boosters_given,
		"triple_line_booster_given": _triple_line_booster_given,
		"revive_used": _revive_used,
		"occupied_cells": grid_board.export_occupied_cells(),
		"tray_slots": piece_tray.export_tray_slots()
	}
	BoardSaveManager.save_run(payload)


## Yarım oyun kaydında tek bir değer bile yanlış tipteyse (ör. bozulmuş dosyada sayı yerine dizi)
## int()/bool() çağrısı hata verip devam etmeyi yarıda keser. Sayı/doğru-yanlış olması gereken
## alanlardan yanlış tipte olanlar atılır; o alan varsayılan değeriyle yüklenir.
const RUN_SCALAR_KEYS: Array[String] = [
	"arch", "board_turn_counter", "broken_obstacles", "extra_moves", "gems_collected", "lines_done", "combo_paused", "combo_rescue_piece_given", "combo_rescue_used",
	"combo_streak", "current_moves_hint", "fever_charge", "fever_moves_left", "free_boosters_given", "mode",
	"moves_since_clear", "moves_used", "next_booster_score", "paid_coins_this_run", "paid_lp_this_run",
	"quest_game_counted", "record_zone", "revive_used", "rewarded_score", "round_had_clear", "round_moves",
	"run_initial_best", "score", "snapshot_version", "stage", "triple_line_booster_given", "tut_step",
]
const RUN_CONTAINER_KEYS: Dictionary = {
	"occupied_cells": TYPE_ARRAY, "tray_slots": TYPE_ARRAY, "board_rng": TYPE_DICTIONARY, "tray_rng": TYPE_DICTIONARY,
}


static func sanitize_run_data(raw: Dictionary) -> Dictionary:
	var data: Dictionary = raw.duplicate()
	for k in RUN_SCALAR_KEYS:
		if data.has(k):
			var v: Variant = data[k]
			var t: int = typeof(v)
			if t == TYPE_FLOAT and (is_nan(float(v)) or is_inf(float(v))):
				data.erase(k)
			elif not (t in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]):
				data.erase(k)
	for k in RUN_CONTAINER_KEYS.keys():
		if data.has(k) and typeof(data[k]) != int(RUN_CONTAINER_KEYS[k]):
			data.erase(k)
	if data.has("day_key") and typeof(data["day_key"]) != TYPE_STRING:
		data.erase("day_key")
	return data


func _try_resume_saved_run() -> bool:
	if not BoardSaveManager.has_saved_run(int(GameState.active_mode), GameState.selected_stage):
		return false
	var data: Dictionary = sanitize_run_data(BoardSaveManager.load_run(int(GameState.active_mode), GameState.selected_stage))
	if data.is_empty():
		return false
	var saved_mode: int = int(data.get("mode", -1))
	var saved_stage: int = int(data.get("stage", 1))
	if saved_mode != int(GameState.active_mode):
		return false
	if GameState.active_mode == GameState.PlayMode.CAMPAIGN and saved_stage != GameState.selected_stage:
		return false
	# Dünün Günlük Mozaik tahtası bugünün bulmacasının üstüne yüklenmesin.
	if GameState.active_mode == GameState.PlayMode.DAILY_MOSAIC and str(data.get("day_key", "")) != GameState.get_today_key():
		return false

	var snap_ver: int = int(data.get("snapshot_version", 1))
	# Özel Sonsuz tahtası rastgele şekilli: devam ederken kayıttaki şekil kullanılır (eski kayıtlar 8x8).
	if GameState.active_mode == GameState.PlayMode.MODE_SPECIAL_ENDLESS:
		_resume_arch = int(data.get("arch", LevelGenerator.ArchType.CLASSIC_8X8))
	_start_configured_level(false)
	current_score = maxi(0, int(data.get("score", 0)))
	displayed_score = float(current_score)
	_score_val_lbl.text = str(current_score)
	if _score_holder != null:
		_score_holder.queue_redraw()
	broken_obstacles = maxi(0, int(data.get("broken_obstacles", 0)))
	moves_used = maxi(0, int(data.get("moves_used", 0)))
	_extra_moves = clampi(int(data.get("extra_moves", 0)), 0, LevelGenerator.REVIVE_EXTRA_MOVES)
	# Hamle sınırından önceki sürümde kaydedilmiş yarım oyun: hemen bitmesin, en az 5 hamle kalsın.
	if not data.has("extra_moves") and int(level_config.get("move_limit", 0)) > 0:
		_extra_moves = maxi(0, moves_used + LevelGenerator.REVIVE_EXTRA_MOVES - int(level_config["move_limit"]))
	lines_done = maxi(0, int(data.get("lines_done", 0)))
	gems_collected = maxi(0, int(data.get("gems_collected", 0)))
	_next_booster_score = maxi(FREE_BOOSTER_FIRST, int(data.get("next_booster_score", FREE_BOOSTER_FIRST)))
	_free_boosters_given = clampi(int(data.get("free_boosters_given", 0)), 0, FREE_BOOSTERS_PER_GAME)
	_triple_line_booster_given = bool(data.get("triple_line_booster_given", false))
	_revive_used = bool(data.get("revive_used", false))
	_rewarded_score = clampi(int(data.get("rewarded_score", 0)), 0, current_score)
	_paid_coins_this_run = maxi(0, int(data.get("paid_coins_this_run", 0)))
	_paid_lp_this_run = maxi(0, int(data.get("paid_lp_this_run", 0)))
	_quest_game_counted = bool(data.get("quest_game_counted", _revive_used))
	# Oyun başındaki rekor: canlanma öncesi Game Over rekoru güncellemiş olabilir, o yüzden kayıttan gelir.
	if data.has("run_initial_best"):
		_run_initial_best = maxi(0, int(data.get("run_initial_best", _run_initial_best)))
	_new_best_announced = (_run_initial_best > 0 and current_score > _run_initial_best)
	_record_zone_active = _run_initial_best >= 300 and current_score >= int(_run_initial_best * 0.85)
	var default_rz: bool = _record_zone_active and (GameState.active_mode != GameState.PlayMode.MODE_NORMAL_ENDLESS)
	piece_tray.record_zone = bool(data.get("record_zone", default_rz))
	_update_record_banner()

	var occ: Variant = data.get("occupied_cells", [])
	if typeof(occ) == TYPE_ARRAY:
		grid_board.import_occupied_cells(occ)
	grid_board._turn_counter = maxi(0, int(data.get("board_turn_counter", moves_used)))
	var board_rng: Variant = data.get("board_rng", {})
	if typeof(board_rng) == TYPE_DICTIONARY and not (board_rng as Dictionary).is_empty():
		grid_board.import_rng_state(board_rng as Dictionary)
	if snap_ver >= 2:
		grid_board.restore_combo_state(
			int(data.get("combo_streak", 0)),
			int(data.get("moves_since_clear", 0)),
			bool(data.get("round_had_clear", false)),
			int(data.get("round_moves", 0)),
			bool(data.get("combo_paused", false)),
			bool(data.get("combo_rescue_used", false))
		)
	else:
		grid_board.restore_combo_state(int(data.get("combo_streak", 0)), int(data.get("moves_since_clear", 0)))
	grid_board.restore_fever_state(
		float(data.get("fever_charge", 0.0)),
		int(data.get("fever_moves_left", 0))
	)

	piece_tray.current_score_hint = current_score
	piece_tray.current_moves_hint = maxi(0, int(data.get("current_moves_hint", moves_used)))
	piece_tray._combo_rescue_piece_given = bool(data.get("combo_rescue_piece_given", false))
	var tray_rng: Variant = data.get("tray_rng", {})
	if typeof(tray_rng) == TYPE_DICTIONARY and not (tray_rng as Dictionary).is_empty():
		piece_tray.import_rng_state(tray_rng as Dictionary)

	var saved_tut_step: int = int(data.get("tut_step", -1))
	if saved_tut_step >= 0 and saved_tut_step < _tut_steps.size():
		_tut_step = saved_tut_step
		var st_res: Dictionary = _tut_steps[saved_tut_step]
		grid_board.set_tutorial_cells(st_res.get("target", []))
		if _tutorial_banner != null:
			_tutorial_banner.visible = true
			_tutorial_title_lbl.text = ThemeManager.localize("ÖĞRETİCİ") + " · %d / %d" % [saved_tut_step + 1, _tut_steps.size()]
			_tutorial_tip_lbl.text = ThemeManager.localize(str(st_res.get("tip", "")))
		_show_tutorial_hand.call_deferred(st_res.get("target", []))
	else:
		_tut_step = -1
		grid_board.set_tutorial_cells([])
		_hide_tutorial_hand()
	_refresh_tutorial_score_visibility()

	var saved_tray: Variant = data.get("tray_slots", [])
	if typeof(saved_tray) == TYPE_ARRAY and not (saved_tray as Array).is_empty():
		piece_tray.import_tray_slots(saved_tray)
	elif _tut_step >= 0 and _tut_step < _tut_steps.size():
		piece_tray.set_scripted_piece(str(_tut_steps[_tut_step].get("piece", "mono_1")))
	else:
		# Boş tepsi kaydı (ör. eski sürüm kaydı): geri yüklenen RNG durumuyla aynı tepsiyi üret
		piece_tray.refill_tray()

	# Not: Güçlendirici sayıları zaten GameState kaydında tutuluyor. Burada eski
	# değerleri geri yüklemek, oyun dışında satın alınan/kazanılanları siliyordu.
	_sync_economy_ui()
	_refresh_hud()
	if (GameState.active_mode == GameState.PlayMode.MODE_NORMAL_ENDLESS or GameState.active_mode == GameState.PlayMode.MODE_SPECIAL_ENDLESS) and not GameState.endless_tutorial_done:
		call_deferred("_show_endless_hand_tutorial")
	show_status("Kaldığın yerden devam!", Color("#34D399"))
	return true


# --- AYRI POPUP & BİLDİRİM YÖNETİMİ ---

## Kombo ve durum yazılarını tahtanın üst şeridine (skor alanının hemen altına) yerleştirir.
## Tahtanın ortasını kapatmaz ve ekran genişliğinden asla taşmaz.
func _layout_floating_labels() -> void:
	if grid_board == null or _status_label == null or _combo_label == null:
		return
	var br: Rect2 = grid_board.get_board_global_rect()
	if br.size.x < 10.0 or br.size.y < 10.0:
		return
	var inv: Transform2D = get_global_transform().affine_inverse()
	var tl: Vector2 = inv * br.position
	var sz: Vector2 = br.size
	var vp_w: float = get_viewport_rect().size.x
	var max_w: float = maxf(240.0, minf(sz.x - 16.0, vp_w - 32.0))
	var cx: float = clampf(tl.x + sz.x * 0.5, max_w * 0.5 + 16.0, vp_w - max_w * 0.5 - 16.0)
	for lbl in [_status_label, _combo_label]:
		lbl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var st_h: float = maxf(34.0, _status_label.get_combined_minimum_size().y)
	_status_label.position = Vector2(cx - max_w * 0.5, tl.y + 6.0)
	_status_label.size = Vector2(max_w, st_h)
	var combo_h: float = maxf(54.0, _combo_label.get_combined_minimum_size().y)
	# Skor / durum şeridinin hemen altı (merkezi kapatmaz, _status_label ile hiçbir fontta çakışmaz)
	_combo_label.position = Vector2(cx - max_w * 0.5, tl.y + 6.0 + st_h + 6.0)
	_combo_label.size = Vector2(max_w, combo_h)


func show_combo_popup(msg: String, col: Color = Color("#FDE68A"), base_size: int = 34) -> void:
	if _combo_label == null:
		return
	var txt: String = ThemeManager.localize(msg)
	_combo_label.text = txt
	# Gerçek piksel genişliği ölçerek 10 dilde sıfır taşma (auto-fit)
	var avail_w: float = maxf(200.0, _combo_label.size.x - 16.0)
	var fnt: Font = ThemeManager.font_display if ThemeManager.font_display != null else ThemeDB.fallback_font
	var fsz: int = base_size
	if fnt != null:
		while fsz > 18 and fnt.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsz).x > avail_w:
			fsz -= 2
	elif txt.length() > 18:
		fsz = 24
	_combo_label.add_theme_font_size_override("font_size", fsz)
	_combo_label.add_theme_color_override("font_color", col)
	_combo_label.pivot_offset = _combo_label.size * 0.5
	_combo_label.modulate.a = 0.88
	if _combo_tween != null and _combo_tween.is_valid():
		_combo_tween.kill()
	if JuicyEffectsManager.reduced_motion():
		# Az hareket: büyüme/zıplama yok, yazı sakin görünür ve söner.
		_combo_label.scale = Vector2.ONE
		_combo_tween = create_tween()
		_combo_tween.tween_interval(0.70)
		_combo_tween.tween_property(_combo_label, "modulate:a", 0.0, 0.25)
		return
	_combo_label.scale = Vector2(0.50, 0.50)
	var is_big_popup: bool = base_size > 34 or msg.find("×") != -1 or msg.find("x") != -1 or msg.find("★") != -1
	if is_big_popup and base_size == 34:
		var c_pos: Vector2 = _combo_label.get_global_rect().get_center()
		JuicyEffectsManager.spawn_starburst(c_pos, col)
	_combo_tilt_sign = -_combo_tilt_sign
	_combo_label.rotation_degrees = _combo_tilt_sign * (4.0 if is_big_popup else 2.0)
	var peak_sc: float = 1.18 if is_big_popup else 1.10
	_combo_tween = create_tween()
	_combo_tween.set_parallel(true)
	_combo_tween.tween_property(_combo_label, "scale", Vector2(peak_sc, peak_sc), 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_combo_tween.tween_property(_combo_label, "rotation_degrees", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_combo_tween.chain().tween_property(_combo_label, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_combo_tween.tween_interval(0.50)
	_combo_tween.tween_property(_combo_label, "modulate:a", 0.0, 0.28)


func show_status(msg: String, col: Color = Color("#34D399")) -> void:
	if _status_label == null:
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	var txt: String = ThemeManager.localize(msg)
	if _status_label.modulate.a > 0.05 and now - _status_shown_at < STATUS_MIN_SHOW:
		# Ekrandaki yazı henüz okunmadı: yenisini sıraya al (aynısını ikinci kez koyma).
		if txt != _status_label.text:
			for q in _status_queue:
				if str(q[0]) == txt:
					return
			if _status_queue.size() >= STATUS_QUEUE_MAX:
				_status_queue.pop_front()
			_status_queue.append([txt, col])
			if _status_queue.size() == 1:
				get_tree().create_timer(STATUS_MIN_SHOW - (now - _status_shown_at)).timeout.connect(_show_next_status)
		return
	_display_status(txt, col)


func _show_next_status() -> void:
	if _status_queue.is_empty() or not is_inside_tree():
		return
	var nxt: Array = _status_queue.pop_front()
	_display_status(str(nxt[0]), nxt[1])
	if not _status_queue.is_empty():
		get_tree().create_timer(STATUS_MIN_SHOW).timeout.connect(_show_next_status)


func _display_status(txt: String, col: Color) -> void:
	_status_shown_at = Time.get_ticks_msec() / 1000.0
	_status_label.text = txt
	_status_label.add_theme_color_override("font_color", col)
	_status_label.modulate.a = 1.0
	if _status_tween != null and _status_tween.is_valid():
		_status_tween.kill()
	_status_tween = create_tween()
	_status_tween.tween_interval(1.6)
	_status_tween.tween_property(_status_label, "modulate:a", 0.0, 0.35)


func _on_combo_changed(combo_streak: int, remaining_grace: int, max_grace: int) -> void:
	if _combo_grace_row == null:
		return
	_combo_grace_row.visible = combo_streak >= 2
	if combo_streak < 2:
		_combo_grace_row.modulate.a = 0.0
		return
	_combo_grace_row.modulate.a = 1.0
	_combo_hud_label.text = ThemeManager.localize("KOMBO") + " x%d" % combo_streak
	_combo_grace_bar.modulate = Color.WHITE
	if grid_board != null and grid_board.combo_paused:
		_combo_grace_bar.modulate = Color("#FF8888")
		_combo_grace_bar.max_value = 1.0
		_combo_grace_bar.value = 1.0
		if not _combo_pause_announced:
			_combo_pause_announced = true
			show_combo_popup(ThemeManager.localize("KOMBO DURAKLADI!"), Color("#F97316"))
	else:
		_combo_pause_announced = false
		_combo_grace_bar.max_value = float(maxi(1, max_grace))
		_combo_grace_bar.value = float(remaining_grace)


# --- PAUSE, SES, TİTREŞİM ---

func toggle_pause() -> void:
	if session_ended or _game_over_pending:
		return
	is_paused = not is_paused
	if is_paused:
		_open_pause_modal()
	else:
		_hide_modal()
		piece_tray.set_interaction_locked(false)


func toggle_sound() -> void:
	AudioManager.toggle_sound()


func toggle_haptics() -> void:
	AudioManager.toggle_haptics()


# --- EKONOMİ & GÜÇLENDİRİCİLER ---

func _sync_economy_ui() -> void:
	_update_booster_buttons()


func _update_booster_buttons() -> void:
	var active_b: String = grid_board.active_booster if grid_board != null else ""
	var rot_active: bool = piece_tray.rotate_mode_active if piece_tray != null else false

	var hc: int = GameState.get_booster_count("hammer")
	var rotc: int = GameState.get_booster_count("rotate")
	var rc: int = GameState.get_booster_count("refresh")
	var bc: int = GameState.get_booster_count("bomb")
	var counts_map: Dictionary = {"hammer": hc, "rotate": rotc, "refresh": rc, "bomb": bc}
	for qid in _quick_booster_btns.keys():
		var qb: Button = _quick_booster_btns[qid]
		if qb == null or not is_instance_valid(qb):
			continue
		var is_act: bool = (qid == active_b) or (qid == "rotate" and rot_active)
		var cnt: int = int(counts_map.get(qid, 0))
		qb.text = ThemeManager.localize("İPTAL") if is_act else (("x%d" % cnt) if cnt > 0 else "+")
		qb.modulate = Color(1.12, 1.06, 0.82, 1.0) if is_act else (Color(1.0, 1.0, 1.0, 0.78) if cnt > 0 else Color(0.78, 0.80, 0.82, 0.52))


func _on_booster_pressed(booster_id: String) -> void:
	if session_ended or is_paused or _game_over_pending:
		return

	if booster_id == "rotate":
		if piece_tray.rotate_mode_active:
			piece_tray.set_rotate_targeting(false)
			_update_booster_buttons()
			return
		if GameState.get_booster_count("rotate") <= 0:
			_open_shop_overlay()
			return
		grid_board.set_booster_targeting("")
		piece_tray.set_rotate_targeting(true)
		AudioManager.play_pickup()
		_update_booster_buttons()
		return

	if grid_board.active_booster == booster_id:
		grid_board.set_booster_targeting("")
		_update_booster_buttons()
		return

	if GameState.get_booster_count(booster_id) <= 0:
		_open_shop_overlay()
		return

	piece_tray.set_rotate_targeting(false)

	if booster_id == "refresh":
		if GameState.consume_booster("refresh"):
			grid_board.set_booster_targeting("")
			piece_tray.use_refresh_booster()
			_sync_economy_ui()
			save_current_progress()
	else:
		AudioManager.play_pickup()
		grid_board.set_booster_targeting(booster_id)
		_update_booster_buttons()


func _on_piece_rotated() -> void:
	GameState.consume_booster("rotate")
	_sync_economy_ui()
	save_current_progress()
	piece_tray.check_moves_still_possible()


func _on_symmetric_rotate_rejected() -> void:
	show_status("Bu şekil zaten simetrik!", Color("#FDE68A"))


func _on_board_booster_executed(booster_id: String, summary: Dictionary) -> void:
	GameState.consume_booster(booster_id)
	AnalyticsManager.log_event("booster_used", {"booster": booster_id})
	_add_score(int(summary.get("score_gained", 0)))
	broken_obstacles += int(summary.get("obstacles_broken", 0))
	_collect_gems(summary)
	_sync_economy_ui()
	_refresh_hud()
	if (GameState.active_mode == GameState.PlayMode.MODE_NORMAL_ENDLESS or GameState.active_mode == GameState.PlayMode.MODE_SPECIAL_ENDLESS) and not GameState.endless_tutorial_done:
		call_deferred("_show_endless_hand_tutorial")
	_check_victory_or_moves()
	if not session_ended:
		save_current_progress()


func _open_shop_overlay() -> void:
	for ch in get_children():
		if ch.has_signal("shop_closed") and not ch.is_queued_for_deletion():
			return
	AudioManager.play_pickup()
	grid_board.set_booster_targeting("")
	piece_tray.set_rotate_targeting(false)
	_update_booster_buttons()
	piece_tray.set_interaction_locked(true)

	var shop_inst: Control = ShopScenePacked.instantiate()
	shop_inst.set("is_overlay", true)
	shop_inst.z_index = 50
	shop_inst.connect("shop_closed", func() -> void:
		_sync_economy_ui()
		if not session_ended and not is_paused and not _modal_backdrop.visible:
			piece_tray.set_interaction_locked(false)
	)
	add_child(shop_inst)


# --- SKOR, ALL-CLEAR, HYPE VE ÖDÜL DÖNGÜSÜ ---

func _add_score(delta_pts: int) -> void:
	if delta_pts <= 0:
		return
	current_score += delta_pts
	piece_tray.current_score_hint = current_score
	piece_tray.current_moves_hint = moves_used

	# Rekor Bölgesi: Normal Sonsuzda (Block Blast akışı) oyuncuyu zorlaştırıp cezalandırmaz;
	# yalnızca heyecanlı "REKORA YAKLAŞTIN!" hissi verir!
	if not _record_zone_active and _run_initial_best >= 300 and current_score >= int(_run_initial_best * 0.85):
		_record_zone_active = true
		var is_bb_endless: bool = (GameState.active_mode == GameState.PlayMode.MODE_NORMAL_ENDLESS)
		piece_tray.record_zone = not is_bb_endless
		AudioManager.play_record_zone()
		show_combo_popup("REKORA ÇOK YAKIN!" if is_bb_endless else "REKOR BÖLGESİ!", Color("#F59E0B"))
		show_status("Rekoru kırmak üzeresin!" if is_bb_endless else "Parçalar zorlaştı!", Color("#FDE68A"))
	_update_record_banner()

	# İlk kez Best Score geçildiğinde oyun başına 1 kez konfeti + bildirim + ses + kupa zıplaması
	if not _new_best_announced and _run_initial_best > 0 and current_score > _run_initial_best:
		_new_best_announced = true
		AudioManager.play_new_best()
		JuicyEffectsManager.play_record_confetti()
		_pulse_best_pill()
		show_combo_popup("★ YENİ REKOR! ★", Color("#FDE047"))
		show_status("YENİ REKOR!", Color("#FDE68A"))

	# Puan eşiklerinde en az sahip olunan güçlendiriciye +1 (oyun başına en fazla 3, eldeki tavan 5)
	while current_score >= _next_booster_score and _free_boosters_given < FREE_BOOSTERS_PER_GAME:
		_free_boosters_given += 1
		_next_booster_score += FREE_BOOSTER_GAP + FREE_BOOSTER_GAP_GROWTH * (_free_boosters_given - 1)
		_grant_booster_reward()


## Oyun sonu ekranına "Reklam izle, altını 2'ye katla" butonu ekler (oyun başına 1 kez).
## Grup 14: zafer yıldızları. Kazanılanlar dolu altın, sırayla büyüyüp yerine oturur (her birinde ses).
func _make_victory_stars(stars: int) -> HBoxContainer:
	var star_row := HBoxContainer.new()
	star_row.alignment = BoxContainer.ALIGNMENT_CENTER
	star_row.add_theme_constant_override("separation", 14)
	for si in range(3):
		var earned: bool = si < stars
		var st := Control.new()
		st.custom_minimum_size = Vector2(72, 72)
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st.set_meta("earned", earned)
		st.draw.connect(_draw_victory_star.bind(st, earned))
		star_row.add_child(st)
		if earned and not JuicyEffectsManager.reduced_motion():
			st.pivot_offset = Vector2(36, 36)
			st.scale = Vector2.ZERO
			var tw := st.create_tween()
			tw.tween_interval(0.25 + 0.28 * float(si))
			tw.tween_callback(func() -> void: AudioManager.play_star_earn(si))
			tw.tween_property(st, "scale", Vector2(1.25, 1.25), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(st, "scale", Vector2.ONE, 0.12)
	if stars > 0 and JuicyEffectsManager.reduced_motion():
		AudioManager.play_star_earn(stars - 1)
	return star_row


func _draw_victory_star(st: Control, earned: bool) -> void:
	var c: Vector2 = st.size * 0.5
	var r_out: float = minf(st.size.x, st.size.y) * 0.48
	var r_in: float = r_out * 0.46
	var pts := PackedVector2Array()
	for k in range(10):
		var ang: float = -PI * 0.5 + float(k) * PI / 5.0
		var rr: float = r_out if k % 2 == 0 else r_in
		pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
	if earned:
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(0, 3))
		st.draw_colored_polygon(sh, Color("#B7791F"))
		st.draw_colored_polygon(pts, Color("#FACC15"))
		var hi := PackedVector2Array()
		for p in pts:
			hi.append(c + (p - c) * 0.55 + Vector2(0, -r_out * 0.12))
		st.draw_colored_polygon(hi, Color(1, 0.95, 0.6, 0.55))
	else:
		st.draw_colored_polygon(pts, Color(0, 0, 0, 0.12))
		var outline := pts.duplicate()
		outline.append(pts[0])
		st.draw_polyline(outline, Color(0.55, 0.5, 0.42, 0.7), 3.0, true)


func _add_double_coins_button(coin_amount: int) -> void:
	if coin_amount <= 0:
		return
	_offer_shown = true
	# Grup 14: ikincil buton (asıl buton SONRAKİ / TEKRAR); reklam teklifi aynı, yalnızca öncelik sırası değişti
	var dbl_btn := ThemeManager.make_button("2X ALTIN  ·  +%d" % coin_amount, 22, "stone", 14, "video")
	dbl_btn.custom_minimum_size = Vector2(0, 64)
	dbl_btn.pressed.connect(func() -> void:
		dbl_btn.disabled = true
		AdManager.show_rewarded("double_coins", func(completed: bool) -> void:
			if not completed:
				if is_instance_valid(dbl_btn):
					dbl_btn.disabled = false
				return
			_offer_taken = true
			GameState.add_coins(coin_amount, true, false)
			AudioManager.play_purchase()
			if is_instance_valid(dbl_btn):
				dbl_btn.text = ThemeManager.localize("+%d ALTIN ALINDI" % coin_amount)
				dbl_btn.icon = ThemeManager.get_icon("check")
		)
	)
	_modal_box.add_child(dbl_btn)


## Günlük sonucu Wordle gibi paylaşılabilir metin olarak panoya kopyalar.
func _make_share_button(stars: int) -> Button:
	var share_btn := ThemeManager.make_button("SONUCU PAYLAŞ", 22, "purple", 16, "share")
	share_btn.custom_minimum_size = Vector2(0, 66)
	share_btn.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(build_daily_share_text(stars))
		AudioManager.play_ui_click()
		share_btn.text = ThemeManager.localize("KOPYALANDI · YAPIŞTIR & GÖNDER")
		share_btn.icon = ThemeManager.get_icon("check")
	)
	return share_btn


func build_daily_share_text(stars: int) -> String:
	var start: int = int(Time.get_unix_time_from_datetime_string("2026-01-01T00:00:00"))
	var today: int = int(Time.get_unix_time_from_datetime_string(GameState.get_today_key() + "T00:00:00"))
	var day_no: int = maxi(1, int((today - start) / 86400) + 1)
	var star_txt: String = ""
	for i in range(3):
		star_txt += "⭐" if i < stars else "☆"
	var week: String = ""
	var colors: Array = ["🟩", "🟨", "🟪", "🟥", "🟦", "🟩", "🟨"]
	for i in range(7):
		week += str(colors[i]) if GameState.mosaic_week_days[i] else "⬛"
	var lines: Array = [
		ThemeManager.localize("RelicGrid Günlük #%d") % day_no,
		ThemeManager.localize("%s  %d puan") % [star_txt, current_score],
		ThemeManager.localize("🔥 %d günlük seri") % GameState.daily_streak,
		week,
	]
	return "\n".join(lines)


## Tüm modlar için oyuncunun kendi isteğiyle paylaşabileceği skor özeti (kişisel veri içermez).
func build_score_share_text(is_victory: bool, stars: int = 0) -> String:
	if GameState.active_mode == GameState.PlayMode.DAILY_MOSAIC and is_victory:
		return build_daily_share_text(stars)
	var mode_name: String = ThemeManager.localize("Sonsuz Mod")
	if GameState.active_mode == GameState.PlayMode.MODE_SPECIAL_ENDLESS:
		mode_name = ThemeManager.localize("Özel Sonsuz")
	elif GameState.active_mode == GameState.PlayMode.CAMPAIGN:
		mode_name = ThemeManager.localize("Macera %d") % int(level_config.get("stage", GameState.selected_stage))
	elif GameState.active_mode == GameState.PlayMode.DAILY_MOSAIC:
		mode_name = ThemeManager.localize("Günlük Bulmaca")
	var out: Array = [
		"RelicGrid · %s" % mode_name,
		ThemeManager.localize("Skor: %d") % current_score
	]
	if is_victory and stars > 0:
		var st_str: String = ""
		for i in range(3):
			st_str += "⭐" if i < stars else "☆"
		out.append(st_str)
	if lines_done > 0:
		out.append(ThemeManager.localize("Temizlenen satır: %d") % lines_done)
	return "\n".join(out)


## Yalnızca oyuncu düğmeye açıkça bastığında oyun sonu skor kartını cihaza PNG olarak yerel kaydeder.
func save_score_card_local() -> String:
	if DisplayServer.get_name() == "headless":
		return ""
	var vp: Viewport = get_viewport()
	if vp == null or vp.get_texture() == null:
		return ""
	var img: Image = vp.get_texture().get_image()
	if img == null or img.is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute("user://shares")
	var file_path: String = "user://shares/relicgrid_score_%d.png" % Time.get_unix_time_from_system()
	if img.save_png(file_path) == OK:
		return file_path
	return ""


## Oyun sonu / zafer ekranında şeffaf, oyuncu onaylı paylaşım satırı (panoya kopyala + yerel kart kaydet).
func _make_score_share_row(is_victory: bool, stars: int = 0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var copy_btn := ThemeManager.make_button("SKORU PAYLAŞ", 19, "purple", 14, "share")
	copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_btn.custom_minimum_size = Vector2(0, 58)
	copy_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		var im: Control = InviteCardModalScript.new()
		im.set("share_score", current_score)
		var m_lbl: String = ThemeManager.localize("Sonsuz Mod")
		if GameState.active_mode == GameState.PlayMode.MODE_SPECIAL_ENDLESS:
			m_lbl = ThemeManager.localize("Özel Sonsuz")
		elif GameState.active_mode == GameState.PlayMode.CAMPAIGN:
			m_lbl = ThemeManager.localize("Macera %d") % int(level_config.get("stage", GameState.selected_stage))
		elif GameState.active_mode == GameState.PlayMode.DAILY_MOSAIC:
			m_lbl = ThemeManager.localize("Günlük Bulmaca")
		im.set("share_mode_label", m_lbl)
		add_child(im)
	)
	row.add_child(copy_btn)

	var save_btn := ThemeManager.make_button("KARTI KAYDET", 19, "stone", 14, "star")
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.custom_minimum_size = Vector2(0, 58)
	save_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		var saved_p: String = save_score_card_local()
		save_btn.text = ThemeManager.localize("KAYDEDİLDİ ✓") if saved_p != "" else ThemeManager.localize("KAYDEDİLEMEDİ")
		if saved_p != "":
			save_btn.icon = ThemeManager.get_icon("check")
	)
	row.add_child(save_btn)
	return row


func _on_quest_completed(_text: String) -> void:
	show_status("GÖREV TAMAM!", Color("#34D399"))


func _update_record_banner() -> void:
	if _record_banner == null:
		return
	_record_banner.visible = _record_zone_active
	if _title_lbl != null:
		_goal_pill.visible = _record_zone_active
		_title_lbl.visible = false
	if not _record_zone_active:
		return
	var left: int = _run_initial_best - current_score
	_record_banner_lbl.text = ThemeManager.localize(("%d puan kaldı" % left) if left > 0 else "REKOR KIRILDI!")


func _grant_booster_reward() -> void:
	var awarded: String = GameState.grant_lowest_booster(3)
	if awarded == "":
		return
	AudioManager.play_booster()
	var label_map: Dictionary = {
		"hammer": "+1 ÇEKİÇ!",
		"rotate": "+1 DÖNDÜR!",
		"refresh": "+1 YENİLE!"
	}
	show_status(str(label_map.get(awarded, "+1 GÜÇLENDİRİCİ!")), Color("#FDE68A"))


func _is_daily_practice_run() -> bool:
	return GameState.active_mode == GameState.PlayMode.DAILY_MOSAIC and GameState.is_daily_completed_today()


func _on_piece_placed(summary: Dictionary) -> void:
	if session_ended:
		return
	_dismiss_endless_hand_tutorial()

	moves_used += 1
	piece_tray.current_moves_hint = moves_used
	_add_score(int(summary.get("score_gained", 0)))
	broken_obstacles += int(summary.get("obstacles_broken", 0))
	lines_done += int(summary.get("lines_cleared", 0))
	_collect_gems(summary)
	var step_for_coins: int = _tut_step
	if _tut_step >= 0:
		# Ertelenir: bu hamlenin puanı/bonusu ve tepsi dolumu bittikten sonra çalışsın
		_advance_tutorial.call_deferred(int(summary.get("lines_cleared", 0)))

	# Tekrar oynanan günlük bulmaca ve tekrar oynanan öğretici altın vermez.
	var practice_daily: bool = _is_daily_practice_run()
	var tut_coins_allowed: bool = (step_for_coins < 0) or (not GameState.tutorial_coins_claimed and not GameState.has_applied_reward("tut_step_coins:%d" % step_for_coins))
	var allow_coins: bool = (not practice_daily) and tut_coins_allowed

	var gained_coins: int = int(summary.get("coins_gained", 0)) if allow_coins else 0
	var lines_c: int = int(summary.get("lines_cleared", 0))
	var streak_c: int = int(summary.get("streak_count", 0))
	var all_clear_gold_raw: int = 0
	var is_all_clear: bool = bool(summary.get("all_clear", lines_c > 0 and int(summary.get("occupied_count", 1)) == 0))
	if is_all_clear and allow_coins:
		all_clear_gold_raw = 5 + mini(streak_c, 5)

	var all_clear_gold_awarded: int = 0
	if step_for_coins >= 0:
		var total_tut_coins: int = gained_coins + all_clear_gold_raw
		if allow_coins and total_tut_coins > 0:
			if GameState.apply_reward_once("tut_step_coins:%d" % step_for_coins, {"coins": total_tut_coins}, true):
				var bpct: int = AdManager.get_coin_bonus_pct() if AdManager != null else 0
				all_clear_gold_awarded = int(round(float(all_clear_gold_raw) * (1.0 + float(bpct) / 100.0))) if bpct > 0 else all_clear_gold_raw
	else:
		if gained_coins > 0:
			GameState.add_coins(gained_coins, true)

	AnalyticsManager.log_event("piece_placed")
	if lines_c > 0:
		AnalyticsManager.log_event("line_cleared", {"lines": lines_c, "combo": maxi(lines_c, streak_c)})
		GameState.record_line_clear_stat(lines_c, maxi(lines_c, streak_c))

	# Tek hamlede 3+ satır temizlemede ekstra güçlendirici ödülü (oyun başına en fazla 1)
	if lines_c >= 3 and not _triple_line_booster_given and not practice_daily and step_for_coins < 0:
		_triple_line_booster_given = true
		_grant_booster_reward()

	# Block Blast tarzı patlayıcı dopamin geri bildirimi: uçan küreler, şok dalgası, konfeti & coşku!
	if lines_c > 0:
		_bounce_score_pill()
		var from_p: Vector2 = summary.get("anchor_global", grid_board.get_board_center_global())
		if _score_holder != null:
			var to_p: Vector2 = _score_holder.global_position + _score_holder.size * 0.5
			JuicyEffectsManager.fly_orbs_to(from_p, to_p, Color("#FDE047"), mini(12, 4 + lines_c * 3), _bounce_score_pill)

		if lines_c >= 2:
			JuicyEffectsManager.spawn_golden_ring(from_p, 150.0 + float(lines_c) * 45.0, Color("#FDE047"))
		if lines_c >= 3:
			JuicyEffectsManager.play_record_confetti()

		if bool(summary.get("combo_rescued", false)):
			show_combo_popup(ThemeManager.localize("KOMBO KURTARILDI! x%d") % streak_c, Color("#34D399"))
			JuicyEffectsManager.shake(6.0, 0.18)
		elif bool(summary.get("fever_activated", false)):
			show_combo_popup("★ FEVER x2! ★", Color("#F97316"))
			JuicyEffectsManager.spawn_golden_ring(grid_board.get_board_center_global(), 260.0, Color("#F97316"))
			if not _fever_tip_shown and _tut_step < 0:
				_fever_tip_shown = true
				show_status("ATEŞ MODU! 5 hamle ×2 puan + ekstra taş patlar!", Color("#F97316"))
		elif not is_all_clear:
			var tier := clampi(maxi(lines_c - 1, streak_c - 2), 0, HYPE_WORDS.size() - 1)
			show_combo_popup(HYPE_WORDS[tier], Color("#FFE182"), 34 + tier * 6)

		if streak_c == 3 and not _combo_tip_shown and _tut_step < 0:
			_combo_tip_shown = true
			show_status("KOMBO x3! Her 3'lü turda temizle, zinciri koru!", Color("#34D399"))

		# All-Clear Bonusu: 8x8 alanda blok kalmayınca ekstra puan + kutlama yazısı
		if is_all_clear:
			# Tahta temizlendi: büyük ödül (komboyla büyür) + Fever dolar
			var bonus: int = 1500 + 400 * maxi(0, streak_c - 1)
			var gold_bonus: int = all_clear_gold_awarded
			grid_board.fever_charge = 1.0
			grid_board.fever_moves_left = maxi(grid_board.fever_moves_left, 5)
			grid_board.fever_changed.emit(grid_board.fever_charge, grid_board.fever_moves_left)
			_add_score(bonus)
			if step_for_coins < 0 and all_clear_gold_raw > 0:
				gold_bonus = GameState.add_coins(all_clear_gold_raw, true)
			AudioManager.play_all_clear()
			AnalyticsManager.log_event("all_clear", {"combo": streak_c, "bonus": bonus})
			var b_center: Vector2 = summary.get("board_center_global", grid_board.get_board_center_global())
			JuicyEffectsManager.play_all_clear_celebration(b_center)
			_show_all_clear_dopamine_banner(bonus, gold_bonus)

	# Günlük görev güncellemesi zafer/hamle kontrolünden ÖNCE yapılmalı: oyunu bitiren hamle de sayılsın.
	if step_for_coins < 0:
		if lines_c > 0:
			DailyQuests.report("lines", lines_c)
		if lines_c >= 2:
			DailyQuests.report("combo", 1)

	_refresh_hud(
		float(summary.get("combo_factor", 1.0)),
		float(summary.get("streak_mult", 1.0))
	)
	_check_victory_or_moves()


## Hamle (ve tepsi bittiyse tur sonu kombo + yeni tepsi yenilemesi) TAMAMLANDIKTAN sonra çalışır.
func _on_turn_finished(summary: Dictionary, tray_emptied: bool) -> void:
	if session_ended or _tut_step >= 0:
		return
	var lines_c: int = int(summary.get("lines_cleared", 0))
	var streak_c: int = int(summary.get("streak_count", 0))
	save_current_progress()
	# Tepsi bittiyse bu bir doğal ara: baskı eşiği geçildiyse geçiş reklamı +
	# Hediye Çarkı. Rekor Bölgesi'nde ya da büyük kombodan hemen sonra çıkmaz.
	AdManager.note_lines_cleared(lines_c)
	if tray_emptied:
		AdManager.note_tray_finished()
		# ÖNEMLİ (proje sahibinin kararı): Oyun ortası reklamlar SONSUZ MODLAR DAHİL her modda açık.
		# Akışı bozmamak için zaten korumalar var: rekor bölgesi / büyük kombo anında çıkmaz,
		# sıklık reklam baskısına bağlı (AdManager AYAR TABLOSU), önce "hediyeli reklam" ekranı
		# çıkar ve oyuncu geçebilir. Sıklık A/B testi: AnalyticsManager.AB_TESTS["ad_freq"].
		# Bunu kapatmayın (dört kez kapatıldı, dört kez geri açıldı). Bkz. YAPILACAKLAR.md kural 8.
		_maybe_mid_game_ad.call_deferred(_is_record_chase() or lines_c >= 2 or streak_c >= 3)


## Oyuncu bu oyun sonu ekranında ödüllü teklifi gördü ama almadıysa true.
## O an zorunlu reklam gösterilmez (reddettikten hemen sonra reklam = kötü deneyim).
func _declined_offer() -> bool:
	return _offer_shown and not _offer_taken


func _is_actively_playing() -> bool:
	if session_ended or _game_over_pending or is_paused or grid_board == null or piece_tray == null:
		return false
	if _modal_backdrop != null and _modal_backdrop.visible:
		return false
	return not AdManager.is_showing()


## Rekor kovalanırken reklam araya girmesin; ama rekor %10 aşıldıktan sonra koruma biter.
## (Eskiden rekorun %85'ine gelen oyuncu o oyunda bir daha hiç reklam görmüyordu.)
func _is_record_chase() -> bool:
	return _record_zone_active and current_score <= int(float(_run_initial_best) * 1.10)


func _maybe_mid_game_ad(protected_moment: bool = false) -> void:
	if not _is_actively_playing():
		return
	piece_tray.set_interaction_locked(true)
	var shown: bool = AdManager.try_mid_game_break(func() -> void:
		if is_instance_valid(piece_tray) and not session_ended and not is_paused:
			piece_tray.set_interaction_locked(false)
		_update_booster_buttons()
	, protected_moment)
	if not shown:
		piece_tray.set_interaction_locked(false)


func _check_victory_or_moves() -> void:
	if session_ended:
		return
	var is_endless: bool = GameState.active_mode in [
		GameState.PlayMode.MODE_NORMAL_ENDLESS,
		GameState.PlayMode.MODE_SPECIAL_ENDLESS
	]
	if not is_endless and _tut_step < 0:
		if goals_met():
			_trigger_stage_clear()
			return
		if moves_ran_out():
			_begin_game_over_sequence()
			return
	piece_tray.check_moves_still_possible()


var _game_over_pending: bool = false


func _begin_game_over_sequence() -> void:
	if session_ended or _game_over_pending:
		return
	if DisplayServer.get_name() == "headless":
		_trigger_game_over()
		return
	_game_over_pending = true
	piece_tray.set_interaction_locked(true)
	# Block Blast tarzı oyun sonu perde kapanışı: taşlar satır satır grileşir, ardından sonuç penceresi açılır
	var gray_col := Color(0.58, 0.60, 0.64, 0.92)
	var tw := create_tween()
	if grid_board != null and is_instance_valid(grid_board):
		if grid_board.has_method("play_game_over_curtain") and not JuicyEffectsManager.reduced_motion():
			grid_board.play_game_over_curtain()
		tw.set_parallel(true)
		tw.tween_property(grid_board, "modulate", gray_col, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if not JuicyEffectsManager.reduced_motion():
			JuicyEffectsManager.shake(4.0, 0.22)
	if piece_tray != null and is_instance_valid(piece_tray):
		tw.tween_property(piece_tray, "modulate", gray_col, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(0.42)
	tw.chain().tween_callback(func() -> void:
		_game_over_pending = false
		if not session_ended:
			_trigger_game_over()
	)


## Hamle sınırı (Macera 30+): 0 = sınır yok.
func move_limit() -> int:
	var lim: int = int(level_config.get("move_limit", 0))
	return 0 if lim <= 0 else lim + _extra_moves


func moves_ran_out() -> bool:
	var lim: int = move_limit()
	return lim > 0 and moves_used >= lim


func _on_no_moves_remaining() -> void:
	if session_ended:
		return
	var is_endless: bool = GameState.active_mode in [
		GameState.PlayMode.MODE_NORMAL_ENDLESS,
		GameState.PlayMode.MODE_SPECIAL_ENDLESS
	]
	if not is_endless and goals_met():
		_trigger_stage_clear()
		return

	_begin_game_over_sequence()


## Macera/Günlük: tüm hedefler (puan, satır, mücevher; eski kayıtlarda engel) tamam mı?
func goals_met() -> bool:
	return current_score >= target_score and lines_done >= target_lines \
		and gems_collected >= target_gems and broken_obstacles >= target_obstacles


## Toplanan mücevherler sayılır ve hedef yazısına uçar.
func _collect_gems(summary: Dictionary) -> void:
	var g: int = int(summary.get("gems_collected", 0))
	if g <= 0:
		return
	gems_collected += g
	AudioManager.play_gem_collect()
	if _goal_info_lbl != null and _goal_info_lbl.visible:
		var to_p: Vector2 = _goal_info_lbl.global_position + _goal_info_lbl.size * 0.5
		for gp in summary.get("gem_globals", []):
			JuicyEffectsManager.fly_orbs_to(gp, to_p, Color("#FBBF24"), 3, Callable())


## HUD hedef satırı parçaları: "Hedef 1200 · Satır 4/12 · Mücevher 2/8"
func _goal_parts() -> Array:
	var parts: Array = []
	if target_score > 0:
		parts.append(ThemeManager.localize("Hedef %d") % target_score)
	if target_lines > 0:
		parts.append(ThemeManager.localize("Satır %d/%d") % [mini(lines_done, target_lines), target_lines])
	if target_gems > 0:
		parts.append(ThemeManager.localize("Mücevher %d/%d") % [mini(gems_collected, target_gems), target_gems])
	if target_obstacles > 0:
		parts.append(ThemeManager.localize("Engel %d/%d") % [mini(broken_obstacles, target_obstacles), target_obstacles])
	return parts


## Hedeflerin ortalama tamamlanma oranı (0..1)
func _goal_ratio() -> float:
	var ratios: Array[float] = []
	if target_score > 0:
		ratios.append(clampf(float(current_score) / float(target_score), 0.0, 1.0))
	if target_lines > 0:
		ratios.append(clampf(float(lines_done) / float(target_lines), 0.0, 1.0))
	if target_gems > 0:
		ratios.append(clampf(float(gems_collected) / float(target_gems), 0.0, 1.0))
	if target_obstacles > 0:
		ratios.append(clampf(float(broken_obstacles) / float(target_obstacles), 0.0, 1.0))
	if ratios.is_empty():
		return 0.0
	var t: float = 0.0
	for r in ratios:
		t += r
	return t / float(ratios.size())


func _refresh_hud(_last_combo: float = 1.0, _last_streak_mult: float = 1.0) -> void:
	match GameState.active_mode:
		GameState.PlayMode.MODE_NORMAL_ENDLESS:
			_best_val_lbl.text = str(maxi(GameState.best_normal_endless, current_score))
			_title_lbl.text = ""
			_goal_info_lbl.text = ""
			_goal_info_lbl.visible = false
			_progress_bar_canvas.visible = false
		GameState.PlayMode.MODE_SPECIAL_ENDLESS:
			_best_val_lbl.text = str(maxi(GameState.best_special_endless, current_score))
			_title_lbl.text = ThemeManager.localize("ÖZEL ∞")
			_goal_info_lbl.text = ""
			_goal_info_lbl.visible = false
			_progress_bar_canvas.visible = false
		_:
			_best_val_lbl.text = str(maxi(_run_initial_best, current_score))
			_title_lbl.text = ThemeManager.localize(str(level_config.get("title", "MACERA")))
			var parts: Array = _goal_parts()
			var hint: String = _star_moves_hint()
			if hint != "":
				parts.append(hint)
			_goal_info_lbl.text = " · ".join(parts)
			_goal_info_lbl.visible = true
			_progress_bar_canvas.visible = true

	if _moves_lbl != null:
		var lim: int = move_limit()
		_moves_lbl.visible = _goal_info_lbl.visible and lim > 0
		if _moves_lbl.visible:
			var left_n: int = maxi(0, lim - moves_used)
			_moves_lbl.text = ThemeManager.localize("Kalan hamle %d") % left_n
			_moves_lbl.add_theme_color_override("font_color", (Color("#AA1827") if ThemeManager.is_light_theme() else Color("#FF9292")) if left_n <= 5 else ThemeManager.get_color("text_main"))
	_progress_bar_canvas.queue_redraw()


func _draw_goal_progress_bar() -> void:
	var td: Dictionary = ThemeManager.get_theme_data()
	var sz: Vector2 = _progress_bar_canvas.size
	var full_r := Rect2(Vector2.ZERO, sz)
	_progress_bar_canvas.draw_rect(full_r, td["card_dark"], true)

	var ratio: float = 0.0
	if GameState.active_mode == GameState.PlayMode.MODE_NORMAL_ENDLESS:
		var denom: float = maxf(500.0, float(maxi(GameState.best_normal_endless, 1000)))
		ratio = clampf(float(current_score) / denom, 0.0, 1.0)
	elif GameState.active_mode == GameState.PlayMode.MODE_SPECIAL_ENDLESS:
		var denom_s: float = maxf(800.0, float(maxi(GameState.best_special_endless, 1500)))
		ratio = clampf(float(current_score) / denom_s, 0.0, 1.0)
	else:
		ratio = _goal_ratio()

	if ratio > 0.0:
		var fill_r := Rect2(Vector2(2, 2), Vector2(maxf(4.0, (sz.x - 4.0) * ratio), sz.y - 4.0))
		var gold_c: Color = td["border_gold"]
		_progress_bar_canvas.draw_rect(fill_r, gold_c.lerp(Color("#34D399"), ratio), true)
	_progress_bar_canvas.draw_rect(full_r, td["border_stone"], false, 1.5)


## HUD'da hangi yıldız için kaç hamle kaldığı: "★★★ için 8/116 hamle"
func _star_moves_hint() -> String:
	var sm: Array = level_config.get("star_moves", [])
	if sm.size() < 2 or _tut_step >= 0:
		return ""
	if move_limit() > 0:
		# Kalan hamle zaten ayrı satırda: yıldız ipucu kısa (iki ayrı hamle sayacı kafa karıştırmasın).
		if moves_used <= int(sm[0]):
			return "★★★ ≤ %d" % int(sm[0])
		if moves_used <= int(sm[1]):
			return "★★ ≤ %d" % int(sm[1])
		return ""
	if moves_used <= int(sm[0]):
		return ThemeManager.localize("★★★ için %d/%d hamle") % [moves_used, int(sm[0])]
	if moves_used <= int(sm[1]):
		return ThemeManager.localize("★★ için %d/%d hamle") % [moves_used, int(sm[1])]
	return ""


func _compute_earned_stars() -> int:
	# Macera/Günlük: yıldız hamle sayısına göre (az hamlede bitiren 3 yıldız alır)
	var sm: Array = level_config.get("star_moves", [])
	if sm.size() >= 2:
		if moves_used <= int(sm[0]):
			return 3
		if moves_used <= int(sm[1]):
			return 2
		return 1
	var thresholds: Array = level_config.get("star_thresholds", [target_score, int(target_score * 1.35), int(target_score * 1.75)])
	var stars: int = 1
	if thresholds.size() >= 2 and current_score >= int(thresholds[1]):
		stars = 2
	if thresholds.size() >= 3 and current_score >= int(thresholds[2]):
		stars = 3
	return stars


func _trigger_stage_clear() -> void:
	AnalyticsManager.log_event("stage_cleared", {"mode": int(GameState.active_mode), "stage": GameState.selected_stage, "score": current_score})
	session_ended = true
	_offer_shown = false
	_offer_taken = false
	BoardSaveManager.clear_saved_run(int(GameState.active_mode), GameState.selected_stage)
	grid_board.set_booster_targeting("")
	piece_tray.set_rotate_targeting(false)
	piece_tray.set_interaction_locked(true)
	AudioManager.play_all_clear()

	var stars: int = _compute_earned_stars()
	var reward_info: Dictionary = {}
	if GameState.active_mode == GameState.PlayMode.CAMPAIGN:
		reward_info = GameState.record_campaign_victory(int(level_config["stage"]), current_score, stars, _paid_coins_this_run, _paid_lp_this_run)
	elif GameState.active_mode == GameState.PlayMode.DAILY_MOSAIC:
		reward_info = GameState.record_daily_victory(current_score, _paid_coins_this_run, _paid_lp_this_run)

	# Battle Pass XP (bugün zaten bitirilmiş günlük tekrar oynanınca ödül verilmez)
	var first_daily: bool = bool(reward_info.get("first_clear_today", false))
	var daily_already_claimed: bool = (GameState.active_mode == GameState.PlayMode.DAILY_MOSAIC and not first_daily)
	var campaign_new: bool = bool(reward_info.get("first_clear", false)) or bool(reward_info.get("improved", false))
	var counts_as_win: bool = (GameState.active_mode == GameState.PlayMode.CAMPAIGN and campaign_new) or first_daily
	var prev_rewarded: int = _rewarded_score
	var xp_gain: int = 0 if daily_already_claimed else BattlePass.award_game_xp(current_score, counts_as_win, stars, first_daily, prev_rewarded)
	_rewarded_score = current_score
	_paid_coins_this_run += int(reward_info.get("coin_gain", 0))
	_paid_lp_this_run += int(reward_info.get("league_gain", 0))

	_clear_modal_children()
	_modal_backdrop.visible = true
	if _modal_backdrop.get_child_count() > 0 and _modal_backdrop.get_child(0).get_child_count() > 0:
		ThemeManager.animate_modal_open(_modal_backdrop.get_child(0).get_child(0) as Control, _modal_backdrop)

	_modal_box.add_child(ThemeManager.make_title("ZAFER!", 48, "gold_light"))
	_modal_box.add_child(_make_victory_stars(stars))
	_modal_box.add_child(ThemeManager.make_label("%d" % current_score, 36, "text_main", true))
	if daily_already_claimed:
		_modal_box.add_child(ThemeManager.make_label("Antrenman: ödül yok", 22, "text_dim", true))
	else:
		var vrow: HBoxContainer = _make_reward_row(int(reward_info.get("coin_gain", 0)), int(reward_info.get("league_gain", 0)), xp_gain)
		if vrow.get_child_count() > 0:
			_modal_box.add_child(vrow)

	var was_counted: bool = _quest_game_counted
	if not _quest_game_counted:
		DailyQuests.report("games", 1)
		_quest_game_counted = true
	DailyQuests.report("score_game", current_score)
	if GameState.active_mode in [GameState.PlayMode.MODE_NORMAL_ENDLESS, GameState.PlayMode.MODE_SPECIAL_ENDLESS]:
		DailyQuests.report("endless_score", maxi(0, current_score - prev_rewarded))
	GameState.record_game_finished_stat(current_score, was_counted, prev_rewarded)
	if GameState.active_mode == GameState.PlayMode.CAMPAIGN:
		DailyQuests.report("stage_win", 1)

	if GameState.active_mode == GameState.PlayMode.DAILY_MOSAIC:
		DailyQuests.report("daily", 1)
		_modal_box.add_child(ThemeManager.make_label("%d GÜNLÜK SERİ" % GameState.daily_streak, 24, "gold_light", true))
		_modal_mosaic_strip = Control.new()
		_modal_mosaic_strip.custom_minimum_size = Vector2(0, 66)
		_modal_mosaic_strip.draw.connect(_draw_modal_mosaic_board)
		_modal_box.add_child(_modal_mosaic_strip)
	_modal_box.add_child(_make_score_share_row(true, stars))

	if GameState.active_mode == GameState.PlayMode.CAMPAIGN and int(level_config["stage"]) < GameState.MAX_CAMPAIGN_STAGE:
		var next_stage: int = int(level_config["stage"]) + 1
		var next_btn := ThemeManager.make_button("MACERA %d" % next_stage, 28, "gold", 16, "play")
		next_btn.custom_minimum_size = Vector2(0, 84)
		next_btn.pressed.connect(func() -> void:
			AudioManager.play_pickup()
			AdManager.on_game_end_continue(func() -> void:
				GameState.selected_stage = next_stage
				GameState.campaign_page = int((next_stage - 1) / 20)
				_start_configured_level(true)
			, _declined_offer())
		)
		_modal_box.add_child(next_btn)

	# Grup 14: 2X ALTIN asıl butonun (SONRAKİ) altında, ikincil
	if not daily_already_claimed:
		_add_double_coins_button(int(reward_info.get("coin_gain", 0)))

	var replay_btn := ThemeManager.make_button("TEKRAR", 24, "stone", 16, "refresh")
	replay_btn.custom_minimum_size = Vector2(0, 72)
	replay_btn.pressed.connect(func() -> void:
		AudioManager.play_pickup()
		AdManager.on_game_end_continue(func() -> void: _start_configured_level(true), _declined_offer())
	)
	_modal_box.add_child(replay_btn)

	var menu_btn := ThemeManager.make_button("ANA MENÜ", 18, "stone")
	menu_btn.custom_minimum_size = Vector2(0, 50)
	menu_btn.pressed.connect(func() -> void:
		AudioManager.play_pickup()
		AdManager.on_game_end_continue(func() -> void: ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn"), _declined_offer())
	)
	_modal_box.add_child(menu_btn)


func _trigger_game_over() -> void:
	session_ended = true
	_offer_shown = false
	_offer_taken = false
	BoardSaveManager.clear_saved_run(int(GameState.active_mode), GameState.selected_stage)
	grid_board.set_booster_targeting("")
	piece_tray.set_rotate_targeting(false)
	piece_tray.set_interaction_locked(true)
	AudioManager.play_game_over()

	var res: Dictionary = {}
	var prev_rewarded: int = _rewarded_score
	var daily_already_claimed: bool = (GameState.active_mode == GameState.PlayMode.DAILY_MOSAIC and GameState.is_daily_completed_today())
	if GameState.active_mode == GameState.PlayMode.MODE_NORMAL_ENDLESS:
		res = GameState.record_endless_run(current_score, false, prev_rewarded)
	elif GameState.active_mode == GameState.PlayMode.MODE_SPECIAL_ENDLESS:
		res = GameState.record_endless_run(current_score, true, prev_rewarded)
	elif daily_already_claimed:
		res = {"league_gain": 0, "coin_gain": 0}
	else:
		res = GameState.record_failed_attempt_points(current_score, prev_rewarded)
	var xp_gain: int = 0 if daily_already_claimed else BattlePass.award_game_xp(current_score, false, 0, false, prev_rewarded)
	_rewarded_score = current_score
	var was_counted: bool = _quest_game_counted
	if not _quest_game_counted:
		DailyQuests.report("games", 1)
		_quest_game_counted = true
	DailyQuests.report("score_game", current_score)
	if GameState.active_mode in [GameState.PlayMode.MODE_NORMAL_ENDLESS, GameState.PlayMode.MODE_SPECIAL_ENDLESS]:
		DailyQuests.report("endless_score", maxi(0, current_score - prev_rewarded))
	GameState.record_game_finished_stat(current_score, was_counted, prev_rewarded)

	var lp_gain: int = int(res.get("league_gain", 0))
	var coin_gain: int = int(res.get("coin_gain", 0))
	_paid_coins_this_run += coin_gain
	_paid_lp_this_run += lp_gain
	var new_record: bool = bool(res.get("new_best", false))

	_clear_modal_children()
	_modal_backdrop.visible = true
	if _modal_backdrop.get_child_count() > 0 and _modal_backdrop.get_child(0).get_child_count() > 0:
		ThemeManager.animate_modal_open(_modal_backdrop.get_child(0).get_child(0) as Control, _modal_backdrop)

	var is_goal_mode: bool = GameState.active_mode in [GameState.PlayMode.CAMPAIGN, GameState.PlayMode.DAILY_MOSAIC]
	var score_left: int = maxi(0, target_score - current_score)
	var obs_left: int = maxi(0, target_obstacles - broken_obstacles)
	var lines_left: int = maxi(0, target_lines - lines_done)
	var gems_left: int = maxi(0, target_gems - gems_collected)
	var close_to_goal: bool = is_goal_mode and _goal_ratio() >= 0.70
	var out_of_moves: bool = is_goal_mode and moves_ran_out()
	var lose_title: String = "YENİ REKOR!" if new_record else (("HAMLELER BİTTİ" if out_of_moves else ("ÇOK YAKLAŞTIN!" if close_to_goal else "BÖLÜM BİTMEDİ")) if is_goal_mode else "HAMLE YOK")
	var title_col: Variant = "gold_light" if (new_record or close_to_goal) else (Color("#C2410C") if ThemeManager.is_light_theme() else Color("#FCA5A5"))

	_modal_box.add_child(ThemeManager.make_title(lose_title, 42, title_col))
	_modal_box.add_child(ThemeManager.make_label("%d" % current_score, 84, "text_main", true))

	# Macera / Günlük kaybında hedefe ne kadar kaldığını göster
	if is_goal_mode and (score_left > 0 or obs_left > 0 or lines_left > 0 or gems_left > 0):
		_modal_box.add_child(_make_goal_gap_box(score_left, obs_left, lines_left, gems_left))

	# Rekora ne kadar kaldığını göster (revive için en güçlü motivasyon)
	var best_now: int = _run_initial_best
	if not is_goal_mode and not new_record and best_now > 0 and current_score < best_now:
		_modal_box.add_child(_make_record_gap_box(current_score, best_now))

	if daily_already_claimed:
		_modal_box.add_child(ThemeManager.make_label("Antrenman: ödül yok", 22, "text_dim", true))
	else:
		var lrow: HBoxContainer = _make_reward_row(coin_gain, lp_gain, xp_gain)
		if lrow.get_child_count() > 0:
			_modal_box.add_child(lrow)

	# Tek Seferlik İkinci Şans (Revive): SADECE ödüllü reklamla. Altınla veya
	# NO ADS/VIP ile ücretsiz alınamaz.
	if not _revive_used:
		_offer_shown = true
		var revive_btn := ThemeManager.make_button(ThemeManager.localize("REKLAM İZLE & +%d HAMLE") % LevelGenerator.REVIVE_EXTRA_MOVES if out_of_moves else "REKLAM İZLE & DEVAM ET", 28, "amber_solid", 18, "video")
		revive_btn.custom_minimum_size = Vector2(0, 100)
		revive_btn.pressed.connect(func() -> void:
			revive_btn.disabled = true
			AdManager.show_rewarded("revive", func(completed: bool) -> void:
				if completed:
					_offer_taken = true
					revive_game()
				elif is_instance_valid(revive_btn):
					revive_btn.disabled = false
			)
		)
		_modal_box.add_child(revive_btn)

	var retry_btn := ThemeManager.make_button("TEKRAR", 28, "emerald", 18, "refresh")
	retry_btn.custom_minimum_size = Vector2(0, 88)
	retry_btn.pressed.connect(func() -> void:
		AudioManager.play_pickup()
		AnalyticsManager.log_event("instant_replay")
		AdManager.on_game_end_continue(func() -> void: _start_configured_level(true), _declined_offer())
	)
	_modal_box.add_child(retry_btn)
	_modal_box.add_child(_make_score_share_row(false, 0))
	# Grup 14: 2X ALTIN asıl butonun (TEKRAR) altında, ikincil
	if not daily_already_claimed:
		_add_double_coins_button(coin_gain)
	AnalyticsManager.log_event("game_over", {
		"score": current_score,
		"new_best": new_record,
		"revive_continuation": was_counted,
		"prev_score": prev_rewarded
	})

	var menu_btn := ThemeManager.make_button("ANA MENÜ", 18, "stone")
	menu_btn.custom_minimum_size = Vector2(0, 50)
	menu_btn.pressed.connect(func() -> void:
		AudioManager.play_pickup()
		AdManager.on_game_end_continue(func() -> void: ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn"), _declined_offer())
	)
	_modal_box.add_child(menu_btn)


func revive_game() -> void:
	if _revive_used:
		return
	_revive_used = true
	AnalyticsManager.log_event("revive_used")
	session_ended = false
	_game_over_pending = false
	if grid_board != null and is_instance_valid(grid_board):
		grid_board.modulate = Color.WHITE
		grid_board.reset_game_over_curtain()
	if piece_tray != null and is_instance_valid(piece_tray):
		piece_tray.modulate = Color.WHITE
	_hide_modal()
	# Hamle sınırı dolduysa ek hamle verilir (tahta da açılır).
	if moves_ran_out():
		_extra_moves += LevelGenerator.REVIVE_EXTRA_MOVES
	grid_board.clear_densest_area(1)
	piece_tray.set_interaction_locked(false)
	piece_tray.refill_tray(true)
	_refresh_hud()
	save_current_progress()


func _open_pause_modal() -> void:
	AudioManager.play_pickup()
	grid_board.set_booster_targeting("")
	piece_tray.set_rotate_targeting(false)
	_update_booster_buttons()
	piece_tray.set_interaction_locked(true)

	_clear_modal_children()
	_modal_backdrop.visible = true
	if _modal_backdrop.get_child_count() > 0 and _modal_backdrop.get_child(0).get_child_count() > 0:
		ThemeManager.animate_modal_open(_modal_backdrop.get_child(0).get_child(0) as Control, _modal_backdrop)

	var sequence_items: Array[Control] = []

	# Başlık + sağ üstte büyük kapatma butonu
	var header_hb := HBoxContainer.new()
	header_hb.add_theme_constant_override("separation", 12)
	var title_lbl := ThemeManager.make_title("DURAKLATILDI", 44, "gold_light", false)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_hb.add_child(title_lbl)

	var close_btn := ThemeManager.make_button("", 26, "stone", 16, "close")
	close_btn.custom_minimum_size = Vector2(64, 64)
	close_btn.pressed.connect(toggle_pause)
	header_hb.add_child(close_btn)
	_modal_box.add_child(header_hb)
	sequence_items.append(header_hb)

	# 1) Büyük birincil buton: DEVAM ET
	var resume_btn := ThemeManager.make_button("DEVAM ET", 32, "gold", 20, "play")
	resume_btn.custom_minimum_size = Vector2(0, 88)
	resume_btn.pressed.connect(toggle_pause)
	_modal_box.add_child(resume_btn)
	sequence_items.append(resume_btn)

	# 1b) Tek dokunuşla hızlı eylemler: YENİDEN BAŞLA + ANA MENÜ (2 katman alta gizlenmez!)
	var quick_row := HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 12)
	var quick_restart_btn := ThemeManager.make_button("YENİDEN BAŞLA", 22, "emerald", 16, "refresh")
	quick_restart_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_restart_btn.custom_minimum_size = Vector2(0, 74)
	quick_restart_btn.pressed.connect(func() -> void:
		AudioManager.play_pickup()
		_start_configured_level(true)
	)
	quick_row.add_child(quick_restart_btn)
	var quick_menu_btn := ThemeManager.make_button("ANA MENÜ", 22, "stone", 16, "back")
	quick_menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_menu_btn.custom_minimum_size = Vector2(0, 74)
	quick_menu_btn.pressed.connect(func() -> void:
		save_current_progress()
		AudioManager.play_pickup()
		AdManager.on_game_end_continue(func() -> void: ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn"), false)
	)
	quick_row.add_child(quick_menu_btn)
	_modal_box.add_child(quick_row)
	sequence_items.append(quick_row)

	# Akordeon durumları (aynı anda sadece bir bölüm açık kalır — gözü yormaz)
	var open_section: Array = [""]
	var section_headers: Dictionary = {}
	var section_drawers: Dictionary = {}
	var section_titles: Dictionary = {
		"audio": "SES AYARLARI",
		"gameplay": "OYNANIŞ"
	}

	var toggle_section := func(key: String) -> void:
		AudioManager.play_ui_click()
		var will_open: bool = (str(open_section[0]) != key)
		open_section[0] = key if will_open else ""
		for k in section_headers.keys():
			var is_active: bool = (str(open_section[0]) == k)
			var hdr: Button = section_headers[k]
			var drw: PanelContainer = section_drawers[k]
			hdr.text = ThemeManager.localize("%s   %s" % [str(section_titles[k]), "▴" if is_active else "▾"])
			drw.visible = is_active
			if is_active:
				_animate_vertical_sequence(drw.get_child(0).get_children())

	# 2) Açılır sekme: SES AYARLARI
	var audio_btn := ThemeManager.make_button("SES AYARLARI   ▾", 26, "stone", 18, "sound")
	audio_btn.custom_minimum_size = Vector2(0, 82)
	_modal_box.add_child(audio_btn)
	sequence_items.append(audio_btn)
	section_headers["audio"] = audio_btn

	var audio_drawer := _make_inset_box()
	audio_drawer.visible = false
	var audio_vb := VBoxContainer.new()
	audio_vb.add_theme_constant_override("separation", 14)

	var mus_btn := _make_setting_toggle_row("MÜZİK", not AudioManager.music_muted)
	mus_btn.pressed.connect(func() -> void:
		AudioManager.toggle_music()
		_update_setting_toggle_row(mus_btn, "MÜZİK", not AudioManager.music_muted)
	)
	audio_vb.add_child(mus_btn)

	var snd_btn := _make_setting_toggle_row("BLOK KOYMA EFEKTLERİ", not AudioManager.block_sfx_muted)
	snd_btn.pressed.connect(func() -> void:
		AudioManager.toggle_block_sfx()
		_update_setting_toggle_row(snd_btn, "BLOK KOYMA EFEKTLERİ", not AudioManager.block_sfx_muted)
	)
	audio_vb.add_child(snd_btn)

	var hap_btn := _make_setting_toggle_row("TİTREŞİM", not AudioManager.haptics_muted)
	hap_btn.pressed.connect(func() -> void:
		toggle_haptics()
		_update_setting_toggle_row(hap_btn, "TİTREŞİM", not AudioManager.haptics_muted)
	)
	audio_vb.add_child(hap_btn)

	audio_drawer.add_child(audio_vb)
	_modal_box.add_child(audio_drawer)
	section_drawers["audio"] = audio_drawer
	audio_btn.pressed.connect(func() -> void: toggle_section.call("audio"))

	# 3) Açılır sekme: OYNANIŞ
	var gameplay_btn := ThemeManager.make_button("OYNANIŞ   ▾", 26, "stone", 18, "palette")
	gameplay_btn.custom_minimum_size = Vector2(0, 82)
	_modal_box.add_child(gameplay_btn)
	sequence_items.append(gameplay_btn)
	section_headers["gameplay"] = gameplay_btn

	var gameplay_drawer := _make_inset_box()
	gameplay_drawer.visible = false
	var gameplay_vb := VBoxContainer.new()
	gameplay_vb.add_theme_constant_override("separation", 14)

	var cb_btn := _make_setting_toggle_row("RENK KÖRÜ MODU", ThemeManager.colorblind_mode)
	cb_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		var cb_on: bool = ThemeManager.toggle_colorblind_mode()
		_update_setting_toggle_row(cb_btn, "RENK KÖRÜ MODU", cb_on)
	)
	gameplay_vb.add_child(cb_btn)

	var rm_btn := _make_setting_toggle_row("AZ HAREKET", ThemeManager.reduced_motion)
	rm_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		var rm_on: bool = ThemeManager.toggle_reduced_motion()
		_update_setting_toggle_row(rm_btn, "AZ HAREKET", rm_on)
	)
	gameplay_vb.add_child(rm_btn)

	var shop_btn := ThemeManager.make_button("PAZAR", 24, "amber_solid", 16, "shop")
	shop_btn.custom_minimum_size = Vector2(0, 74)
	shop_btn.pressed.connect(func() -> void:
		toggle_pause()
		_open_shop_overlay()
	)
	gameplay_vb.add_child(shop_btn)

	if GameState.active_mode == GameState.PlayMode.CAMPAIGN:
		var map_btn := ThemeManager.make_button("BÖLÜM HARİTASI", 24, "stone", 16, "map")
		map_btn.custom_minimum_size = Vector2(0, 74)
		map_btn.pressed.connect(func() -> void:
			save_current_progress()
			AudioManager.play_pickup()
			ThemeManager.change_scene_smooth("res://scenes/CampaignMap.tscn")
		)
		gameplay_vb.add_child(map_btn)

	gameplay_drawer.add_child(gameplay_vb)
	_modal_box.add_child(gameplay_drawer)
	section_drawers["gameplay"] = gameplay_drawer
	gameplay_btn.pressed.connect(func() -> void: toggle_section.call("gameplay"))

	_animate_vertical_sequence(sequence_items)


func _animate_vertical_sequence(items: Array) -> void:
	if JuicyEffectsManager.reduced_motion():
		return
	for i in range(items.size()):
		var ctrl := items[i] as Control
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		ctrl.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(float(i) * 0.045)
		tw.tween_property(ctrl, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _make_setting_toggle_row(label_txt: String, is_on: bool) -> Button:
	var btn := ThemeManager.make_button("", 24, "emerald" if is_on else "stone", 16)
	btn.custom_minimum_size = Vector2(0, 74)
	_update_setting_toggle_row(btn, label_txt, is_on)
	return btn


func _update_setting_toggle_row(btn: Button, label_txt: String, is_on: bool) -> void:
	var sample := ThemeManager.make_button("", 24, "emerald" if is_on else "stone", 16)
	for st in ["normal", "hover", "pressed", "disabled"]:
		btn.add_theme_stylebox_override(st, sample.get_theme_stylebox(st))
	sample.free()
	btn.text = ThemeManager.localize("%s   ·   %s" % [label_txt, "AÇIK" if is_on else "KAPALI"])
	btn.modulate = Color(1.0, 1.0, 1.0, 1.0) if is_on else Color(0.82, 0.86, 0.84, 0.92)


func _draw_modal_mosaic_board() -> void:
	if _modal_mosaic_strip == null:
		return
	var td: Dictionary = ThemeManager.get_theme_data()
	var w: float = _modal_mosaic_strip.size.x
	var gap: float = 8.0
	var tile_w: float = minf(62.0, (w - gap * 6.0) / 7.0)
	var start_x: float = (w - (tile_w * 7.0 + gap * 6.0)) * 0.5
	var today_idx: int = GameState.get_today_weekday_index()
	var pulse: float = 0.5 + 0.5 * sin(_modal_pulse * 6.5)
	var font: Font = ThemeDB.fallback_font

	for i in range(7):
		var x: float = start_x + float(i) * (tile_w + gap)
		var r := Rect2(Vector2(x, 4.0), Vector2(tile_w, 42.0))
		var lit: bool = GameState.mosaic_week_days[i]
		if lit:
			var pals: Array = ["jade", "amber", "amethyst", "ruby", "sapphire", "jade", "amber"]
			PieceLibrary.draw_relic_tile(_modal_mosaic_strip, r, str(pals[i]), i, 1.0, (0.7 + 0.3 * pulse) if i == today_idx else 0.35)
		else:
			_modal_mosaic_strip.draw_rect(r, td["card_dark"], true)
			_modal_mosaic_strip.draw_rect(r, td["border_stone"], false, 1.4)

		if font != null:
			_modal_mosaic_strip.draw_string(
				font,
				Vector2(x, 62.0),
				str((DAY_LETTERS if ThemeManager.lang == "tr" else DAY_LETTERS_EN)[i]),
				HORIZONTAL_ALIGNMENT_CENTER,
				tile_w,
				13,
				td["gold_light"] if i == today_idx else td["text_dim"]
			)


## Oyun sonu ödül kutuları: ALTIN · LP · XP
func _make_reward_row(coin_gain: int, lp_gain: int, xp_gain: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for item in [[coin_gain, "ALTIN", ThemeManager.get_color("gold_light")], [lp_gain, "LP", Color("#C084FC")], [xp_gain, "XP", Color("#34D399")]]:
		if int(item[0]) <= 0:
			continue  # Grup 14: 0 kazanılan kutu gösterilmez ("+0" boş görünüyordu)
		var box := _make_inset_box()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 0)
		vb.add_child(ThemeManager.make_label("+%d" % int(item[0]), 30, item[2], true))
		vb.add_child(ThemeManager.make_label(str(item[1]), 16, "text_dim", true))
		box.add_child(vb)
		row.add_child(box)
	return row


## Macera/Günlük kaybı: "Hedefe X puan kaldı" + ilerleme çubuğu
func _make_goal_gap_box(score_left: int, obs_left: int, lines_left: int = 0, gems_left: int = 0) -> PanelContainer:
	var box := _make_inset_box()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	var gaps: Array = []
	if score_left > 0:
		gaps.append(ThemeManager.localize("%d puan") % score_left)
	if lines_left > 0:
		gaps.append(ThemeManager.localize("%d satır") % lines_left)
	if gems_left > 0:
		gaps.append(ThemeManager.localize("%d mücevher") % gems_left)
	if obs_left > 0:
		gaps.append(ThemeManager.localize("%d engel") % obs_left)
	var gap_txt: String = ThemeManager.localize("Hedefe kalan: %s") % " · ".join(gaps)
	var hb := HBoxContainer.new()
	var l1 := ThemeManager.make_label(gap_txt, 24, "gold_light")
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hb.add_child(l1)
	if target_score > 0:
		hb.add_child(ThemeManager.make_label(ThemeManager.localize("Hedef %d") % target_score, 18, "text_dim"))
	vb.add_child(hb)
	if target_score > 0 or target_lines > 0 or target_gems > 0:
		var bar := ProgressBar.new()
		bar.max_value = 100
		bar.value = int(round(_goal_ratio() * 100.0))
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 16)
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = ThemeManager.get_color("bg_deep")
		bg_sb.border_color = ThemeManager.get_color("border_stone")
		bg_sb.set_border_width_all(1)
		bg_sb.set_corner_radius_all(4)
		var fill_sb := StyleBoxFlat.new()
		fill_sb.bg_color = Color("#F59E0B")
		fill_sb.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", bg_sb)
		bar.add_theme_stylebox_override("fill", fill_sb)
		vb.add_child(bar)
	box.add_child(vb)
	return box


## "Rekora X puan kaldı" + ilerleme çubuğu
func _make_record_gap_box(score: int, best: int) -> PanelContainer:
	var box := _make_inset_box()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	var hb := HBoxContainer.new()
	var l1 := ThemeManager.make_label("Rekora %d puan kaldı" % (best - score), 26, "gold_light")
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l1)
	hb.add_child(ThemeManager.make_label("Rekor %d" % best, 18, "text_dim"))
	vb.add_child(hb)
	var bar := ProgressBar.new()
	bar.max_value = best
	bar.value = score
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 16)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = ThemeManager.get_color("bg_deep")
	bg_sb.border_color = ThemeManager.get_color("border_stone")
	bg_sb.set_border_width_all(1)
	bg_sb.set_corner_radius_all(4)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("#F59E0B")
	fill_sb.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	vb.add_child(bar)
	box.add_child(vb)
	return box


func _make_inset_box() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeManager.get_color("card_dark")
	sb.border_color = ThemeManager.get_color("border_stone")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	return p


func _clear_modal_children() -> void:
	_modal_mosaic_strip = null
	for ch in _modal_box.get_children():
		ch.queue_free()


func _hide_modal() -> void:
	_clear_modal_children()
	_modal_backdrop.visible = false


# --- ADIMLI ÖĞRETİCİ (Bölüm 1) ---

func _start_tutorial_step(idx: int) -> void:
	if session_ended or idx >= _tut_steps.size():
		return
	_tut_step = idx
	var st: Dictionary = _tut_steps[idx]
	AnalyticsManager.log_event("tutorial_step", {"step": idx + 1, "of": _tut_steps.size(), "stage": GameState.selected_stage})
	grid_board.add_tutorial_blocks(st.get("cells", []), "jade")
	grid_board.set_tutorial_cells(st.get("target", []))
	piece_tray.set_scripted_piece(str(st.get("piece", "mono_1")))
	_tutorial_banner.visible = true
	_tutorial_title_lbl.text = ThemeManager.localize("ÖĞRETİCİ") + " · %d / %d" % [idx + 1, _tut_steps.size()]
	_tutorial_tip_lbl.text = ThemeManager.localize(str(st.get("tip", "")))
	_show_tutorial_hand(st.get("target", []))
	_refresh_tutorial_score_visibility()
	save_current_progress()


## Öğretici adımlarında puan gizlenir (rehber puanları sayılmaz; oyuncunun dikkati hedefte kalsın).
## Yer ayrılmış kalır (modulate), böylece öğretici bitince HUD kaymaz.
func _refresh_tutorial_score_visibility() -> void:
	if _score_holder != null and is_instance_valid(_score_holder):
		_score_holder.modulate.a = 0.0 if _tut_step >= 0 else 1.0


## Öğreticiyi kapatır/atlar: zorunlu yerleştirme alanlarını kaldırır ve bölümü normal oynanır hale getirir.
func skip_tutorial() -> void:
	if _tutorial_banner != null:
		_tutorial_banner.visible = false
	if _tut_step < 0:
		return
	AnalyticsManager.log_event("tutorial_skip", {"step": _tut_step + 1, "of": _tut_steps.size(), "stage": GameState.selected_stage})
	_tut_step = -1
	_refresh_tutorial_score_visibility()
	_hide_tutorial_hand()
	grid_board.set_tutorial_cells([])
	if not GameState.tutorial_coins_claimed:
		GameState.tutorial_coins_claimed = true
		GameState.save_game()
	grid_board.import_occupied_cells([])
	if _biome_bg != null and is_instance_valid(_biome_bg):
		_biome_bg.queue_redraw()
	current_score = 0
	displayed_score = 0.0
	moves_used = 0
	lines_done = 0
	gems_collected = 0
	piece_tray.current_moves_hint = 0
	piece_tray.current_score_hint = 0
	grid_board.restore_combo_state(0, 0)
	grid_board.restore_fever_state(0.0, 0)
	_score_val_lbl.text = "0"
	if _score_holder != null:
		_score_holder.queue_redraw()
	_next_booster_score = FREE_BOOSTER_FIRST
	_free_boosters_given = 0
	_triple_line_booster_given = false
	piece_tray.refill_tray()
	_refresh_hud()
	save_current_progress()


func _advance_tutorial(lines: int) -> void:
	if session_ended or _tut_step < 0:
		return
	var st: Dictionary = _tut_steps[_tut_step]
	if lines < int(st.get("need_lines", 1)):
		return
	_hide_tutorial_hand()
	if _tut_step + 1 < _tut_steps.size():
		_start_tutorial_step(_tut_step + 1)
		return
	# Rehber bitti: serbest oyun
	AnalyticsManager.log_event("tutorial_complete", {"steps": _tut_steps.size(), "stage": GameState.selected_stage})
	_tut_step = -1
	_refresh_tutorial_score_visibility()
	grid_board.set_tutorial_cells([])
	if not GameState.tutorial_coins_claimed:
		GameState.tutorial_coins_claimed = true
		GameState.save_game()
	# Rehber puanları (her adımda tahta boşaldığı için büyük bonuslar) sayılmaz: serbest oyun 0'dan başlar
	if _biome_bg != null and is_instance_valid(_biome_bg):
		_biome_bg.queue_redraw()
	current_score = 0
	displayed_score = 0.0
	moves_used = 0
	lines_done = 0
	gems_collected = 0
	piece_tray.current_moves_hint = 0
	piece_tray.current_score_hint = 0
	grid_board.restore_combo_state(0, 0)
	grid_board.restore_fever_state(0.0, 0)
	_score_val_lbl.text = "0"
	if _score_holder != null:
		_score_holder.queue_redraw()
	_next_booster_score = FREE_BOOSTER_FIRST
	_free_boosters_given = 0
	_triple_line_booster_given = false
	_refresh_hud()
	_tutorial_title_lbl.text = ThemeManager.localize("ŞİMDİ SEN OYNA")
	_tutorial_tip_lbl.text = ThemeManager.localize("Parçalar tahtaya sığmazsa oyun biter, tahtayı boş tutmaya çalış.") + " " + ThemeManager.localize("Hedef") + ": " + ", ".join(_goal_parts())
	save_current_progress()


func _draw_pointer_hand(ctrl: Control) -> void:
	var c := Vector2(30.0, 20.0)
	var hc: Color = ThemeManager.get_color("border_gold")
	# Temas noktası yumuşak altın halka
	ctrl.draw_circle(c, 18.0, Color(hc.r, hc.g, hc.b, 0.22))
	ctrl.draw_arc(c, 13.0, 0.0, TAU, 28, Color("#FDE047"), 2.5, true)
	# İşaret parmağı + el silueti (gölge + sıcak krem dolgu + koyu kontur)
	var hand_pts := PackedVector2Array([
		Vector2(26, 16), Vector2(34, 16), Vector2(36, 32),
		Vector2(44, 30), Vector2(48, 35), Vector2(54, 36),
		Vector2(56, 48), Vector2(50, 62), Vector2(28, 62),
		Vector2(18, 48), Vector2(16, 38), Vector2(23, 35), Vector2(25, 39)
	])
	var sh_pts := PackedVector2Array()
	for p in hand_pts:
		sh_pts.append(p + Vector2(2.0, 3.5))
	ctrl.draw_colored_polygon(sh_pts, Color(0.05, 0.08, 0.07, 0.42))
	ctrl.draw_colored_polygon(hand_pts, Color("#FFF7ED"))
	var outline := hand_pts.duplicate()
	outline.append(hand_pts[0])
	ctrl.draw_polyline(outline, Color("#3B2F2F"), 2.4, true)


func _show_tutorial_hand(target: Array) -> void:
	_hide_tutorial_hand()
	if target.is_empty():
		return
	var hand := Control.new()
	hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand.size = Vector2(68, 68)
	hand.z_index = 25
	hand.draw.connect(_draw_pointer_hand.bind(hand))
	add_child(hand)
	_tut_hand = hand
	var tgt := Vector2.ZERO
	for p in target:
		tgt += grid_board.get_cell_global_center(int(p[1]), int(p[0]))
	tgt /= float(target.size())
	var start: Vector2 = piece_tray.get_slot_center_global(1) - Vector2(30.0, 20.0)
	var end: Vector2 = tgt - Vector2(30.0, 20.0)
	if JuicyEffectsManager.reduced_motion():
		hand.position = end
		return
	hand.position = start
	_tut_hand_tween = create_tween().set_loops()
	_tut_hand_tween.tween_property(hand, "modulate:a", 1.0, 0.2)
	_tut_hand_tween.tween_interval(0.25)
	_tut_hand_tween.tween_property(hand, "position", end, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tut_hand_tween.tween_property(hand, "modulate:a", 0.0, 0.3)
	_tut_hand_tween.tween_property(hand, "position", start, 0.01)
	_tut_hand_tween.tween_interval(0.3)


func _hide_tutorial_hand() -> void:
	if _tut_hand_tween != null and _tut_hand_tween.is_valid():
		_tut_hand_tween.kill()
	_tut_hand_tween = null
	if _tut_hand != null and is_instance_valid(_tut_hand):
		_tut_hand.queue_free()
	_tut_hand = null


# --- SONSUZ MOD İLK AÇILIŞ EL REHBERİ ---

func _show_endless_hand_tutorial() -> void:
	if _endless_hand_overlay != null and is_instance_valid(_endless_hand_overlay):
		return
	if session_ended or grid_board == null or piece_tray == null:
		return

	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.z_index = 25
	add_child(overlay)
	_endless_hand_overlay = overlay

	# Alt ipucu bandı (tüm ekran oranlarında tam ortalı)
	var top_center := CenterContainer.new()
	top_center.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	# Tahtanın üst kenarına yaslanır (sabit piksel değil: her ekran oranında tahtayla birlikte)
	var hint_top: float = (get_global_transform().affine_inverse() * grid_board.get_board_global_rect().position).y + 8.0
	top_center.offset_top = hint_top
	top_center.offset_bottom = hint_top + 56.0
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(top_center)

	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", ThemeManager.make_card_style(ThemeManager.get_color("card_bg"), ThemeManager.get_color("border_gold"), 18, 26, 10))
	var lbl := ThemeManager.make_label("PARÇAYI TAHTAYA SÜRÜKLE", 19, "gold_light", true)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(lbl)
	top_center.add_child(pill)

	# Sürükleyen vektörel el işaretçisi + temas halkası
	var hand := Control.new()
	hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand.size = Vector2(68, 68)
	hand.draw.connect(_draw_pointer_hand.bind(hand))
	hand.queue_redraw()
	overlay.add_child(hand)

	var vp: Vector2 = get_viewport_rect().size
	var start_pos := Vector2(vp.x * 0.5 - 30.0, vp.y * 0.80 - 20.0)
	var end_pos: Vector2 = grid_board.get_board_center_global() - Vector2(30.0, 20.0)
	if JuicyEffectsManager.reduced_motion():
		hand.position = end_pos
		return
	hand.position = start_pos

	_endless_hand_tween = create_tween().set_loops()
	_endless_hand_tween.tween_property(hand, "position", start_pos, 0.05)
	_endless_hand_tween.tween_property(hand, "modulate:a", 1.0, 0.22)
	_endless_hand_tween.tween_property(hand, "position", end_pos, 1.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_endless_hand_tween.tween_property(hand, "modulate:a", 0.0, 0.30)
	_endless_hand_tween.tween_interval(0.35)


func _dismiss_endless_hand_tutorial() -> void:
	if not GameState.endless_tutorial_done:
		GameState.endless_tutorial_done = true
		GameState.save_game()
	if _endless_hand_tween != null and _endless_hand_tween.is_valid():
		_endless_hand_tween.kill()
		_endless_hand_tween = null
	if _endless_hand_overlay != null and is_instance_valid(_endless_hand_overlay):
		_endless_hand_overlay.queue_free()
		_endless_hand_overlay = null


# --- TAHTA TEMİZ! 1.5 SN DOPAMİN KUTLAMA YAZISI ---

func _show_all_clear_dopamine_banner(score_bonus: int, gold_bonus: int) -> void:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = 48
	add_child(layer)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Tahtanın tam ortasında çıkar (ekranın değil): uzun ekranda tepsiye kaymaz.
	var br: Rect2 = grid_board.get_board_global_rect() if grid_board != null else Rect2()
	if br.size.y > 10.0:
		center.position = get_global_transform().affine_inverse() * br.position
		center.size = br.size
	else:
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.16, 0.12, 0.94) if not ThemeManager.is_light_theme() else Color(1.0, 0.96, 0.88, 0.96)
	sb.border_color = Color("#F59E0B")
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(26)
	sb.shadow_color = Color(0.96, 0.68, 0.10, 0.45)
	sb.shadow_size = 18
	sb.content_margin_left = 34
	sb.content_margin_right = 34
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title := ThemeManager.make_title("★  TAHTA TEMİZ!  ★", 40, "gold_light", true)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(title)

	var sub_txt: String = "+%d   ·   +%d ALTIN" % [score_bonus, gold_bonus] if gold_bonus > 0 else "+%d" % score_bonus
	var sub := ThemeManager.make_title(sub_txt, 24, ThemeManager.pick(Color("#6EE7B7"), Color("#2E854C")), true)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sub)

	card.add_child(vb)
	center.add_child(card)

	card.resized.connect(func() -> void: card.pivot_offset = card.size * 0.5)

	if JuicyEffectsManager.reduced_motion():
		card.scale = Vector2.ONE
		card.modulate.a = 0.0
		var tw_rm := create_tween()
		tw_rm.tween_property(card, "modulate:a", 1.0, 0.14)
		tw_rm.tween_interval(0.50)
		tw_rm.tween_property(card, "modulate:a", 0.0, 0.22)
		tw_rm.tween_callback(layer.queue_free)
		return

	card.scale = Vector2(0.35, 0.35)
	card.modulate.a = 0.0

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2(1.08, 1.08), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", 1.0, 0.14)
	tw.chain().tween_property(card, "scale", Vector2(1.0, 1.0), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# 0.45 saniye net şekilde ekranda kalır, sonra zarifçe kaybolur
	tw.chain().tween_interval(0.45)
	tw.chain().set_parallel(true)
	tw.tween_property(card, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(card, "scale", Vector2(1.10, 1.10), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(layer.queue_free)


func _on_fever_changed(charge: float, moves_left: int) -> void:
	if _fever_row == null:
		return
	_fever_row.visible = charge > 0.01 or moves_left > 0
	_fever_bar.value = clampf(charge, 0.0, 1.0)
	if moves_left > 0:
		_fever_lbl.text = "★ FEVER x2 (%d)" % moves_left
		_fever_lbl.add_theme_color_override("font_color", Color("#A63C07") if ThemeManager.is_light_theme() else Color("#FFAF63"))
	else:
		_fever_lbl.text = "FEVER %d%%" % int(round(charge * 100.0))
		_fever_lbl.add_theme_color_override("font_color", ThemeManager.get_color("text_main"))


func _bounce_score_pill() -> void:
	if _score_holder == null or not is_instance_valid(_score_holder):
		return
	if JuicyEffectsManager.reduced_motion():
		return
	_score_holder.pivot_offset = _score_holder.size * 0.5
	if _score_pill_tween != null and _score_pill_tween.is_valid():
		_score_pill_tween.kill()
	_score_pill_tween = create_tween()
	_score_pill_tween.tween_property(_score_holder, "scale", Vector2(1.16, 1.16), 0.07).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_score_pill_tween.tween_property(_score_holder, "scale", Vector2.ONE, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _pulse_best_pill() -> void:
	if _best_panel == null or not is_instance_valid(_best_panel):
		return
	if JuicyEffectsManager.reduced_motion():
		return
	_best_panel.pivot_offset = _best_panel.size * 0.5
	var tw := create_tween()
	tw.tween_property(_best_panel, "scale", Vector2(1.22, 1.22), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_best_panel, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
