extends Control
## Sezon (Battle Pass) ekranı: 50 kademeli (her 5'te kilometre taşı), boyalı zümrüt taş duvar,
## sarmaşık-halat tırmanış yolu, yosunlu taş / koyu ahşap ödül tabletleri,
## zincirli kilitli Premium kartlar ve 60 FPS görünüm-kırpma (viewport culling).

const BOOSTER_NAMES: Dictionary = {"hammer": "Çekiç", "rotate": "Döndür", "refresh": "Yenile", "bomb": "Bomba"}
const BOOSTER_ICON: Dictionary = {"hammer": "hammer", "rotate": "rotate", "refresh": "refresh", "bomb": "bomb"}

const ROW_H: float = 148.0
const TOP_PAD: float = 96.0
const BOTTOM_PAD: float = 104.0
const SWAY_X: float = 14.0
const CARD_W: float = 262.0
const CARD_H: float = 104.0

## Sezonun son bu kadar gününde Premium satın almadan önce uyarı gösterilir.
const LATE_PURCHASE_WARN_DAYS: int = 5
var _late_warned: bool = false
var _tex_wall: Texture2D
var _tex_card_stone: Texture2D
var _tex_card_stone_gold: Texture2D
var _tex_card_wood: Texture2D
var _tex_padlock_chains: Texture2D
var _tex_coin_stack: Texture2D
var _tex_coin_bag: Texture2D
var _tex_coin_chest: Texture2D
var _claim_all_btn: Button

var _bg_canvas: Control
## Pastel temalarda taş/ahşap dokular yerine temanın düz renkleri kullanılır.
var _flat: bool = false
var _tier_lbl: Label
var _xp_lbl: Label
var _xp_bar_canvas: Control
var _premium_btn: Button
var _scroll: ScrollContainer
var _track_canvas: Control
var _toast_lbl: Label
var _toast_tween: Tween = null
var _drag_press_pos: Vector2 = Vector2.ZERO
var _scroll_drag_moved: bool = false


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_drag_press_pos = st.position
			_scroll_drag_moved = false
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if sd.position.distance_to(_drag_press_pos) > 14.0:
			_scroll_drag_moved = true
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_drag_press_pos = mb.position
			_scroll_drag_moved = false
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and mm.position.distance_to(_drag_press_pos) > 14.0:
			_scroll_drag_moved = true

var _time_acc: float = 0.0
var _claimable_nodes: Array = []   # [{btn: Button, base_y: float, phase: float}]
var _card_overlays: Array = []     # [{ov: Control, y: float}]
var _free_btns: Dictionary = {}    # {tier: Button}
var _prem_btns: Dictionary = {}    # {tier: Button}
var _summit_lbl: Label = null
var _initial_scroll_done: bool = false
const DECO_FRAME_SEC: float = 1.0 / 30.0
var _deco_acc: float = 0.0
var _last_drawn_scroll: int = -999999


func _ready() -> void:
	_load_bp_textures()

	_bg_canvas = Control.new()
	_bg_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_canvas.draw.connect(_draw_stone_wall_backdrop)
	_bg_canvas.resized.connect(_bg_canvas.queue_redraw)
	add_child(_bg_canvas)
	move_child(_bg_canvas, 0)

	AnalyticsManager.log_event("bp_open", {"tier": BattlePass.get_tier(), "season": BattlePass.season_id, "premium": BattlePass.premium})
	_build_ui()
	if has_node("SafeMargin"):
		ThemeManager.apply_safe_area_margins($SafeMargin)
	BattlePass.pass_updated.connect(_on_pass_updated)
	_refresh()
	_scroll_to_current_tier.call_deferred(true)


## Pastel temadaysa temanın rengi, değilse sezon ekranının kendi (taş) rengi.
func _tc(dark: Color, key: String) -> Color:
	return ThemeManager.get_color(key) if _flat else dark


func _tv(dark: Color, variant: String, idx: int) -> Color:
	if not _flat:
		return dark
	var v: Dictionary = ThemeManager.get_theme_data().get("variants", {})
	return v[variant][idx] if v.has(variant) else dark


func _load_bp_textures() -> void:
	_flat = ThemeManager.get_active_theme_id().begins_with("pastel")
	if _flat:
		_tex_coin_stack = ThemeManager.get_art("coin_stack")
		_tex_coin_bag = ThemeManager.get_art("coin_bag")
		_tex_coin_chest = ThemeManager.get_art("coin_chest")
		_tex_padlock_chains = _safe_load_tex("res://assets/art/bp/bp_padlock_chains.png")
		return
	_tex_wall = _safe_load_tex("res://assets/art/bp/bp_wall_tile.png")
	_tex_card_stone = _safe_load_tex("res://assets/art/bp/bp_card_stone.png")
	_tex_card_stone_gold = _safe_load_tex("res://assets/art/bp/bp_card_stone_gold.png")
	_tex_card_wood = _safe_load_tex("res://assets/art/bp/bp_card_wood.png")
	_tex_padlock_chains = _safe_load_tex("res://assets/art/bp/bp_padlock_chains.png")
	_tex_coin_stack = ThemeManager.get_art("coin_stack")
	_tex_coin_bag = ThemeManager.get_art("coin_bag")
	_tex_coin_chest = ThemeManager.get_art("coin_chest")


func _safe_load_tex(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		AudioManager.play_ui_click()
		get_tree().change_scene_to_file.call_deferred("res://scenes/MainMenu.tscn")


func _process(delta: float) -> void:
	_time_acc += delta
	# Taş duvar ve XP çubuğu sabittir: her kare değil, sadece değişince çizilir.
	# Yavaş süs animasyonları (sarmaşık nabzı, kart parıltısı) saniyede 30 kez
	# yenilenir; kaydırırken anında. Telefonda pili ve ısınmayı azaltır.
	var scrolled: bool = _scroll != null and _scroll.scroll_vertical != _last_drawn_scroll
	_deco_acc += delta
	var deco_tick: bool = scrolled or _deco_acc >= DECO_FRAME_SEC
	if scrolled and _scroll != null:
		_last_drawn_scroll = _scroll.scroll_vertical
	if _scroll != null and _scroll.scroll_vertical != _last_synced_scroll:
		_sync_visible_cards()
	if not deco_tick:
		return
	_deco_acc = 0.0
	if _track_canvas != null and is_instance_valid(_track_canvas):
		_track_canvas.queue_redraw()
	if _premium_btn != null and is_instance_valid(_premium_btn) and _premium_btn.get_child_count() > 0:
		(_premium_btn.get_child(0) as Control).queue_redraw()

	var vis_top: float = float(_scroll.scroll_vertical) - 180.0
	var vis_bot: float = float(_scroll.scroll_vertical) + _scroll.size.y + 180.0

	for entry in _card_overlays:
		var ey: float = float(entry["y"])
		if ey >= vis_top and ey <= vis_bot:
			var ov: Control = entry["ov"]
			if is_instance_valid(ov):
				ov.queue_redraw()

	pass

func _build_ui() -> void:
	var main_vbox: VBoxContainer = $SafeMargin/MainVBox
	main_vbox.add_theme_constant_override("separation", 10)

	# 1) Üst Bar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)

	var back_btn := ThemeManager.make_back_button(func() -> void:
		ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")
	)
	top_bar.add_child(back_btn)

	var title_lbl := ThemeManager.make_title(ThemeManager.localize("SEZON %d") % BattlePass.season_id, 38, "gold_light", true)
	title_lbl.add_theme_color_override("font_outline_color", _tc(Color("#08140F"), "bg_deep"))
	title_lbl.add_theme_constant_override("outline_size", 5)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_lbl)

	var timer_pill := PanelContainer.new()
	timer_pill.add_theme_stylebox_override("panel", _make_stone_slab_style(_tc(Color("#1A2D25"), "card_bg"), _tc(Color("#3D584B"), "border_stone"), 16, 14, 8))
	var tp_hb := HBoxContainer.new()
	tp_hb.add_theme_constant_override("separation", 6)
	tp_hb.add_child(ThemeManager.make_icon("clock", 20, "gold_light"))
	tp_hb.add_child(ThemeManager.make_label("%d gün" % BattlePass.get_days_left(), 18, "gold_light", true))
	timer_pill.add_child(tp_hb)
	top_bar.add_child(timer_pill)
	main_vbox.add_child(top_bar)

	# 2) Yosunlu Taş İlerleme Kartı
	var prog_card := PanelContainer.new()
	prog_card.add_theme_stylebox_override("panel", _make_stone_slab_style(_tc(Color("#1A2B23"), "card_bg"), _tc(Color("#7B6037"), "border_gold"), 18, 18, 14))
	var prog_vb := VBoxContainer.new()
	prog_vb.add_theme_constant_override("separation", 10)

	var prog_hb := HBoxContainer.new()
	prog_hb.add_theme_constant_override("separation", 10)
	_tier_lbl = ThemeManager.make_title("", 28, "gold_light", false)
	_tier_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prog_hb.add_child(_tier_lbl)
	_xp_lbl = ThemeManager.make_label("", 20, "text_main")
	prog_hb.add_child(_xp_lbl)
	prog_vb.add_child(prog_hb)

	_xp_bar_canvas = Control.new()
	_xp_bar_canvas.custom_minimum_size = Vector2(0, 18)
	_xp_bar_canvas.draw.connect(_draw_glowing_xp_bar)
	_xp_bar_canvas.resized.connect(_xp_bar_canvas.queue_redraw)
	prog_vb.add_child(_xp_bar_canvas)

	var action_hb := HBoxContainer.new()
	action_hb.add_theme_constant_override("separation", 10)

	_premium_btn = _make_rune_gold_button("PREMIUM AÇ", 21)
	_premium_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_premium_btn.custom_minimum_size = Vector2(0, 56)
	var prem_shimmer := Control.new()
	prem_shimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	prem_shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prem_shimmer.draw.connect(func() -> void:
		var sz: Vector2 = prem_shimmer.size
		prem_shimmer.draw_rect(Rect2(Vector2(3, 3), sz - Vector2(6, 6)), Color(0.99, 0.86, 0.35, 0.22), false, 2.0)
	)
	_premium_btn.add_child(prem_shimmer)
	_premium_btn.pressed.connect(func() -> void:
		if BattlePass.premium:
			return
		# Sezonun son günlerinde önce uyar (Grup 15.7): ikinci dokunuş satın alır.
		if BattlePass.get_days_left() <= LATE_PURCHASE_WARN_DAYS and not _late_warned:
			_late_warned = true
			_show_toast(ThemeManager.localize("Sezonun bitmesine %d gün kaldı. Premium yalnızca bu sezon için. Almak için tekrar dokun.") % BattlePass.get_days_left(), Color("#FCA5A5"), 4.0)
			return
		_premium_btn.disabled = true
		# Premium'u BillingManager._grant_entitlement zaten verir; burada tekrar purchase_premium()
		# çağrılırsa false döner, düğme yeniden açılır ve oyuncu ikinci kez ödeme yapabilir.
		BillingManager.purchase_product(BillingManager.SKU_PREMIUM_PASS, func(ok: bool) -> void:
			if ok and BattlePass.premium:
				AudioManager.play_purchase()
				_show_toast(ThemeManager.localize("PREMIUM AÇILDI!"), Color("#FDE68A"))
			else:
				_premium_btn.disabled = false
		)
	)
	action_hb.add_child(_premium_btn)

	_claim_all_btn = _make_rune_gold_button("HEPSİNİ AL", 18)
	_claim_all_btn.icon = ThemeManager.get_icon("gift")
	_claim_all_btn.custom_minimum_size = Vector2(170, 56)
	_claim_all_btn.visible = false
	_claim_all_btn.pressed.connect(func() -> void:
		var n: int = BattlePass.claim_all()
		if n > 0:
			AudioManager.play_purchase()
			_show_toast("%d ÖDÜL ALINDI!" % n, Color("#FDE68A"))
	)
	action_hb.add_child(_claim_all_btn)

	var focus_btn := _make_moss_stone_button("KADEMEM", 18)
	focus_btn.custom_minimum_size = Vector2(138, 56)
	focus_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		_scroll_to_current_tier(false)
	)
	action_hb.add_child(focus_btn)
	prog_vb.add_child(action_hb)

	prog_card.add_child(prog_vb)
	main_vbox.add_child(prog_card)

	# 3) Sütun Başlıkları (ÜCRETSİZ | ▲ YOL | PREMIUM)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var h1 := ThemeManager.make_label("ÜCRETSİZ", 16, "text_dim", true)
	h1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(h1)
	var h0 := ThemeManager.make_label("▲ YOL", 16, "gold_light", true)
	h0.custom_minimum_size = Vector2(104, 0)
	head.add_child(h0)
	var h2 := ThemeManager.make_label("PREMIUM", 16, "gold_light", true)
	h2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(h2)
	main_vbox.add_child(head)

	# 4) Kademeli Tırmanış Yolu
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = false
	ThemeManager.enable_touch_scroll(_scroll)
	# Görünür alan kaydırma olmadan da değişebilir (bölünmüş ekran, pencere boyutu): kartları yenile.
	_scroll.resized.connect(func() -> void: _sync_visible_cards.call_deferred(true))

	_track_canvas = Control.new()
	_track_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	_track_canvas.custom_minimum_size = Vector2(660, TOP_PAD + float(BattlePass.TIER_COUNT) * ROW_H + BOTTOM_PAD)
	_track_canvas.draw.connect(_draw_rope_track)
	_track_canvas.resized.connect(_layout_track_nodes)
	_scroll.add_child(_track_canvas)
	main_vbox.add_child(_scroll)

	# Yüzen bildirim etiketi
	_toast_lbl = ThemeManager.make_title("", 26, "gold_light", true)
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -260
	_toast_lbl.offset_right = 260
	_toast_lbl.offset_top = 128
	_toast_lbl.offset_bottom = 172
	_toast_lbl.add_theme_color_override("font_outline_color", _tc(Color("#06100C"), "bg_deep"))
	_toast_lbl.add_theme_constant_override("outline_size", 6)
	_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_lbl.z_index = 30
	_toast_lbl.modulate.a = 0.0
	add_child(_toast_lbl)


# --- STİL YARDIMCILARI ---

func _make_stone_slab_style(bg_col: Color, border_col: Color, radius: int, pad_h: int, pad_v: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 6
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 7
	sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _make_tex_card_style(tex: Texture2D, tint: Color = Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.modulate_color = tint
	sb.texture_margin_left = 18
	sb.texture_margin_right = 18
	sb.texture_margin_top = 14
	sb.texture_margin_bottom = 14
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _make_moss_stone_button(txt: String, font_sz: int, icon_name: String = "") -> Button:
	var b := ThemeManager.make_button(txt, font_sz, "stone", 16, icon_name)
	var normal_sb := _make_stone_slab_style(_tc(Color("#24392F"), "card_bg"), _tc(Color("#4B6858"), "border_stone"), 16, 12, 8)
	var hover_sb: StyleBoxFlat = normal_sb.duplicate()
	hover_sb.bg_color = _tc(Color("#2D473B"), "card_dark")
	hover_sb.border_color = Color("#F59E0B")
	var pressed_sb: StyleBoxFlat = normal_sb.duplicate()
	pressed_sb.bg_color = _tc(Color("#1B2D25"), "card_dark")
	pressed_sb.border_width_bottom = 3
	b.add_theme_stylebox_override("normal", normal_sb)
	b.add_theme_stylebox_override("hover", hover_sb)
	b.add_theme_stylebox_override("pressed", pressed_sb)
	return b


func _make_rune_gold_button(txt: String, font_sz: int) -> Button:
	var b := ThemeManager.make_button(txt, font_sz, "amber_solid", 14, "star")
	var normal_sb := _make_stone_slab_style(_tv(Color("#5C3A16"), "amber_solid", 0), _tv(Color("#D69E45"), "amber_solid", 1), 14, 16, 8)
	normal_sb.shadow_color = Color(0.96, 0.62, 0.04, 0.25)
	normal_sb.shadow_size = 8
	var hover_sb: StyleBoxFlat = normal_sb.duplicate()
	hover_sb.bg_color = _tv(Color("#73491B"), "amber_solid", 0).darkened(0.04)
	hover_sb.border_color = Color("#FDE68A")
	var pressed_sb: StyleBoxFlat = normal_sb.duplicate()
	pressed_sb.bg_color = _tv(Color("#4A2E10"), "amber_solid", 0).darkened(0.08)
	pressed_sb.border_width_bottom = 3
	b.add_theme_stylebox_override("normal", normal_sb)
	b.add_theme_stylebox_override("hover", hover_sb)
	b.add_theme_stylebox_override("pressed", pressed_sb)
	b.add_theme_color_override("font_color", _tv(Color("#FEF08A"), "amber_solid", 2))
	return b


# --- ARKA PLAN: BOYALI ZÜMRÜT TAŞ DUVAR + PARLAYAN VEKTÖR RÜNLER ---

func _draw_stone_wall_backdrop() -> void:
	var sz: Vector2 = _bg_canvas.size
	_bg_canvas.draw_rect(Rect2(Vector2.ZERO, sz), _tc(Color("#081611"), "bg_deep"), true)

	if _tex_wall != null:
		var tw: float = sz.x
		var th: float = tw * (float(_tex_wall.get_height()) / maxf(1.0, float(_tex_wall.get_width())))
		var y: float = 0.0
		while y < sz.y:
			_bg_canvas.draw_texture_rect(_tex_wall, Rect2(Vector2(0.0, y), Vector2(tw, th)), false)
			y += th

	if not _flat:
		_bg_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.01, 0.04, 0.03, 0.45), true)

func _draw_glowing_xp_bar() -> void:
	var sz: Vector2 = _xp_bar_canvas.size
	var r_bg := Rect2(Vector2.ZERO, sz)
	# Boş kısım: koyu orman yeşili oyma taş yuva
	_xp_bar_canvas.draw_rect(r_bg, _tc(Color("#071C13"), "card_dark"), true)
	_xp_bar_canvas.draw_rect(r_bg, _tc(Color("#3F6350"), "border_stone"), false, 2.2)

	var ratio: float = 1.0 if BattlePass.get_tier() >= BattlePass.TIER_COUNT else clampf(float(BattlePass.get_xp_into_tier()) / float(BattlePass.XP_PER_TIER), 0.0, 1.0)
	var fill_w: float = maxf(8.0, (sz.x - 4.0) * ratio)
	if ratio > 0.005:
		var r_fill := Rect2(Vector2(2.0, 2.0), Vector2(fill_w, sz.y - 4.0))
		_xp_bar_canvas.draw_rect(r_fill, Color("#F59E0B"), true)
		_xp_bar_canvas.draw_rect(Rect2(Vector2(2.0, 2.0), Vector2(fill_w, (sz.y - 4.0) * 0.45)), Color("#FCD34D"), true)

# --- GÜNCELLEME & KART YERLEŞİMİ ---

func _on_pass_updated() -> void:
	var prev_scroll: int = _scroll.scroll_vertical
	_refresh()
	if _initial_scroll_done:
		_scroll.set_deferred("scroll_vertical", prev_scroll)


func _refresh() -> void:
	var tier: int = BattlePass.get_tier()
	_tier_lbl.text = ThemeManager.localize("KADEME %d / %d" % [tier, BattlePass.TIER_COUNT])
	if tier >= BattlePass.TIER_COUNT:
		_xp_lbl.text = ThemeManager.localize("MAKS")
	else:
		_xp_lbl.text = "%d / %d XP" % [BattlePass.get_xp_into_tier(), BattlePass.XP_PER_TIER]

	if BattlePass.premium:
		_premium_btn.text = ThemeManager.localize("PREMIUM AKTİF")
		_premium_btn.icon = ThemeManager.get_icon("check")
		_premium_btn.disabled = true
	else:
		_premium_btn.text = ThemeManager.localize("PREMIUM AÇ")
		_premium_btn.icon = ThemeManager.get_icon("star")
		_premium_btn.disabled = false

	# Birden fazla ödül birikince "Hepsini al" görünür (premium butonu aktifse onun yerine)
	var many: bool = BattlePass.get_claimable_count() >= 2
	_claim_all_btn.visible = many
	_premium_btn.visible = not (many and BattlePass.premium)

	if _xp_bar_canvas != null:
		_xp_bar_canvas.queue_redraw()
	var saved_scroll: int = _scroll.scroll_vertical if _scroll != null else 0
	_rebuild_track_nodes()
	if _scroll != null:
		_scroll.scroll_vertical = saved_scroll
	_track_canvas.queue_redraw()


func _get_tier_knot(t: int) -> Vector2:
	var w: float = maxf(660.0, _track_canvas.size.x)
	var total_h: float = _track_canvas.custom_minimum_size.y
	var y: float = total_h - BOTTOM_PAD - float(t - 1) * ROW_H
	var x: float = w * 0.5 + sin(float(t - 1) * 0.78) * SWAY_X
	return Vector2(x, y)


func _rebuild_track_nodes() -> void:
	_claimable_nodes.clear()
	_card_overlays.clear()
	_free_btns.clear()
	_prem_btns.clear()
	_summit_lbl = null

	for ch in _track_canvas.get_children():
		_track_canvas.remove_child(ch)
		ch.queue_free()

	var total_h: float = TOP_PAD + float(BattlePass.TIER_COUNT) * ROW_H + BOTTOM_PAD
	_track_canvas.custom_minimum_size = Vector2(660, total_h)

	_summit_lbl = ThemeManager.make_title("★  SEZON ZİRVESİ · %d  ★" % BattlePass.TIER_COUNT, 24, "gold_light", true)
	_summit_lbl.size = Vector2(440, 36)
	_track_canvas.add_child(_summit_lbl)

	_sync_visible_cards(true)


## --- Sanallaştırma: sadece görünen kademelerin kartları var ---
## 50 kademe × 2 kart yerine ekranda görünen ~8 kademe + iki yanda tampon kurulur;
## kaydırınca yeni girenler oluşturulur, uzaklaşanlar silinir.
const CARD_BUFFER_ROWS: int = 3
var _last_synced_scroll: int = -999999


func visible_tier_range() -> Vector2i:
	var total_h: float = _track_canvas.custom_minimum_size.y if _track_canvas != null else 0.0
	var view_h: float = _scroll.size.y if (_scroll != null and _scroll.size.y > 10.0) else 1400.0
	var top_y: float = float(_scroll.scroll_vertical) if _scroll != null else 0.0
	var bot_y: float = top_y + view_h
	# knot.y = total_h - BOTTOM_PAD - (t - 1) * ROW_H
	var t_hi: int = int(ceil((total_h - BOTTOM_PAD - top_y) / ROW_H)) + 1 + CARD_BUFFER_ROWS
	var t_lo: int = int(floor((total_h - BOTTOM_PAD - bot_y) / ROW_H)) + 1 - CARD_BUFFER_ROWS
	return Vector2i(clampi(t_lo, 1, BattlePass.TIER_COUNT), clampi(t_hi, 1, BattlePass.TIER_COUNT))


func _sync_visible_cards(force: bool = false) -> void:
	if _track_canvas == null or not is_instance_valid(_track_canvas):
		return
	var cur_scroll: int = _scroll.scroll_vertical if _scroll != null else 0
	if not force and absi(cur_scroll - _last_synced_scroll) < int(ROW_H * 0.5) and not _free_btns.is_empty():
		return
	_last_synced_scroll = cur_scroll
	var rng_t: Vector2i = visible_tier_range()
	# Uzaklaşanları sil
	for t in _free_btns.keys():
		if int(t) < rng_t.x or int(t) > rng_t.y:
			for d in [_free_btns, _prem_btns]:
				var b: Button = d.get(t, null)
				if b != null and is_instance_valid(b):
					b.queue_free()
				d.erase(t)
	# Yeni girenleri kur
	var added: bool = false
	for t in range(rng_t.x, rng_t.y + 1):
		if _free_btns.has(t):
			continue
		var free_btn := _create_reward_card(t, false)
		_track_canvas.add_child(free_btn)
		_free_btns[t] = free_btn
		var prem_btn := _create_reward_card(t, true)
		_track_canvas.add_child(prem_btn)
		_prem_btns[t] = prem_btn
		added = true
	var alive: Array = []
	for e in _card_overlays:
		var ov: Control = e["ov"]
		if is_instance_valid(ov) and not ov.get_parent().is_queued_for_deletion():
			alive.append(e)
	_card_overlays = alive
	if added or force:
		_layout_track_nodes()
	else:
		_rebuild_claimable_list()


func _rebuild_claimable_list() -> void:
	_claimable_nodes.clear()
	for t in _free_btns.keys():
		var fb: Button = _free_btns[t]
		if is_instance_valid(fb) and not fb.is_queued_for_deletion() and BattlePass.can_claim(int(t), false):
			_claimable_nodes.append({"btn": fb, "base_y": fb.position.y, "phase": float(t) * 0.6})
		var pb: Button = _prem_btns.get(t, null)
		if pb != null and is_instance_valid(pb) and not pb.is_queued_for_deletion() and BattlePass.can_claim(int(t), true):
			_claimable_nodes.append({"btn": pb, "base_y": pb.position.y, "phase": float(t) * 0.6 + 1.4})


func _layout_track_nodes() -> void:
	if _track_canvas == null or _free_btns.is_empty():
		return
	var w: float = maxf(660.0, _track_canvas.size.x)
	var card_w: float = minf(CARD_W, (w - 134.0) * 0.5)

	if _summit_lbl != null and is_instance_valid(_summit_lbl):
		_summit_lbl.position = Vector2((w - _summit_lbl.size.x) * 0.5, 22.0)

	_claimable_nodes.clear()
	for t in _free_btns.keys():
		var knot: Vector2 = _get_tier_knot(int(t))
		var free_btn: Button = _free_btns.get(t, null)
		var prem_btn: Button = _prem_btns.get(t, null)

		if free_btn != null and is_instance_valid(free_btn):
			free_btn.size = Vector2(card_w, CARD_H)
			free_btn.position = Vector2(6.0, knot.y - CARD_H * 0.5)
			if BattlePass.can_claim(t, false):
				_claimable_nodes.append({"btn": free_btn, "base_y": free_btn.position.y, "phase": float(t) * 0.6})

		if prem_btn != null and is_instance_valid(prem_btn):
			prem_btn.size = Vector2(card_w, CARD_H)
			prem_btn.position = Vector2(w - card_w - 6.0, knot.y - CARD_H * 0.5)
			if BattlePass.can_claim(t, true):
				_claimable_nodes.append({"btn": prem_btn, "base_y": prem_btn.position.y, "phase": float(t) * 0.6 + 1.4})


func _create_reward_card(t: int, is_premium_track: bool) -> Button:
	var reward: Dictionary = BattlePass.get_reward(t, is_premium_track)
	var label: String = ThemeManager.localize(_describe_reward(reward))
	var claimed: bool = BattlePass.is_claimed(t, is_premium_track)
	var claimable: bool = BattlePass.can_claim(t, is_premium_track)
	var locked_premium: bool = is_premium_track and not BattlePass.premium

	var btn := Button.new()
	btn.text = ThemeManager.localize("AL · " + label) if claimable else label
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.04, 0.85))
	btn.add_theme_constant_override("outline_size", 0 if _flat else 4)

	# Boyalı taş / ahşap doku stili
	var base_tex: Texture2D
	if claimable:
		base_tex = _tex_card_stone_gold
	elif is_premium_track:
		base_tex = _tex_card_wood
	else:
		base_tex = _tex_card_stone

	var reached: bool = t <= BattlePass.get_tier()
	var reachable_locked_prem: bool = locked_premium and reached
	var future_locked: bool = (not reached) and (not claimable)

	if base_tex != null:
		var tint: Color = Color(0.84, 1.0, 0.92, 0.88) if claimed else (Color(1.08, 1.02, 0.92, 1.0) if reachable_locked_prem else (Color(0.82, 0.86, 0.84, 0.86) if future_locked else Color.WHITE))
		var sb := _make_tex_card_style(base_tex, tint)
		var hover_sb: StyleBoxTexture = sb.duplicate()
		hover_sb.modulate_color = tint.lightened(0.08)
		var pressed_sb: StyleBoxTexture = sb.duplicate()
		pressed_sb.modulate_color = tint.darkened(0.10)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", hover_sb)
		btn.add_theme_stylebox_override("pressed", pressed_sb)
	else:
		var fallback := _make_stone_slab_style(_tv(Color("#291A12"), "amber_solid", 0) if is_premium_track else _tc(Color("#23362C"), "card_bg"), _tc(Color("#FDE047"), "border_gold") if claimable else _tc(Color("#466153"), "border_stone"), 14, 14, 10)
		btn.add_theme_stylebox_override("normal", fallback)

	var txt_col: Color = Color("#FEF9C3") if claimable else (Color("#D1FAE5") if claimed else (Color("#F3DEC2") if reachable_locked_prem else (Color("#B9A692") if is_premium_track else Color("#D4D8D0"))))
	if _flat:
		txt_col = ThemeManager.get_color("text_dim") if claimed else ThemeManager.get_color("text_main")
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", _tc(Color("#FEF08A"), "gold_light"))
	btn.add_theme_color_override("font_pressed_color", _tc(Color("#FEF08A"), "gold_light"))

	# İkon seçimi: Coin için altın yığını / kesesi, güçlendirici için tam renkli ikon
	var icon_tex: Texture2D = null
	var is_color_art: bool = true
	if str(reward.get("type", "")) == "coins":
		var amt: int = int(reward.get("amount", 0))
		if BattlePass.is_milestone(t) and _tex_coin_chest != null:
			icon_tex = _tex_coin_chest
		else:
			icon_tex = _tex_coin_bag if (amt >= 85 or claimable) else _tex_coin_stack
		if icon_tex == null:
			icon_tex = ThemeManager.get_icon("coin")
	else:
		var ic_name: String = _reward_icon(reward)
		icon_tex = ThemeManager.get_icon(ic_name)
		is_color_art = ThemeManager.is_full_color_icon(ic_name)

	btn.icon = icon_tex
	btn.add_theme_constant_override("icon_max_width", 52 if is_color_art else 34)
	btn.add_theme_constant_override("h_separation", 10)
	var icon_col: Color
	if claimed:
		icon_col = Color(0.75, 1.0, 0.85, 0.75)
	elif is_color_art:
		icon_col = Color(1.0, 1.0, 1.0, 0.72 if (locked_premium and not reachable_locked_prem) else (0.90 if reachable_locked_prem else 1.0))
	else:
		icon_col = Color("#4ADE80") if claimed else _tc(Color("#D6D3C9"), "text_dim")
	for st in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		btn.add_theme_color_override(st, icon_col)

	ThemeManager.attach_press_tween(btn)
	ThemeManager.autofit_text(btn, 22, 14)

	# Üst katman: Alındı yeşil tik + halka, Alınabilir altın+yeşil enerji,
	# Premium: geçilmiş ama premium olmadığı için kaçırılan kademede zincir (yazı açık kalır),
	# ileriki premium kademede sadece köşede küçük kilit.
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(func() -> void:
		_draw_card_art_overlay(overlay, t, is_premium_track, claimed, claimable, locked_premium, reachable_locked_prem)
	)
	btn.add_child(overlay)
	# Statik claimed kartları 30 FPS yeniden çizmeye gerek yok; sadece canlı/parlayanlar yenilenir
	if claimable or reachable_locked_prem:
		_card_overlays.append({"ov": overlay, "y": _get_tier_knot(t).y})

	btn.pressed.connect(func() -> void:
		if _scroll_drag_moved or ThemeManager.was_recent_scroll_drag():
			return
		if BattlePass.can_claim(t, is_premium_track):
			var spawn_pos: Vector2 = btn.global_position + btn.size * 0.5
			if BattlePass.claim(t, is_premium_track):
				AudioManager.play_purchase()
				_spawn_claim_pop("+" + label, spawn_pos)
				ThemeManager.spawn_flying_coins(spawn_pos, Vector2(620.0, 56.0), 5)
		elif BattlePass.is_claimed(t, is_premium_track):
			AudioManager.play_ui_click()
		elif is_premium_track and not BattlePass.premium:
			AudioManager.play_invalid()
			_shake_control(btn)
			_show_toast("Önce Premium Pass aç!", Color("#FCD34D"))
		else:
			AudioManager.play_invalid()
			_shake_control(btn)
			_show_toast("Kademe %d için oyun oyna!" % t, Color("#9BB0A5"))
	)
	return btn


func _draw_card_art_overlay(ov: Control, t: int, is_premium: bool, claimed: bool, claimable: bool, locked_premium: bool, reachable_locked_prem: bool) -> void:
	var sz: Vector2 = ov.size

	if BattlePass.is_milestone(t) and not claimable:
		# Kilometre taşı: altın çerçeve
		_draw_round_frame(ov, Rect2(Vector2(2, 2), sz - Vector2(4, 4)), Color(0.99, 0.80, 0.30, 0.60), 2)

	if claimed:
		# Ödül alındı: kartın üzerinde yumuşak sıcak tül + sağ üst köşede altın kenarlı zarif mühür & tik çizimi
		var corner_tri := PackedVector2Array([
			Vector2(sz.x - 42.0, 2.0),
			Vector2(sz.x - 2.0, 2.0),
			Vector2(sz.x - 2.0, 42.0)
		])
		ov.draw_colored_polygon(corner_tri, Color(0.95, 0.78, 0.34, 0.22))
		var seal := Vector2(sz.x - 18.0, 18.0)
		# Yumuşak gölge
		ov.draw_circle(seal + Vector2(0.0, 2.0), 12.5, Color(0.0, 0.0, 0.0, 0.22))
		# Altın dış halka + sıcak zümrüt/altın iç madalyon
		ov.draw_circle(seal, 12.0, Color("#D9A441"))
		ov.draw_circle(seal, 9.8, Color("#2A7D5F"))
		ov.draw_arc(seal, 11.6, 0.0, TAU, 28, Color("#FEF3C7", 0.85), 1.4, true)
		# İnce zarif tik
		ov.draw_polyline(PackedVector2Array([
			seal + Vector2(-4.6, 0.3),
			seal + Vector2(-1.2, 3.8),
			seal + Vector2(5.0, -3.6)
		]), Color("#FFFBEB"), 2.4, true)
		# Küçük 4 uçlu parıltı yıldızı (mührün sol-altında)
		var sp := seal + Vector2(-15.0, 7.0)
		var star_pts := PackedVector2Array([
			sp + Vector2(0.0, -4.2), sp + Vector2(1.2, -1.2),
			sp + Vector2(4.2, 0.0), sp + Vector2(1.2, 1.2),
			sp + Vector2(0.0, 4.2), sp + Vector2(-1.2, 1.2),
			sp + Vector2(-4.2, 0.0), sp + Vector2(-1.2, -1.2)
		])
		ov.draw_colored_polygon(star_pts, Color("#FDE68A", 0.85))

	if claimable:
		var p: float = 0.5 + 0.5 * sin(_time_acc * 2.2 + float(t))
		_draw_round_frame(ov, Rect2(Vector2(1, 1), sz - Vector2(2, 2)), Color(0.99, 0.84, 0.30, 0.65 + 0.25 * p), 3)

	if locked_premium and is_premium:
		if reachable_locked_prem:
			# Kaçırılan kademe: kenarlardan sarkan zincirler (yazıyı kapatmaz) + sıcak parıltı
			_draw_chain_line(ov, Vector2(8.0, 9.0), Vector2(sz.x - 8.0, 9.0))
			_draw_chain_line(ov, Vector2(8.0, sz.y - 9.0), Vector2(sz.x - 8.0, sz.y - 9.0))
			if _tex_padlock_chains != null:
				var lock_sz := Vector2(40.0, 38.0)
				ov.draw_texture_rect(_tex_padlock_chains, Rect2(Vector2(sz.x - lock_sz.x - 4.0, -6.0), lock_sz), false)
				return
		# İleriki premium kademe (ya da doku yoksa): sağ üst köşede tek küçük kilit
		var lock_ic := ThemeManager.get_icon("lock")
		if lock_ic != null:
			ov.draw_texture_rect(lock_ic, Rect2(Vector2(sz.x - 30.0, 9.0), Vector2(18, 18)), false, _tc(Color("#D6B588"), "text_dim"))


var _cached_frame_sb: StyleBoxFlat = null


func _draw_round_frame(ov: Control, r: Rect2, col: Color, width: int) -> void:
	if _cached_frame_sb == null:
		_cached_frame_sb = StyleBoxFlat.new()
		_cached_frame_sb.draw_center = false
		_cached_frame_sb.set_corner_radius_all(14)
		_cached_frame_sb.anti_aliasing = true
	_cached_frame_sb.border_color = col
	_cached_frame_sb.set_border_width_all(width)
	_cached_frame_sb.draw(ov.get_canvas_item(), r)


func _draw_chain_line(ov: Control, a: Vector2, b: Vector2) -> void:
	var dist: float = (b - a).length()
	var steps: int = maxi(5, int(dist / 15.0))
	ov.draw_line(a, b, Color(0.05, 0.03, 0.02, 0.72), 8.5, true)
	for i in range(steps):
		var p0: Vector2 = a.lerp(b, float(i) / float(steps))
		var p1: Vector2 = a.lerp(b, float(i + 1) / float(steps))
		var col: Color = Color("#745238") if (i % 2 == 0) else Color("#4A3322")
		ov.draw_line(p0, p1, col, 4.8 if (i % 2 == 0) else 3.2, true)


# --- ORTA YOL: KADEMELİ VE GÖRÜNÜM-KIRPMALI SARMAŞIK HALAT (60 FPS) ---

func _draw_rope_track() -> void:
	var w: float = maxf(660.0, _track_canvas.size.x)
	var total_h: float = _track_canvas.custom_minimum_size.y
	var card_w: float = minf(CARD_W, (w - 134.0) * 0.5)
	var cur_tier: int = BattlePass.get_tier()
	var frac: float = float(BattlePass.get_xp_into_tier()) / float(BattlePass.XP_PER_TIER)
	if cur_tier >= BattlePass.TIER_COUNT:
		frac = 0.0
	var exact_tier: float = clampf(float(cur_tier) + frac, 0.0, float(BattlePass.TIER_COUNT))

	# Görünür ekran aralığını hesapla (sadece ekrandaki ~10 kademeyi çiz!)
	var vis_top: float = float(_scroll.scroll_vertical) - 220.0
	var vis_bot: float = float(_scroll.scroll_vertical) + maxf(900.0, _scroll.size.y) + 220.0
	var min_t: int = clampi(int(floor((total_h - BOTTOM_PAD - vis_bot) / ROW_H)), 1, BattlePass.TIER_COUNT)
	var max_t: int = clampi(int(ceil((total_h - BOTTOM_PAD - vis_top) / ROW_H)) + 1, 1, BattlePass.TIER_COUNT)

	# 1) Görünür segment düğümleri
	var seg_knots: PackedVector2Array = PackedVector2Array()
	var seg_tiers: Array[int] = []
	if min_t == 1:
		seg_knots.append(_get_tier_knot(1) + Vector2(0.0, 56.0))
		seg_tiers.append(0)
	for t in range(min_t, max_t + 1):
		seg_knots.append(_get_tier_knot(t))
		seg_tiers.append(t)

	if seg_knots.size() >= 2:
		var rope_pts := PackedVector2Array()
		var rope_t_vals: Array[float] = []
		var seg_samples: int = 8
		for i in range(seg_knots.size() - 1):
			var a: Vector2 = seg_knots[i]
			var b: Vector2 = seg_knots[i + 1]
			var ta: float = float(seg_tiers[i])
			var tb: float = float(seg_tiers[i + 1])
			var mid_y: float = (a.y + b.y) * 0.5
			var c1 := Vector2(a.x, mid_y)
			var c2 := Vector2(b.x, mid_y)
			for s in range(seg_samples):
				var u: float = float(s) / float(seg_samples)
				rope_pts.append(_cubic_bezier(a, c1, c2, b, u))
				rope_t_vals.append(lerpf(ta, tb, u))
		rope_pts.append(seg_knots[seg_knots.size() - 1])
		rope_t_vals.append(float(seg_tiers[seg_tiers.size() - 1]))

		# İki örülü organik sarmaşık gövdesi + yapraklar
		var strand_a := PackedVector2Array()
		var strand_b := PackedVector2Array()
		for i in range(rope_pts.size()):
			var p: Vector2 = rope_pts[i]
			var wave: float = sin(rope_t_vals[i] * 3.1) * 7.5
			strand_a.append(p + Vector2(wave, 0.0))
			strand_b.append(p - Vector2(wave * 0.85, 0.0))

		_track_canvas.draw_polyline(rope_pts, Color(0.02, 0.05, 0.03, 0.12 if _flat else 0.88), 22.0, true)
		_track_canvas.draw_polyline(strand_a, Color("#3B2818"), 11.0, true)
		_track_canvas.draw_polyline(strand_a, Color("#5E4127"), 5.5, true)
		_track_canvas.draw_polyline(strand_b, Color("#2F2014"), 9.5, true)
		_track_canvas.draw_polyline(strand_b, Color("#4D3621"), 4.2, true)

		# Sarmaşık yaprakları (açılan yolda parlayan büyü yeşili, kilitli yolda koyu hareketsiz orman yeşili)
		for i in range(2, rope_pts.size() - 2, 3):
			var p: Vector2 = rope_pts[i]
			var is_lit_leaf: bool = rope_t_vals[i] <= exact_tier
			var side: float = 1.0 if ((int(rope_t_vals[i] * 10.0)) % 2 == 0) else -1.0
			var sway: float = 0.0
			var stem_c: Color = Color("#34D399") if is_lit_leaf else Color("#284A26")
			var tip_c: Color = Color("#6EE7B7") if is_lit_leaf else Color("#376332")
			_track_canvas.draw_line(p + Vector2(side * 4.0, 0.0), p + Vector2(side * (13.0 + sway), -5.0), stem_c, 4.5, true)
			_track_canvas.draw_circle(p + Vector2(side * 7.0, 2.0), 3.5, tip_c)

		# Tırmanılmış parlak elektrik yeşili -> altın enerji akışı + mistik şimşekler
		var lit_pts := PackedVector2Array()
		var tip_pos := Vector2.ZERO
		var tip_visible: bool = false
		for i in range(rope_pts.size()):
			if rope_t_vals[i] <= exact_tier:
				lit_pts.append(rope_pts[i])
			elif i > 0 and rope_t_vals[i - 1] < exact_tier:
				var denom: float = maxf(0.0001, rope_t_vals[i] - rope_t_vals[i - 1])
				var k: float = (exact_tier - rope_t_vals[i - 1]) / denom
				tip_pos = rope_pts[i - 1].lerp(rope_pts[i], k)
				lit_pts.append(tip_pos)
				tip_visible = true
				break

		if lit_pts.size() >= 2:
			_track_canvas.draw_polyline(lit_pts, Color(0.16, 0.94, 0.58, 0.34), 20.0, true)
			_track_canvas.draw_polyline(lit_pts, Color("#34D399"), 7.8, true)
			_track_canvas.draw_polyline(lit_pts, Color("#A7F3D0"), 2.4, true)

		if tip_visible:
			_track_canvas.draw_circle(tip_pos, 12.0, Color(0.98, 0.78, 0.22, 0.30))
			_track_canvas.draw_circle(tip_pos, 7.5, Color("#FEF08A"))

	# 2) Görünür kademelerin yan bağları ve 4 durumlu oyma taş madalyonları
	var font: Font = ThemeManager.font_display if ThemeManager.font_display != null else ThemeDB.fallback_font
	var pulse_global: float = 0.5 + 0.5 * sin(_time_acc * 1.6)

	for t in range(min_t, max_t + 1):
		var knot: Vector2 = _get_tier_knot(t)
		var is_completed: bool = t < cur_tier
		var is_active: bool = (t == cur_tier and cur_tier > 0) or (cur_tier == 0 and t == 1)
		var is_next: bool = (t == cur_tier + 1 and cur_tier > 0)
		var is_milestone: bool = (t % 5 == 0)

		var left_anchor := Vector2(6.0 + card_w, knot.y)
		var right_anchor := Vector2(w - card_w - 6.0, knot.y)
		var free_claim: bool = BattlePass.can_claim(t, false)
		var prem_claim: bool = BattlePass.can_claim(t, true)
		var free_col: Color = Color("#FDE047") if free_claim else (Color("#34D399") if BattlePass.is_claimed(t, false) else _tc(Color("#3D5347"), "border_stone"))
		var prem_col: Color = Color("#FDE047") if prem_claim else (Color("#34D399") if BattlePass.is_claimed(t, true) else _tc(Color("#523B29"), "border_stone"))

		_draw_tether(knot, left_anchor, free_col, free_claim)
		_draw_tether(knot, right_anchor, prem_col, prem_claim)

		var rad: float = 31.0 if is_milestone else 27.0

		if is_active:
			# Aktif kademe: dışa yayılan yeşil & sarı ışık dalgaları + parlak dönen altın rün halkası
			var wave1: float = fmod(_time_acc * 0.75, 1.0)
			var wave2: float = fmod(_time_acc * 0.75 + 0.5, 1.0)
			_track_canvas.draw_arc(knot, rad + 6.0 + wave1 * 24.0, 0.0, TAU, 36, Color(0.24, 0.96, 0.62, (1.0 - wave1) * 0.58), 3.0, true)
			_track_canvas.draw_arc(knot, rad + 6.0 + wave2 * 24.0, 0.0, TAU, 36, Color(0.99, 0.85, 0.30, (1.0 - wave2) * 0.58), 2.6, true)
			_track_canvas.draw_circle(knot, rad + 15.0, Color(0.98, 0.76, 0.16, 0.18 + 0.12 * pulse_global))
			_track_canvas.draw_arc(knot, rad + 11.0, 0.0, TAU, 40, Color(0.99, 0.86, 0.38, 0.55), 2.2, true)
			for r_i in range(6):
				var ang: float = _time_acc * 0.65 + float(r_i) * (TAU / 6.0)
				var rp: Vector2 = knot + Vector2(cos(ang), sin(ang)) * (rad + 14.0)
				PieceLibrary.draw_rune_glyph(_track_canvas, rp, 5.4, t + r_i, Color(0.99, 0.92, 0.50, 0.95))
		elif is_completed:
			# Tamamlanan kademeler: parlak altın sarısı rünik halka
			_track_canvas.draw_arc(knot, rad + 5.0, 0.0, TAU, 36, Color(0.98, 0.78, 0.22, 0.52), 3.2, true)
		elif is_next:
			# Bir sonraki kademe (hedefe yakınlık): hafif sarımsı rünik aydınlatma
			_track_canvas.draw_arc(knot, rad + 4.5, 0.0, TAU, 32, Color(0.95, 0.82, 0.36, 0.28 + 0.14 * pulse_global), 2.4, true)

		var fill_c: Color = _tv(Color("#5A4218"), "amber_solid", 0) if is_active else (_tc(Color("#273A26"), "card_bg") if is_completed else (_tc(Color("#28352A"), "card_bg") if is_next else _tc(Color("#1D2A24"), "card_dark")))
		var rim_c: Color = _tc(Color("#FDE047"), "border_gold") if (is_active or is_completed) else (_tc(Color("#C8A951"), "border_gold") if is_next else _tc(Color("#3E5248"), "border_stone"))

		_track_canvas.draw_circle(knot + Vector2(0, 3), rad + 2.0, Color(0, 0, 0, 0.58))
		_track_canvas.draw_circle(knot, rad, fill_c)
		_track_canvas.draw_arc(knot, rad, 0.0, TAU, 36, rim_c, 3.8 if (is_active or is_completed) else 2.2, true)

		if font != null:
			var fsz: int = 19 if t >= 100 else (23 if is_milestone else 21)
			var txt_col: Color = _tc(Color("#FEF9C3"), "text_main") if (is_active or is_completed) else (_tc(Color("#E8D9A8"), "text_main") if is_next else _tc(Color("#80948A"), "text_dim"))
			_track_canvas.draw_string(
				font,
				Vector2(knot.x - rad, knot.y + float(fsz) * 0.36),
				str(t),
				HORIZONTAL_ALIGNMENT_CENTER,
				rad * 2.0,
				fsz,
				txt_col
			)


func _draw_tether(from_pt: Vector2, to_pt: Vector2, col: Color, highlight: bool) -> void:
	var sag: float = 5.0
	var mid := (from_pt + to_pt) * 0.5 + Vector2(0.0, sag)
	var pts := PackedVector2Array()
	for i in range(9):
		var u: float = float(i) / 8.0
		pts.append((1.0 - u) * (1.0 - u) * from_pt + 2.0 * (1.0 - u) * u * mid + u * u * to_pt)
	if highlight:
		_track_canvas.draw_polyline(pts, Color(0.99, 0.80, 0.20, 0.36), 11.0, true)
	_track_canvas.draw_polyline(pts, Color(0, 0, 0, 0.50), 5.5, true)
	_track_canvas.draw_polyline(pts, col, 3.8 if highlight else 2.4, true)


func _cubic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var u: float = 1.0 - t
	return u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3


func _shake_control(ctrl: Control) -> void:
	if not ctrl.has_meta("shake_base_x"):
		ctrl.set_meta("shake_base_x", ctrl.position.x)
	var origin_x: float = float(ctrl.get_meta("shake_base_x"))
	ctrl.position.x = origin_x
	var tw := create_tween()
	tw.tween_property(ctrl, "position:x", origin_x - 6.0, 0.04)
	tw.tween_property(ctrl, "position:x", origin_x + 6.0, 0.05)
	tw.tween_property(ctrl, "position:x", origin_x - 3.0, 0.04)
	tw.tween_property(ctrl, "position:x", origin_x, 0.04)


func _spawn_claim_pop(msg: String, global_pos: Vector2) -> void:
	var pop := ThemeManager.make_title(msg, 28, "gold_light", true)
	pop.add_theme_color_override("font_outline_color", _tc(Color("#06100C"), "bg_deep"))
	pop.add_theme_constant_override("outline_size", 6)
	pop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pop.z_index = 40
	pop.size = Vector2(260, 40)
	pop.global_position = global_pos - Vector2(130, 20)
	add_child(pop)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(pop, "position:y", pop.position.y - 68.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pop, "modulate:a", 0.0, 0.75).set_delay(0.18)
	tw.finished.connect(pop.queue_free)


func _show_toast(msg: String, col: Color, hold: float = 1.3) -> void:
	if _toast_lbl == null:
		return
	_toast_lbl.text = ThemeManager.localize(msg)
	_toast_lbl.add_theme_color_override("font_color", col)
	_toast_lbl.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(hold)
	_toast_tween.tween_property(_toast_lbl, "modulate:a", 0.0, 0.30)


func _describe_reward(reward: Dictionary) -> String:
	match str(reward.get("type", "")):
		"coins":
			return "%d Altın" % int(reward.get("amount", 0))
		"booster":
			var bid: String = str(reward.get("id", ""))
			return "%s x%d" % [str(BOOSTER_NAMES.get(bid, "?")), int(reward.get("amount", 1))]
		"theme":
			var t_data: Dictionary = ThemeManager.get_theme_data(str(reward.get("id", "")))
			return str(t_data.get("name", "Tema"))
	return "?"


func _reward_icon(reward: Dictionary) -> String:
	match str(reward.get("type", "")):
		"coins":
			return "coin"
		"booster":
			return str(BOOSTER_ICON.get(str(reward.get("id", "")), "gift"))
		"theme":
			return "palette"
	return "gift"


func _scroll_to_current_tier(instant: bool = false) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_scroll) or not is_instance_valid(_track_canvas):
		return
	var target_tier: int = clampi(maxi(1, BattlePass.get_tier()), 1, BattlePass.TIER_COUNT)
	var knot: Vector2 = _get_tier_knot(target_tier)
	var view_h: float = _scroll.size.y
	var target_scroll: int = maxi(0, int(knot.y - view_h * 0.62))
	if instant:
		_scroll.scroll_vertical = target_scroll
	else:
		var tw := create_tween()
		tw.tween_property(_scroll, "scroll_vertical", target_scroll, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_initial_scroll_done = true
