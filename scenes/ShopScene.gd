extends "res://scripts/MenuPage.gd"
## Pazar (Market): Rekabetçi metalik/lacivert mağaza —
## Ana menüyle ortak yarı-gerçekçi kalıntı/metal dokusu, tabular rakamlar,
## tek kutuda "Günlük Destek" reklam akışı, etki ipuçlu nadirlik çerçeveli güçlendiriciler,
## sütunlu/mücevherli ayrı "Hazine Odası" kademesi ve sıfır en-üste-atma kaydırma koruması.

signal shop_closed

const InviteCardModalScript := preload("res://scripts/InviteCardModal.gd")
const NoticeModalScript := preload("res://scripts/NoticeModal.gd")
const ITEM_ART := preload("res://assets/art/market_boosters.webp")
const HIGH_COST_CONFIRM_THRESHOLD := 500

enum Shelf { SUPPLIES, COLLECTION, OFFERS }
var _active_shelf := Shelf.SUPPLIES
var _scroll: ScrollContainer
var _content_vb: VBoxContainer
var _pages: Array[VBoxContainer] = []
var _tabs: Array[Button] = []
var _shelf_offsets := [0, 0, 0]
var _price_buttons: Dictionary = {}
var is_overlay: bool = false
var _bg_canvas: Control
var _main_vbox: VBoxContainer
var _coin_lbl: Label = null
var _daily_timer_lbl: Label = null
var _gold_section_header: Control = null
var _odds_modal: Control = null
var _confirm_modal: Control = null
var _scroll_tween: Tween = null
var _timer_acc: float = 0.0
var _shell_built: bool = false


func _ready() -> void:
	_bg_canvas = Control.new()
	_bg_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_canvas.draw.connect(_draw_cr_backdrop)
	add_child(_bg_canvas)
	move_child(_bg_canvas, 0)

	_main_vbox = $SafeMargin/MainVBox
	ThemeManager.apply_safe_area_margins($SafeMargin, 18, 18, 18, 18)
	_main_vbox.add_theme_constant_override("separation", 10)

	BillingManager.purchase_pending.connect(_show_pending_payment)
	ThemeManager.theme_changed.connect(_on_theme_changed)
	if not BillingManager.sku_details_loaded.is_connected(_on_sku_prices_loaded):
		BillingManager.sku_details_loaded.connect(_on_sku_prices_loaded)
	_rebuild_shop()


func _process(delta: float) -> void:
	if _preview:
		return
	_timer_acc += delta
	if _timer_acc >= 1.0:
		_timer_acc = 0.0
		_update_daily_countdown()


func _page_blocked() -> bool:
	return is_overlay or is_instance_valid(_odds_modal) or is_instance_valid(_confirm_modal)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _paging():
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _confirm_modal != null and is_instance_valid(_confirm_modal):
			AudioManager.play_sfx("ui_click")
			_confirm_modal.queue_free()
			_confirm_modal = null
			return
		if _odds_modal != null and is_instance_valid(_odds_modal):
			AudioManager.play_sfx("ui_click")
			_odds_modal.queue_free()
			_odds_modal = null
			return
		AudioManager.play_sfx("ui_click")
		if is_overlay:
			shop_closed.emit()
			queue_free()
		elif not slide_to_page("res://scenes/MainMenu.tscn"):
			ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")


func _on_theme_changed(_tid: String) -> void:
	_rebuild_shop.call_deferred()


func _show_pending_payment(sku: String) -> void:
	var button: Button = _price_buttons.get(sku)
	if is_instance_valid(button):
		button.disabled = true
		button.text = ThemeManager.localize("Ödeme bekleniyor")


func _on_sku_prices_loaded(prices: Dictionary) -> void:
	for sku in prices:
		var button: Button = _price_buttons.get(sku)
		if is_instance_valid(button) and not BillingManager.pending_payment_skus.has(sku) and not str(prices[sku]).is_empty():
			button.text = str(prices[sku])


func _get_daily_countdown_text() -> String:
	var now_unix: int = int(Time.get_unix_time_from_system())
	var secs_in_day: int = posmod(now_unix, 86400)
	var rem: int = maxi(1, 86400 - secs_in_day)
	var h: int = rem / 3600
	var m: int = (rem % 3600) / 60
	var s: int = rem % 60
	return ThemeManager.localize("Yenilenme: %02d:%02d:%02d") % [h, m, s]


func _update_daily_countdown() -> void:
	if is_instance_valid(_daily_timer_lbl):
		_daily_timer_lbl.text = _get_daily_countdown_text()


## Turnuva lobisiyle ortak koyu metalik/lacivert arka plan + ince taktik ızgara ve kenar ışığı.
func _draw_cr_backdrop() -> void:
	var sz: Vector2 = _bg_canvas.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	var light: bool = ThemeManager.is_light_theme() and not is_overlay
	var base_top: Color = Color("#D7E2EE") if light else (Color(0.04, 0.08, 0.14, 0.97) if is_overlay else Color("#101E32"))
	var base_bot: Color = Color("#C4D3E4") if light else (Color(0.03, 0.05, 0.10, 0.98) if is_overlay else Color("#0A1423"))
	var bands := 8
	var bh := sz.y / float(bands)
	for i in range(bands):
		var t := float(i) / float(bands - 1)
		_bg_canvas.draw_rect(Rect2(0.0, float(i) * bh, sz.x, bh + 1.0), base_top.lerp(base_bot, t), true)

	# Düşük opaklıklı taktik ızgara (Ana Menü lobisiyle tek görsel imza)
	var grid_col := Color(0.18, 0.28, 0.42, 0.06) if light else Color(0.18, 0.83, 0.75, 0.045)
	var step := 48.0
	var gx := step
	while gx < sz.x:
		_bg_canvas.draw_line(Vector2(gx, 0.0), Vector2(gx, sz.y), grid_col, 1.0)
		gx += step
	var gy := step
	while gy < sz.y:
		_bg_canvas.draw_line(Vector2(0.0, gy), Vector2(sz.x, gy), grid_col, 1.0)
		gy += step

	# İnce altın/turkuaz kenar ışığı
	_bg_canvas.draw_circle(Vector2(sz.x * 0.5, -50.0), sz.x * 0.55, Color(0.18, 0.83, 0.75, 0.07))
	_bg_canvas.draw_rect(Rect2(0.0, 0.0, 2.5, sz.y), Color(0.91, 0.72, 0.29, 0.12), true)
	_bg_canvas.draw_rect(Rect2(sz.x - 2.5, 0.0, 2.5, sz.y), Color(0.91, 0.72, 0.29, 0.12), true)


## Tabular (sabit genişlikli) rakam + ince koyu konturlu keskin metin.
func _make_cr_text(text_val: String, font_sz: int, color: Color = Color.WHITE, centered: bool = false, outline_sz: int = 3, tabular: bool = false) -> Label:
	var lbl := ThemeManager.make_label(text_val, font_sz, color, centered)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_color_override("font_color", color)
	if tabular:
		ThemeManager.apply_tabular_num(lbl, outline_sz)
	else:
		lbl.add_theme_color_override("font_outline_color", Color("#07101C"))
		lbl.add_theme_constant_override("outline_size", outline_sz)
		lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
		lbl.add_theme_constant_override("shadow_offset_y", 1)
	return lbl


## Keskin köşeli metalik aksiyon butonu (altın / turkuaz / mor / koyu çelik).
func _make_cr_button(text_val: String, font_sz: int, style_kind: String, icon_name: String = "") -> Button:
	var b := ThemeManager.make_button(text_val, font_sz, "stone", 8, icon_name)
	var bg := Color("#C99628")
	var rim := Color("#F2CE6E")
	var lip := Color("#7A550E")
	var hover_bg := Color("#D9A634")
	var txt_col := Color("#FFFDF5")
	match style_kind:
		"teal", "green":
			bg = Color("#1A7868")
			rim = Color("#2DD4BF")
			lip = Color("#0D4A40")
			hover_bg = Color("#218F7C")
		"green_active":
			bg = Color("#1B634B")
			rim = Color("#34D399")
			lip = Color("#103D2E")
			hover_bg = bg
		"gold":
			bg = Color("#C28A1C")
			rim = Color("#F8DC82")
			lip = Color("#6B4708")
			hover_bg = Color("#D49B26")
			txt_col = Color("#FFFFFF")
		"short":
			bg = Color("#1A2B45")
			rim = Color("#395782")
			lip = Color("#0D1726")
			hover_bg = Color("#223859")
			txt_col = Color("#F89B93")
		"purple":
			bg = Color("#6D38C4")
			rim = Color("#B78BFF")
			lip = Color("#3F1B7A")
			hover_bg = Color("#7E46D9")
		"blue":
			bg = Color("#1E5599")
			rim = Color("#60A5FA")
			lip = Color("#10325E")
			hover_bg = Color("#2667B8")
		"slate":
			bg = Color("#1D2E45")
			rim = Color("#385073")
			lip = Color("#101A29")
			hover_bg = Color("#273D5C")
			txt_col = Color("#CBD9EC")

	var make_sb := func(fill_c: Color, rim_c: Color, lip_c: Color, pressed_mode: bool) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = fill_c
		sb.border_color = rim_c if not pressed_mode else lip_c
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_top = 1 if not pressed_mode else 3
		sb.border_width_bottom = 3 if not pressed_mode else 1
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 5 if not pressed_mode else 6
		sb.content_margin_bottom = 6 if not pressed_mode else 5
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
		sb.shadow_size = 2
		sb.shadow_offset = Vector2(0, 2)
		return sb

	var n_sb: StyleBoxFlat = make_sb.call(bg, rim, lip, false)
	var h_sb: StyleBoxFlat = make_sb.call(hover_bg, rim, lip, false)
	var p_sb: StyleBoxFlat = make_sb.call(bg.darkened(0.10), rim, lip, true)
	var d_sb: StyleBoxFlat = n_sb if style_kind == "green_active" else make_sb.call(Color("#1A2638"), Color("#2E4059"), Color("#0F1724"), false)
	b.add_theme_stylebox_override("normal", n_sb)
	b.add_theme_stylebox_override("hover", h_sb)
	b.add_theme_stylebox_override("pressed", p_sb)
	b.add_theme_stylebox_override("disabled", d_sb)
	b.add_theme_stylebox_override("focus", n_sb)
	b.add_theme_color_override("font_color", txt_col)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color.WHITE if style_kind == "green_active" else Color("#7E95B3"))
	b.add_theme_color_override("font_outline_color", Color("#170E03") if style_kind == "gold" else Color("#07101C"))
	b.add_theme_constant_override("outline_size", 4 if style_kind == "gold" else 3)
	var trimmed_txt := text_val.strip_edges()
	if trimmed_txt.length() > 0 and (trimmed_txt[0].is_valid_int() or trimmed_txt[0] == "+"):
		var fv := FontVariation.new()
		var base_f: Font = b.get_theme_font("font")
		if base_f != null:
			fv.base_font = base_f
			fv.opentype_features = {"tnum": 1}
			b.add_theme_font_override("font", fv)
	var gloss := ColorRect.new()
	gloss.color = Color(1.0, 1.0, 1.0, 0.14 if style_kind not in ["slate", "short"] else 0.06)
	gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
	gloss.offset_left = 6
	gloss.offset_right = -6
	gloss.offset_top = 2
	gloss.offset_bottom = 6
	b.add_child(gloss)
	return b


## Keskin metalik bölüm başlığı şeridi + sağ geri sayım/rozet.
func _make_cr_section_header(title_txt: String, accent: Color = Color("#2DD4BF"), right_badge: String = "", store_timer_ref: bool = false) -> PanelContainer:
	var bar := PanelContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0F1D30")
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
	sb.border_width_left = 3
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 10
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	bar.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 8)

	var title_lbl := _make_cr_text(title_txt, 19, Color("#F8EED3"), false, 3)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(title_lbl)

	if right_badge != "" or store_timer_ref:
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color("#091321")
		psb.border_color = Color(accent.r, accent.g, accent.b, 0.65)
		psb.set_border_width_all(1)
		psb.set_corner_radius_all(6)
		psb.content_margin_left = 8
		psb.content_margin_right = 8
		psb.content_margin_top = 2
		psb.content_margin_bottom = 2
		pill.add_theme_stylebox_override("panel", psb)
		var blbl := _make_cr_text(right_badge, 13, Color("#E8C974"), true, 2, true)
		if store_timer_ref:
			_daily_timer_lbl = blbl
		pill.add_child(blbl)
		hb.add_child(pill)

	bar.add_child(hb)
	return bar


## Keskin gömülü metalik raf tepsisi.
func _make_cr_shelf_tray(child: Control) -> PanelContainer:
	var tray := PanelContainer.new()
	tray.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb := StyleBoxFlat.new()
	var light := ThemeManager.is_light_theme() and not is_overlay
	sb.bg_color = Color("#BAC9DC") if light else Color("#0B1626")
	sb.border_color = Color("#88A0BD") if light else Color("#1E3452")
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	tray.add_theme_stylebox_override("panel", sb)
	tray.add_child(child)
	return tray


## Koyu metalik/lacivert keskin kart çerçevesi (nadirlik rengi ince üst/yan vurgu).
func _make_cr_showcase_card(border_col: Color, bg_col: Color = Color("#122238")) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 8
	sb.content_margin_bottom = 9
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.34)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 2)
	card.add_theme_stylebox_override("panel", sb)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return card


## Kırpılmış metalik vitrin podyumu (hafif ışın + koyu çelik derinlik).
func _make_sunburst_well(tint: Color, min_h: float, bg_override: Color = Color(0, 0, 0, 0)) -> PanelContainer:
	var well := PanelContainer.new()
	well.clip_contents = true
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_override if bg_override.a > 0.0 else Color("#0B1626").lerp(tint, 0.16)
	sb.border_color = Color(tint.r, tint.g, tint.b, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	well.add_theme_stylebox_override("panel", sb)
	well.custom_minimum_size.y = min_h

	var burst := Control.new()
	burst.clip_contents = true
	burst.set_anchors_preset(Control.PRESET_FULL_RECT)
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	burst.draw.connect(func() -> void:
		var c := burst.size * 0.5
		var r := maxf(burst.size.x, burst.size.y) * 0.85
		var ray_col := Color(tint.r, tint.g, tint.b, 0.13)
		var rays := 10
		for i in range(rays):
			var a0 := float(i) * TAU / float(rays)
			var a1 := a0 + TAU / float(rays * 2)
			var poly := PackedVector2Array([
				c,
				c + Vector2(cos(a0), sin(a0)) * r,
				c + Vector2(cos(a1), sin(a1)) * r,
			])
			burst.draw_colored_polygon(poly, ray_col)
		burst.draw_circle(c, minf(burst.size.x, burst.size.y) * 0.36, Color(tint.r, tint.g, tint.b, 0.12))
	)
	well.add_child(burst)
	return well


## Hazine Odası için ayrı mimari vitrin: yontulmuş altın sütunlar, kemer tacı, altın yığınları ve turkuaz mücevher parıltısı.
func _make_vault_well(min_h: float) -> PanelContainer:
	var well := _make_sunburst_well(Color("#F5C443"), min_h, Color("#151B2E"))
	var vault_deco := Control.new()
	vault_deco.clip_contents = true
	vault_deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	vault_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vault_deco.draw.connect(func() -> void:
		var sz := vault_deco.size
		if sz.x < 40.0:
			return
		var cx := sz.x * 0.5
		var pillar_w := 16.0
		var stone_c := Color("#25344E")
		var gold_c := Color("#F5C443")
		var teal_c := Color("#2DD4BF")
		# Merkezde zengin altın hazine aurası + zemin platformu
		vault_deco.draw_circle(Vector2(cx, sz.y * 0.56), sz.x * 0.36, Color(gold_c.r, gold_c.g, gold_c.b, 0.20))
		vault_deco.draw_rect(Rect2(20.0, sz.y - 14.0, sz.x - 40.0, 10.0), Color("#2C3B54"), true)
		vault_deco.draw_line(Vector2(20.0, sz.y - 14.0), Vector2(sz.x - 20.0, sz.y - 14.0), Color(gold_c.r, gold_c.g, gold_c.b, 0.80), 2.0)
		# Sol ve sağ tapınak hazine sütunları
		for px in [5.0, sz.x - pillar_w - 5.0]:
			vault_deco.draw_rect(Rect2(px, 10.0, pillar_w, sz.y - 20.0), stone_c, true)
			vault_deco.draw_rect(Rect2(px + 3.5, 14.0, 3.0, sz.y - 28.0), Color(1.0, 1.0, 1.0, 0.14), true)
			vault_deco.draw_rect(Rect2(px - 2.5, 5.0, pillar_w + 5.0, 6.0), gold_c, true)
			vault_deco.draw_rect(Rect2(px - 2.5, sz.y - 11.0, pillar_w + 5.0, 6.0), gold_c, true)
		# Üst altın kemer + kraliyet tacı amblemi
		vault_deco.draw_line(Vector2(22.0, 8.0), Vector2(sz.x - 22.0, 8.0), Color(gold_c.r, gold_c.g, gold_c.b, 0.85), 2.2)
		var crown := PackedVector2Array([
			Vector2(cx - 12.0, 15.0), Vector2(cx - 14.0, 7.0), Vector2(cx - 5.0, 11.0),
			Vector2(cx, 4.0), Vector2(cx + 5.0, 11.0), Vector2(cx + 14.0, 7.0), Vector2(cx + 12.0, 15.0)
		])
		vault_deco.draw_colored_polygon(crown, Color("#FFE28A"))
		# Sandığın iki yanında parlayan altın para sütunları
		for sx in [30.0, sz.x - 36.0]:
			for step in range(4):
				var cy := sz.y - 17.0 - float(step) * 5.0
				vault_deco.draw_rect(Rect2(sx - 6.0, cy, 12.0, 4.0), gold_c if step % 2 == 0 else Color("#D99B26"), true)
		# Köşe turkuaz mücevher elmasları + 4 köşeli yıldız parıltıları
		for dp in [Vector2(34.0, 26.0), Vector2(sz.x - 34.0, 26.0)]:
			var d := 5.5
			var gem_poly := PackedVector2Array([
				dp + Vector2(0, -d), dp + Vector2(d * 0.78, 0),
				dp + Vector2(0, d), dp + Vector2(-d * 0.78, 0)
			])
			vault_deco.draw_colored_polygon(gem_poly, Color(teal_c.r, teal_c.g, teal_c.b, 0.92))
			vault_deco.draw_circle(dp, d * 2.0, Color(teal_c.r, teal_c.g, teal_c.b, 0.20))
		for sp in [Vector2(48.0, 20.0), Vector2(sz.x - 48.0, 22.0), Vector2(44.0, sz.y - 36.0), Vector2(sz.x - 44.0, sz.y - 36.0)]:
			vault_deco.draw_line(sp + Vector2(-4.0, 0), sp + Vector2(4.0, 0), Color("#FFF6D1"), 1.6)
			vault_deco.draw_line(sp + Vector2(0, -4.0), sp + Vector2(0, 4.0), Color("#FFF6D1"), 1.6)
	)
	well.add_child(vault_deco)
	return well


func _attach_sold_overlay(well: Control, badge_text: String = "ALINDI") -> void:
	var veil := ColorRect.new()
	veil.color = Color(0.04, 0.14, 0.10, 0.62)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("#145C46")
	psb.border_color = Color("#2DD4BF")
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(7)
	psb.content_margin_left = 8
	psb.content_margin_right = 8
	psb.content_margin_top = 3
	psb.content_margin_bottom = 3
	pill.add_theme_stylebox_override("panel", psb)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 4)
	hb.add_child(ThemeManager.make_icon("check", 15, Color.WHITE))
	hb.add_child(_make_cr_text(badge_text, 12, Color.WHITE, true, 2))
	pill.add_child(hb)
	cc.add_child(pill)
	veil.add_child(cc)
	well.add_child(veil)


func _make_ribbon_tag(label_txt: String, bg_col: Color, tabular: bool = false) -> PanelContainer:
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = bg_col.lightened(0.38)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	tag.add_theme_stylebox_override("panel", sb)
	tag.add_child(_make_cr_text(label_txt, 12, Color.WHITE, true, 2, tabular))
	return tag


func _play_purchase_juice(card_node: Control) -> void:
	if not is_instance_valid(card_node) or ThemeManager.reduced_motion or DisplayServer.get_name() == "headless":
		return
	card_node.pivot_offset = card_node.size * 0.5
	var tw := card_node.create_tween()
	tw.tween_property(card_node, "scale", Vector2(1.06, 1.06), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card_node, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _scroll_to_gold_treasury() -> void:
	if _active_shelf != Shelf.SUPPLIES:
		_select_shelf(Shelf.SUPPLIES)
	_scroll_to_gold_deferred.call_deferred()


func _scroll_to_gold_deferred() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_scroll) or not is_instance_valid(_gold_section_header):
		return
	var target_y: int = maxi(0, int(_gold_section_header.position.y) - 8)
	if ThemeManager.reduced_motion or DisplayServer.get_name() == "headless":
		ThemeManager.sync_touch_scroll(_scroll, target_y)
		return
	if _scroll_tween != null and _scroll_tween.is_running():
		_scroll_tween.kill()
	var start_y := float(_scroll.scroll_vertical)
	_scroll_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_scroll_tween.tween_method(func(v: float) -> void:
		if is_instance_valid(_scroll):
			ThemeManager.sync_touch_scroll(_scroll, int(round(v)))
	, start_y, float(target_y), 0.35)
	_play_purchase_juice(_gold_section_header)


func _confirm_high_cost_gold(item_title: String, cost: int, on_confirm: Callable) -> void:
	if is_instance_valid(_confirm_modal):
		return
	if DisplayServer.get_name() == "headless":
		on_confirm.call()
		return
	AudioManager.play_ui_click()
	var m: Control = NoticeModalScript.new()
	m.title_text = "SATIN ALMAYI ONAYLA"
	m.body_lines = [ThemeManager.localize("%s (%d Altın) satın alınsın mı?") % [ThemeManager.localize(item_title), cost]]
	m.primary_text = "ONAYLA"
	m.secondary_text = "VAZGEÇ"
	m.icon_name = "coin"
	_confirm_modal = m
	m.primary_pressed.connect(func() -> void:
		_confirm_modal = null
		on_confirm.call()
	)
	m.closed.connect(func() -> void:
		if _confirm_modal == m:
			_confirm_modal = null
	)
	add_child(m)


func _apply_tab_style(tab_btn: Button, selected: bool) -> void:
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("#1A3554") if selected else Color("#0F1D30")
	tsb.border_color = Color("#E8B94B") if selected else Color("#243A57")
	tsb.border_width_left = 1
	tsb.border_width_right = 1
	tsb.border_width_top = 2 if selected else 1
	tsb.border_width_bottom = 3 if selected else 2
	tsb.set_corner_radius_all(8)
	tsb.content_margin_left = 8
	tsb.content_margin_right = 8
	tsb.content_margin_top = 6
	tsb.content_margin_bottom = 8
	tab_btn.add_theme_stylebox_override("normal", tsb)
	tab_btn.add_theme_stylebox_override("hover", tsb)
	tab_btn.add_theme_stylebox_override("pressed", tsb)
	tab_btn.add_theme_stylebox_override("focus", tsb)
	tab_btn.add_theme_color_override("font_color", Color("#FFF6D8") if selected else Color("#8CA5C4"))
	tab_btn.add_theme_color_override("font_outline_color", Color("#07101C"))
	tab_btn.add_theme_constant_override("outline_size", 3)
	var m: ColorRect = tab_btn.get_node_or_null("ShelfMarker")
	if m != null:
		m.visible = selected


func _select_shelf(idx: int) -> void:
	if is_instance_valid(_scroll):
		_shelf_offsets[_active_shelf] = _scroll.scroll_vertical
	_active_shelf = idx as Shelf
	for n in _pages.size():
		_pages[n].visible = n == idx
		_tabs[n].set_pressed_no_signal(n == idx)
		_apply_tab_style(_tabs[n], n == idx)
	_restore_scroll_after_layout(_shelf_offsets[idx])


func _restore_scroll_after_layout(target_y: int) -> void:
	if not is_instance_valid(_scroll):
		return
	ThemeManager.sync_touch_scroll(_scroll, target_y)
	_restore_scroll_deferred.call_deferred(target_y)


func _restore_scroll_deferred(target_y: int) -> void:
	await get_tree().process_frame
	if is_instance_valid(_scroll):
		ThemeManager.sync_touch_scroll(_scroll, target_y)
	await get_tree().process_frame
	if is_instance_valid(_scroll):
		ThemeManager.sync_touch_scroll(_scroll, target_y)


func _ensure_shell() -> void:
	if _shell_built and is_instance_valid(_scroll) and is_instance_valid(_content_vb) and _pages.size() == 3:
		return
	_shell_built = true
	_pages.clear()
	_tabs.clear()
	for ch in _main_vbox.get_children():
		_main_vbox.remove_child(ch)
		ch.queue_free()

	# 1) SABİT METALİK ÜST KAYNAK ÇUBUĞU (Geri + PAZAR + Tabular Altın + Turkuaz '+')
	var header_panel := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("#0D1B2E")
	hsb.border_color = Color("#2B486B")
	hsb.border_width_left = 1
	hsb.border_width_right = 1
	hsb.border_width_top = 1
	hsb.border_width_bottom = 3
	hsb.set_corner_radius_all(10)
	hsb.content_margin_left = 10
	hsb.content_margin_right = 10
	hsb.content_margin_top = 7
	hsb.content_margin_bottom = 7
	header_panel.add_theme_stylebox_override("panel", hsb)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 8)

	var back_btn := ThemeManager.make_back_button(func() -> void:
		if is_overlay:
			shop_closed.emit()
			queue_free()
		elif not slide_to_page("res://scenes/MainMenu.tscn"):
			ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")
	)
	top_bar.add_child(back_btn)

	var title_lbl := _make_cr_text("PAZAR", 30, Color("#F5D88A"), true, 4)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_lbl)

	var coin_pill := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color("#08111F")
	csb.border_color = Color("#C9A24B")
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(8)
	csb.content_margin_left = 10
	csb.content_margin_right = 5
	csb.content_margin_top = 4
	csb.content_margin_bottom = 4
	coin_pill.add_theme_stylebox_override("panel", csb)
	coin_pill.custom_minimum_size = Vector2(158, 48)
	_coin_lbl = _make_cr_text(str(GameState.coins), 21, Color("#FFE28A"), true, 3, true)
	var cp_hb := HBoxContainer.new()
	cp_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	cp_hb.add_theme_constant_override("separation", 6)
	cp_hb.add_child(ThemeManager.make_icon("coin", 22, Color.WHITE))
	_coin_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cp_hb.add_child(_coin_lbl)
	var plus_btn := _make_cr_button("+", 20, "teal")
	plus_btn.custom_minimum_size = Vector2(34, 34)
	plus_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_scroll_to_gold_treasury()
	)
	cp_hb.add_child(plus_btn)
	coin_pill.add_child(cp_hb)
	top_bar.add_child(coin_pill)
	header_panel.add_child(top_bar)
	_main_vbox.add_child(header_panel)

	# 2) 3 KESKİN METALİK SEKME
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 8)
	_main_vbox.add_child(nav)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ThemeManager.enable_touch_scroll(_scroll)

	_content_vb = VBoxContainer.new()
	_content_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vb.add_theme_constant_override("separation", 14)
	_scroll.add_child(_content_vb)
	_main_vbox.add_child(_scroll)

	var names := ["Malzemeler", "Koleksiyon", "Teklifler"]
	var icons := ["hammer", "palette", "gift"]
	for i in names.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 12)
		page.visible = i == _active_shelf
		_content_vb.add_child(page)
		_pages.append(page)

		var tab := ThemeManager.make_button(names[i], 18, "stone", 8, icons[i])
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 56
		var marker := ColorRect.new()
		marker.name = "ShelfMarker"
		marker.color = Color("#2DD4BF")
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.add_child(marker)
		marker.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		marker.offset_left = 14
		marker.offset_right = -14
		marker.offset_top = -5
		marker.offset_bottom = -2
		marker.visible = i == _active_shelf
		nav.add_child(tab)
		_tabs.append(tab)
		_apply_tab_style(tab, i == _active_shelf)
		tab.set_pressed_no_signal(i == _active_shelf)
		tab.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			_select_shelf(i)
		)


func _rebuild_shop() -> void:
	_price_buttons.clear()
	_daily_timer_lbl = null
	_gold_section_header = null
	if is_instance_valid(_bg_canvas):
		_bg_canvas.queue_redraw()
	var saved_y: int = _scroll.scroll_vertical if is_instance_valid(_scroll) else _shelf_offsets[_active_shelf]
	_shelf_offsets[_active_shelf] = saved_y

	_ensure_shell()
	if is_instance_valid(_coin_lbl):
		_coin_lbl.text = str(GameState.coins)
	for p in _pages:
		for ch in p.get_children():
			p.remove_child(ch)
			ch.queue_free()

	# =========================================================================
	# RAF 0 — MALZEMELER: Tek "GÜNLÜK DESTEK" kutusu + Etki İpuçlu Jokerler + 3 Kademeli Hazine
	# =========================================================================
	var ads_left: int = AdManager.get_shop_rewarded_left()
	_pages[Shelf.SUPPLIES].add_child(_make_cr_section_header(
		"GÜNLÜK DESTEK",
		Color("#2DD4BF"),
		_get_daily_countdown_text(),
		true
	))
	_pages[Shelf.SUPPLIES].add_child(_make_daily_support_box(ads_left))

	_pages[Shelf.SUPPLIES].add_child(_make_cr_section_header("JOKER KARTLARI", Color("#E8B94B")))
	var boost_grid := GridContainer.new()
	boost_grid.columns = 2
	boost_grid.add_theme_constant_override("h_separation", 8)
	boost_grid.add_theme_constant_override("v_separation", 8)
	boost_grid.add_child(_make_booster_card("hammer", "ÇEKİÇ", "1 taşı kırar"))
	boost_grid.add_child(_make_booster_card("rotate", "DÖNDÜR", "Parçayı 90° çevirir"))
	boost_grid.add_child(_make_booster_card("refresh", "YENİLE", "3 yeni parça verir"))
	boost_grid.add_child(_make_booster_card("bomb", "BOMBA", "3×3 alanı temizler"))
	var loadout_vb := VBoxContainer.new()
	loadout_vb.add_theme_constant_override("separation", 8)
	loadout_vb.add_child(boost_grid)
	loadout_vb.add_child(_make_streak_freeze_card())
	_pages[Shelf.SUPPLIES].add_child(_make_cr_shelf_tray(loadout_vb))

	_gold_section_header = _make_cr_section_header("ALTIN HAZİNESİ", Color("#E8B94B"))
	_pages[Shelf.SUPPLIES].add_child(_gold_section_header)
	var gold_vb := VBoxContainer.new()
	gold_vb.add_theme_constant_override("separation", 8)
	var gold_top := HBoxContainer.new()
	gold_top.add_theme_constant_override("separation", 8)
	gold_top.add_child(_make_coin_pack_card("coin_bag", "ALTIN KESESİ", BillingManager.COINS_SMALL, "", false))
	gold_top.add_child(_make_coin_pack_card("coin_chest", "HAZİNE SANDIĞI", BillingManager.COINS_MEDIUM, "EN POPÜLER", false))
	gold_vb.add_child(gold_top)
	# Hazine Odası: sütunlu, mücevherli ve tam genişlikli ayrı en üst kademe!
	gold_vb.add_child(_make_vault_coin_card("HAZİNE ODASI", BillingManager.COINS_LARGE))
	_pages[Shelf.SUPPLIES].add_child(_make_cr_shelf_tray(gold_vb))

	# =========================================================================
	# RAF 1 — KOLEKSİYON
	# =========================================================================
	_pages[Shelf.COLLECTION].add_child(_make_cr_section_header("Klan logoları", Color("#38BDF8")))
	var logos := HBoxContainer.new()
	logos.add_theme_constant_override("separation", 8)
	for id in range(GameState.FREE_CLAN_LOGOS, GameState.CLAN_LOGO_NAMES.size()):
		var enamel: Color = [Color("#38BDF8"), Color("#E05A5A"), Color("#A78BFA")][id - GameState.FREE_CLAN_LOGOS]
		var owned_now := GameState.owns_clan_logo(id)
		var card := _make_cr_showcase_card(Color("#2DD4BF") if owned_now else enamel, Color("#122238"))
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 6)

		var well := _make_sunburst_well(enamel, 98)
		var emblem := Control.new()
		emblem.custom_minimum_size.y = 86
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		emblem.draw.connect(func() -> void:
			var center := emblem.size * 0.5
			emblem.draw_arc(center, 37, 0, TAU, 48, Color("#E8B94B"), 1.8, true)
			ClayArt.shield(emblem, center, 62, enamel.lightened(0.14), id)
		)
		well.add_child(emblem)
		if owned_now:
			_attach_sold_overlay(well, "ALINDI")
		column.add_child(well)
		column.add_child(_make_cr_text(GameState.CLAN_LOGO_NAMES[id], 16, Color.WHITE, true, 3))

		var can_buy_logo := (not owned_now) and GameState.coins >= GameState.CLAN_LOGO_PRICE
		var buy := _make_cr_button(
			"ALINDI" if owned_now else str(GameState.CLAN_LOGO_PRICE),
			16,
			"green_active" if owned_now else ("gold" if can_buy_logo else "short"),
			"check" if owned_now else "coin"
		)
		buy.custom_minimum_size.y = 44
		buy.disabled = owned_now
		var logo_name: String = str(GameState.CLAN_LOGO_NAMES[id])
		var try_buy_logo := func() -> void:
			if ThemeManager.was_recent_scroll_drag() or GameState.owns_clan_logo(id):
				return
			if GameState.coins < GameState.CLAN_LOGO_PRICE:
				AudioManager.play_cancel()
				_scroll_to_gold_treasury()
				return
			_confirm_high_cost_gold(logo_name, GameState.CLAN_LOGO_PRICE, func() -> void:
				if GameState.buy_clan_logo(id):
					AudioManager.play_purchase()
					_rebuild_shop.call_deferred()
			)
		buy.pressed.connect(try_buy_logo)
		if not owned_now:
			ThemeManager.bind_card_tap(card, try_buy_logo)
		column.add_child(buy)
		card.add_child(column)
		logos.add_child(card)
	_pages[Shelf.COLLECTION].add_child(_make_cr_shelf_tray(logos))

	_pages[Shelf.COLLECTION].add_child(_make_weekly_vip_banners_section())

	_pages[Shelf.COLLECTION].add_child(_make_cr_section_header("TAŞ KAPLAMALARI", Color("#2DD4BF")))
	var skins_vb := VBoxContainer.new()
	skins_vb.add_theme_constant_override("separation", 8)
	for sid_var in PieceLibrary.SKIN_ORDER:
		skins_vb.add_child(_make_skin_card(str(sid_var)))
	_pages[Shelf.COLLECTION].add_child(_make_cr_shelf_tray(skins_vb))

	_pages[Shelf.COLLECTION].add_child(_make_cr_section_header("TEMALAR", Color("#A78BFA")))
	var themes_vb := VBoxContainer.new()
	themes_vb.add_theme_constant_override("separation", 8)
	for tid_var in ThemeManager.THEME_ORDER:
		themes_vb.add_child(_make_theme_card(str(tid_var)))
	_pages[Shelf.COLLECTION].add_child(_make_cr_shelf_tray(themes_vb))

	# =========================================================================
	# RAF 2 — TEKLİFLER
	# =========================================================================
	_pages[Shelf.OFFERS].add_child(_make_cr_section_header("ÖZEL TEKLİFLER", Color("#A78BFA")))
	_pages[Shelf.OFFERS].add_child(_make_vip_card())
	if GameState.is_starter_pack_available():
		_pages[Shelf.OFFERS].add_child(_make_starter_card())
	if not GameState.vip:
		_pages[Shelf.OFFERS].add_child(_make_no_ads_card())

	_pages[Shelf.OFFERS].add_child(_make_cr_section_header("GÜNLÜK ÇARK", Color("#2DD4BF")))
	_pages[Shelf.OFFERS].add_child(_make_daily_wheel_card())
	_pages[Shelf.OFFERS].add_child(_make_ad_road_card())

	var restore_btn := _make_cr_button("SATIN ALIMLARI GERİ YÜKLE", 15, "slate", "refresh")
	restore_btn.custom_minimum_size = Vector2(0, 48)
	restore_btn.pressed.connect(func() -> void:
		if ThemeManager.was_recent_scroll_drag():
			return
		AudioManager.play_ui_click()
		BillingManager.restore_purchases()
		restore_btn.text = ThemeManager.localize("KONTROL EDİLDİ")
		restore_btn.disabled = true
	)
	_pages[Shelf.OFFERS].add_child(restore_btn)

	_restore_scroll_after_layout(saved_y)


## Tüm ödüllü reklam akışını tek sakin "GÜNLÜK DESTEK" metalik kutusunda toplar (sarı buton kalabalığı yok).
func _make_daily_support_box(ads_left: int) -> PanelContainer:
	var active := ads_left > 0
	var card := _make_cr_showcase_card(Color("#2DD4BF") if active else Color("#2C425E"), Color("#0F2334") if active else Color("#101D2E"))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 8)
	top_hb.add_child(ThemeManager.make_relic_medallion("gift", 36, 20, Color("#2DD4BF") if active else Color("#475569"), Color("#FFE699") if active else Color("#94A3B8")))
	var title_lbl := _make_cr_text("ÜCRETSİZ", 16, Color("#5EEAD4") if active else Color("#8CA5C4"), false, 2)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(title_lbl)
	top_hb.add_child(_make_ribbon_tag("%d/%d" % [ads_left, AdManager.DAILY_SHOP_REWARDED_LIMIT], Color("#134E4A") if active else Color("#1E293B"), true))
	vb.add_child(top_hb)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)

	var joker_btn := _make_cr_button(
		("ÜCRETSİZ JOKER") if active else "ALINDI",
		15,
		"teal" if active else "green_active",
		"video" if active else "check"
	)
	joker_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	joker_btn.custom_minimum_size.y = 46
	joker_btn.disabled = not active
	joker_btn.pressed.connect(func() -> void:
		if ThemeManager.was_recent_scroll_drag() or joker_btn.disabled:
			return
		joker_btn.disabled = true
		AdManager.show_rewarded("shop_booster", func(completed: bool) -> void:
			if completed:
				AdManager.consume_shop_rewarded()
				GameState.grant_free_lowest_booster()
				AudioManager.play_purchase()
			_rebuild_shop.call_deferred()
		)
	)
	actions.add_child(joker_btn)

	var gold_btn := _make_cr_button(
		"+25 ALTIN" if active else "ALINDI",
		15,
		"blue" if active else "green_active",
		"coin" if active else "check"
	)
	gold_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gold_btn.custom_minimum_size.y = 46
	gold_btn.disabled = not active
	gold_btn.pressed.connect(func() -> void:
		if ThemeManager.was_recent_scroll_drag() or gold_btn.disabled:
			return
		gold_btn.disabled = true
		AdManager.show_rewarded("shop_coins", func(completed: bool) -> void:
			if completed:
				AdManager.consume_shop_rewarded()
				GameState.add_coins(25, true)
				AudioManager.play_purchase()
			_rebuild_shop.call_deferred()
		)
	)
	actions.add_child(gold_btn)

	vb.add_child(actions)
	card.add_child(vb)
	return card


## Güçlendirici kartı: nadirlik çerçevesi + tabular stok (x21) + kısa maç etkisi ipucu.
func _make_booster_card(booster_id: String, short_name: String, effect_hint: String) -> PanelContainer:
	var cost: int = int(GameState.BOOSTER_COSTS[booster_id])
	var owned: int = GameState.get_booster_count(booster_id)
	var can_afford: bool = (GameState.coins >= cost)
	var slot: int = {"hammer": 0, "rotate": 1, "refresh": 2, "bomb": 3}[booster_id]
	var accent: Color = [Color("#2DD4BF"), Color("#38BDF8"), Color("#A78BFA"), Color("#F59E0B")][slot]
	var art_bg: Color = [Color("#062E30"), Color("#0B1831"), Color("#270E36"), Color("#321620")][slot]

	var card := _make_cr_showcase_card(accent if can_afford else accent.darkened(0.40), Color("#112036"))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 5)

	var head_hb := HBoxContainer.new()
	head_hb.add_theme_constant_override("separation", 6)
	var name_lbl := _make_cr_text(short_name, 16, Color("#FFF7DC"), false, 3)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_hb.add_child(name_lbl)
	var qty_tag := _make_ribbon_tag("x%d" % owned, Color("#123836") if owned > 0 else Color("#0D1829"), true)
	head_hb.add_child(qty_tag)
	vb.add_child(head_hb)

	var well := _make_sunburst_well(accent, 96)
	var center_box := CenterContainer.new()
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var portrait := PanelContainer.new()
	portrait.clip_contents = true
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.custom_minimum_size = Vector2(82, 82)
	var psb := StyleBoxFlat.new()
	psb.bg_color = art_bg
	psb.border_color = accent
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(8)
	portrait.add_theme_stylebox_override("panel", psb)
	var illustration := TextureRect.new()
	var asset := AtlasTexture.new()
	asset.atlas = ITEM_ART
	asset.region = Rect2((slot % 2) * 384, floori(slot / 2.0) * 384, 384, 384)
	asset.filter_clip = true
	illustration.texture = asset
	illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	illustration.custom_minimum_size = Vector2(76, 76)
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.add_child(illustration)
	center_box.add_child(portrait)
	well.add_child(center_box)
	vb.add_child(well)

	# Maçta ne değiştirir? Kısa etki ipucu
	var hint_lbl := _make_cr_text(effect_hint, 13, Color("#9FB8D6"), true, 2)
	vb.add_child(hint_lbl)

	var buy_btn := _make_cr_button("%d" % cost, 17, "gold" if can_afford else "short", "coin")
	buy_btn.custom_minimum_size = Vector2(0, 42)
	var do_buy := func() -> void:
		if ThemeManager.was_recent_scroll_drag():
			return
		if GameState.coins < cost:
			AudioManager.play_cancel()
			_scroll_to_gold_treasury()
			return
		if GameState.buy_booster(booster_id):
			AudioManager.play_sfx("purchase")
			if is_instance_valid(_coin_lbl):
				_coin_lbl.text = str(GameState.coins)
			var new_owned := GameState.get_booster_count(booster_id)
			var qty_lbl := qty_tag.get_child(0) as Label
			if qty_lbl != null:
				qty_lbl.text = "x%d" % new_owned
			_play_purchase_juice(card)
			if GameState.coins < cost:
				_rebuild_shop.call_deferred()
		else:
			AudioManager.play_sfx("cancel")
	buy_btn.pressed.connect(do_buy)
	ThemeManager.bind_card_tap(card, do_buy)
	vb.add_child(buy_btn)
	card.add_child(vb)
	return card


## Seri Dondurma: tam genişlikli metalik savunma kartı + etki ipucu + tabular stok.
func _make_streak_freeze_card() -> PanelContainer:
	var owned: int = GameState.streak_freezes
	var max_f: int = GameState.MAX_STREAK_FREEZES
	var cost: int = GameState.STREAK_FREEZE_COST
	var is_full: bool = owned >= max_f
	var can_afford: bool = (not is_full) and (GameState.coins >= cost)

	var card := _make_cr_showcase_card(Color("#2DD4BF") if is_full else Color("#38BDF8"), Color("#112238"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)

	var med := ThemeManager.make_relic_medallion("flame", 56, 30, Color("#38BDF8"), Color("#7DD3FC"))
	hb.add_child(med)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	var title_hb := HBoxContainer.new()
	title_hb.add_theme_constant_override("separation", 8)
	title_hb.add_child(_make_cr_text("SERİ DONDURMA", 16, Color("#E5F4FF"), false, 3))
	title_hb.add_child(_make_ribbon_tag("%d/%d" % [owned, max_f], Color("#153B5E"), true))
	vb.add_child(title_hb)
	vb.add_child(_make_cr_text("1 gün seriyi korur", 13, Color("#9FB8D6"), false, 2))
	hb.add_child(vb)

	if is_full:
		var full_btn := _make_cr_button("DOLU", 15, "green_active", "check")
		full_btn.disabled = true
		full_btn.custom_minimum_size = Vector2(124, 44)
		hb.add_child(full_btn)
	else:
		var buy_btn := _make_cr_button("%d" % cost, 17, "gold" if can_afford else "short", "coin")
		buy_btn.custom_minimum_size = Vector2(124, 44)
		var do_buy := func() -> void:
			if ThemeManager.was_recent_scroll_drag():
				return
			if GameState.coins < cost:
				AudioManager.play_cancel()
				_scroll_to_gold_treasury()
				return
			if GameState.buy_streak_freeze():
				AudioManager.play_sfx("purchase")
				_play_purchase_juice(card)
				_rebuild_shop.call_deferred()
			else:
				AudioManager.play_sfx("cancel")
		buy_btn.pressed.connect(do_buy)
		ThemeManager.bind_card_tap(card, do_buy)
		hb.add_child(buy_btn)

	card.add_child(hb)
	return card


## Altın Kesesi & Hazine Sandığı kartları (2'li üst sıra).
func _make_coin_pack_card(art_name: String, title_txt: String, amount: int, ribbon_txt: String, _is_vault: bool) -> PanelContainer:
	var is_pop := ribbon_txt == "EN POPÜLER"
	var accent := Color("#A78BFA") if is_pop else Color("#38BDF8")
	var card := _make_cr_showcase_card(accent, Color("#122238"))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)

	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.custom_minimum_size = Vector2(0, 24)
	if ribbon_txt != "":
		head.add_child(_make_ribbon_tag(ribbon_txt, Color("#5B21B6")))
	vb.add_child(head)

	var well := _make_sunburst_well(Color("#E8B94B") if is_pop else Color("#38BDF8"), 102)
	var art_cc := CenterContainer.new()
	art_cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art_rect := TextureRect.new()
	art_rect.texture = ThemeManager.get_art(art_name)
	art_rect.custom_minimum_size = Vector2(86, 82)
	art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_cc.add_child(art_rect)
	well.add_child(art_cc)
	vb.add_child(well)

	vb.add_child(_make_cr_text(title_txt, 14, Color("#CFE0F5"), true, 2))
	vb.add_child(_make_cr_text("+%d" % amount, 22, Color("#FFE28A"), true, 3, true))

	var sku: String = BillingManager.SKU_COINS_500 if amount <= BillingManager.COINS_SMALL else BillingManager.SKU_COINS_1500
	var price_lbl: String = BillingManager.get_formatted_price(sku, "SATIN AL")
	var get_btn := _make_cr_button(price_lbl, 17, "gold", "shop")
	_price_buttons[sku] = get_btn
	if BillingManager.pending_payment_skus.has(sku):
		_show_pending_payment(sku)
	get_btn.custom_minimum_size = Vector2(0, 44)
	var do_iap := func() -> void:
		if ThemeManager.was_recent_scroll_drag() or get_btn.disabled:
			return
		get_btn.disabled = true
		BillingManager.purchase_product(sku, func(ok: bool) -> void:
			if ok:
				AudioManager.play_purchase()
			_rebuild_shop.call_deferred()
		)
	get_btn.pressed.connect(do_iap)
	ThemeManager.bind_card_tap(card, do_iap)
	vb.add_child(get_btn)
	card.add_child(vb)
	return card


## Hazine Odası: Hazine Sandığı'ndan net biçimde ayrılan sütunlu, mücevherli ve çift altın çerçeveli en üst kademe.
func _make_vault_coin_card(title_txt: String, amount: int) -> PanelContainer:
	var card := _make_cr_showcase_card(Color("#F5C443"), Color("#192236"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)

	var well := _make_vault_well(106)
	well.custom_minimum_size = Vector2(168, 106)
	var art_rect := TextureRect.new()
	art_rect.texture = ThemeManager.get_art("coin_chest")
	art_rect.custom_minimum_size = Vector2(104, 92)
	art_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.add_child(art_rect)
	hb.add_child(well)

	var info_vb := VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	info_vb.add_theme_constant_override("separation", 4)
	var badge_hb := HBoxContainer.new()
	badge_hb.add_theme_constant_override("separation", 6)
	badge_hb.add_child(_make_ribbon_tag("EN İYİ DEĞER", Color("#B45309")))
	info_vb.add_child(badge_hb)
	info_vb.add_child(_make_cr_text(title_txt, 17, Color("#FFF7DC"), false, 3))
	info_vb.add_child(_make_cr_text("+%d" % amount, 26, Color("#FFE28A"), false, 4, true))

	var sku: String = BillingManager.SKU_COINS_5000
	var price_lbl: String = BillingManager.get_formatted_price(sku, "SATIN AL")
	var get_btn := _make_cr_button(price_lbl, 17, "gold", "shop")
	_price_buttons[sku] = get_btn
	if BillingManager.pending_payment_skus.has(sku):
		_show_pending_payment(sku)
	get_btn.custom_minimum_size = Vector2(0, 44)
	var do_iap := func() -> void:
		if ThemeManager.was_recent_scroll_drag() or get_btn.disabled:
			return
		get_btn.disabled = true
		BillingManager.purchase_product(sku, func(ok: bool) -> void:
			if ok:
				AudioManager.play_purchase()
			_rebuild_shop.call_deferred()
		)
	get_btn.pressed.connect(do_iap)
	ThemeManager.bind_card_tap(card, do_iap)
	info_vb.add_child(get_btn)

	hb.add_child(info_vb)
	card.add_child(hb)
	return card


func _make_no_ads_card() -> PanelContainer:
	var card := _make_cr_showcase_card(Color("#2DD4BF") if GameState.no_ads else Color("#E8B94B"), Color("#192233"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)

	var med := ThemeManager.make_relic_medallion("noads", 64, 34, Color("#E8B94B"), Color("#FFE699"))
	hb.add_child(med)

	var na_vb := VBoxContainer.new()
	na_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	na_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	na_vb.add_theme_constant_override("separation", 3)
	na_vb.add_child(_make_cr_text("NO ADS", 22, Color("#FFE28A"), false, 3))
	var na_sub := ThemeManager.make_label("Oyun arası reklamlar kalkar. Ödüllü reklamlar isteğe bağlı kalır.", 14, Color("#C6D4E6"))
	na_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	na_vb.add_child(na_sub)
	hb.add_child(na_vb)

	if GameState.no_ads:
		var badge := _make_cr_button("AKTİF", 17, "green_active", "check")
		badge.disabled = true
		badge.custom_minimum_size = Vector2(150, 48)
		hb.add_child(badge)
	else:
		var na_price: String = BillingManager.get_formatted_price(BillingManager.SKU_NO_ADS, "REKLAMSIZ AÇ")
		var buy_na := _make_cr_button(na_price, 16, "gold", "star")
		_price_buttons[BillingManager.SKU_NO_ADS] = buy_na
		if BillingManager.pending_payment_skus.has(BillingManager.SKU_NO_ADS):
			_show_pending_payment(BillingManager.SKU_NO_ADS)
		buy_na.custom_minimum_size = Vector2(158, 48)
		var do_noads := func() -> void:
			if ThemeManager.was_recent_scroll_drag() or buy_na.disabled:
				return
			buy_na.disabled = true
			BillingManager.purchase_product(BillingManager.SKU_NO_ADS, func(ok: bool) -> void:
				if ok:
					AudioManager.play_sfx("purchase")
				_rebuild_shop.call_deferred()
			)
		buy_na.pressed.connect(do_noads)
		ThemeManager.bind_card_tap(card, do_noads)
		hb.add_child(buy_na)

	card.add_child(hb)
	return card


func _make_skin_card(skin_id: String) -> PanelContainer:
	var s_data: Dictionary = PieceLibrary.get_skin_data(skin_id)
	var cost: int = int(s_data.get("cost", 0))
	var style_id: int = int(s_data.get("style", PieceLibrary.BLOCK_STYLE_FACETED))
	var unlocked: bool = GameState.is_skin_unlocked(skin_id)
	var equipped: bool = (GameState.active_skin == skin_id)
	var can_afford: bool = (GameState.coins >= cost)
	var skin_name: String = str(s_data.get("name", skin_id))

	var card := _make_cr_showcase_card(Color("#2DD4BF") if equipped else Color("#2B466B"), Color("#122238"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)

	var preview_well := PanelContainer.new()
	preview_well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pwsb := StyleBoxFlat.new()
	pwsb.bg_color = Color("#091321")
	pwsb.border_color = Color("#284366")
	pwsb.set_border_width_all(1)
	pwsb.set_corner_radius_all(8)
	pwsb.content_margin_left = 6
	pwsb.content_margin_right = 6
	pwsb.content_margin_top = 4
	pwsb.content_margin_bottom = 4
	preview_well.add_theme_stylebox_override("panel", pwsb)
	var preview := Control.new()
	preview.custom_minimum_size = Vector2(128, 44)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.draw.connect(func() -> void:
		var pals: Array = ["jade", "ruby", "sapphire"]
		for k in range(3):
			var r := Rect2(Vector2(float(k) * 43.0, 2.0), Vector2(40.0, 40.0))
			PieceLibrary.draw_relic_tile(preview, r, str(pals[k]), k, 1.0, 0.0, false, style_id)
	)
	preview_well.add_child(preview)
	hb.add_child(preview_well)

	var name_lbl := _make_cr_text(skin_name, 18, Color("#FFE791") if equipped else Color.WHITE, false, 3)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(name_lbl)

	if equipped:
		var eq_btn := _make_cr_button("AKTİF", 16, "green_active", "check")
		eq_btn.disabled = true
		eq_btn.custom_minimum_size = Vector2(128, 46)
		hb.add_child(eq_btn)
	elif unlocked:
		var use_btn := _make_cr_button("KUŞAN", 17, "blue", "palette")
		use_btn.custom_minimum_size = Vector2(128, 46)
		var do_use := func() -> void:
			if ThemeManager.was_recent_scroll_drag():
				return
			AudioManager.play_sfx("ui_click")
			GameState.unlock_and_equip_skin(skin_id, 0)
			_rebuild_shop.call_deferred()
		use_btn.pressed.connect(do_use)
		ThemeManager.bind_card_tap(card, do_use)
		hb.add_child(use_btn)
	else:
		var buy_btn := _make_cr_button("%d" % cost, 17, "gold" if can_afford else "short", "coin")
		buy_btn.custom_minimum_size = Vector2(128, 46)
		var do_buy_skin := func() -> void:
			if ThemeManager.was_recent_scroll_drag():
				return
			if GameState.coins < cost:
				AudioManager.play_cancel()
				_scroll_to_gold_treasury()
				return
			var exec_buy := func() -> void:
				if GameState.unlock_and_equip_skin(skin_id, cost):
					AudioManager.play_sfx("purchase")
					_rebuild_shop.call_deferred()
			if cost >= HIGH_COST_CONFIRM_THRESHOLD:
				_confirm_high_cost_gold(skin_name, cost, exec_buy)
			else:
				exec_buy.call()
		buy_btn.pressed.connect(do_buy_skin)
		ThemeManager.bind_card_tap(card, do_buy_skin)
		hb.add_child(buy_btn)

	card.add_child(hb)
	return card


func _make_theme_card(theme_id: String) -> PanelContainer:
	var t_data: Dictionary = ThemeManager.get_theme_data(theme_id)
	var cost: int = int(t_data["cost"])
	var unlocked: bool = GameState.is_theme_unlocked(theme_id)
	var active_tid: String = ThemeManager.get_active_theme_id()
	var equipped: bool = (active_tid == theme_id) or (theme_id == "pastel_light" and (active_tid == "pastel_dark" or active_tid == "pastel_midnight"))
	var t_name: String = str(t_data["name"])

	var card := _make_cr_showcase_card(Color("#E8B94B") if equipped else Color("#2B466B"), Color("#122238"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)

	var swatch := Control.new()
	swatch.custom_minimum_size = Vector2(52, 52)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var swatch_bg: Color = t_data["bg_deep"]
	var swatch_accent: Color = t_data["accent_secondary"]
	swatch.draw.connect(func() -> void:
		swatch.draw_rect(Rect2(Vector2.ZERO, swatch.size), swatch_bg, true)
		swatch.draw_rect(Rect2(Vector2(6, 6), Vector2(40, 40)), swatch_accent, true)
		swatch.draw_rect(Rect2(Vector2.ZERO, swatch.size), Color("#E8B94B"), false, 2.0)
	)
	hb.add_child(swatch)

	var name_lbl := _make_cr_text(ThemeManager.tr_upper(ThemeManager.localize(t_name)), 18, Color("#FFE791") if equipped else Color.WHITE, false, 3)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(name_lbl)

	if equipped:
		var eq_btn := _make_cr_button("AKTİF", 16, "green_active", "check")
		eq_btn.disabled = true
		eq_btn.custom_minimum_size = Vector2(132, 46)
		hb.add_child(eq_btn)
	elif unlocked:
		var use_btn := _make_cr_button("KUŞAN", 17, "blue", "palette")
		use_btn.custom_minimum_size = Vector2(132, 46)
		var do_use_t := func() -> void:
			if ThemeManager.was_recent_scroll_drag():
				return
			AudioManager.play_sfx("ui_click")
			ThemeManager.apply_theme(theme_id)
		use_btn.pressed.connect(do_use_t)
		ThemeManager.bind_card_tap(card, do_use_t)
		hb.add_child(use_btn)
	else:
		var can_buy: bool = (GameState.coins >= cost)
		var unlock_btn := _make_cr_button("%d" % cost, 17, "gold" if can_buy else "short", "coin")
		unlock_btn.custom_minimum_size = Vector2(132, 46)
		var do_buy_t := func() -> void:
			if ThemeManager.was_recent_scroll_drag():
				return
			if GameState.coins < cost:
				AudioManager.play_cancel()
				_scroll_to_gold_treasury()
				return
			var exec_t := func() -> void:
				if GameState.unlock_and_equip_theme(theme_id, cost):
					AudioManager.play_sfx("purchase")
					ThemeManager.apply_theme(theme_id)
			if cost >= HIGH_COST_CONFIRM_THRESHOLD:
				_confirm_high_cost_gold(t_name, cost, exec_t)
			else:
				exec_t.call()
		unlock_btn.pressed.connect(do_buy_t)
		ThemeManager.bind_card_tap(card, do_buy_t)
		hb.add_child(unlock_btn)

	card.add_child(hb)
	return card


func _make_starter_card() -> PanelContainer:
	var card := _make_cr_showcase_card(Color("#2DD4BF"), Color("#102930"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)

	hb.add_child(ThemeManager.make_relic_medallion("gift", 64, 34, Color("#2DD4BF"), Color("#FFE699")))

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 4)
	var title_hb := HBoxContainer.new()
	title_hb.add_theme_constant_override("separation", 8)
	title_hb.add_child(_make_cr_text("BAŞLANGIÇ PAKETİ", 19, Color("#FFE78A"), false, 3))
	title_hb.add_child(_make_ribbon_tag("5x DEĞER!", Color("#B45309")))
	vb.add_child(title_hb)
	var sub := ThemeManager.make_label(ThemeManager.localize("%d Altın + 4x%d güçlendirici · %d gün kaldı") % [GameState.STARTER_PACK_COINS, GameState.STARTER_PACK_BOOSTERS, GameState.starter_pack_days_left()], 14, Color("#CBE7E2"))
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sub)
	hb.add_child(vb)

	var buy := _make_cr_button(BillingManager.get_formatted_price(BillingManager.SKU_STARTER_PACK, "SATIN AL"), 17, "teal", "gift")
	_price_buttons[BillingManager.SKU_STARTER_PACK] = buy
	if BillingManager.pending_payment_skus.has(BillingManager.SKU_STARTER_PACK):
		_show_pending_payment(BillingManager.SKU_STARTER_PACK)
	buy.custom_minimum_size = Vector2(138, 48)
	var do_starter := func() -> void:
		if ThemeManager.was_recent_scroll_drag() or buy.disabled:
			return
		buy.disabled = true
		AnalyticsManager.log_event("starter_pack_buy_tapped", {"from": "shop"})
		BillingManager.purchase_product(BillingManager.SKU_STARTER_PACK, func(ok: bool) -> void:
			if ok and GameState.starter_pack_bought:
				AudioManager.play_sfx("purchase")
			_rebuild_shop.call_deferred()
		)
	buy.pressed.connect(do_starter)
	ThemeManager.bind_card_tap(card, do_starter)
	hb.add_child(buy)
	card.add_child(hb)
	return card


func _make_vip_card() -> PanelContainer:
	var card := _make_cr_showcase_card(Color("#FACC15") if GameState.vip else Color("#A78BFA"), Color("#1E1538"))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(ThemeManager.make_relic_medallion("star", 44, 24, Color("#E8B94B"), Color("#FFE699")))
	var title := _make_cr_text("✦ VIP ✦" if GameState.vip else "VIP", 28, Color("#FFE78A"), false, 4)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if GameState.vip:
		head.add_child(_make_ribbon_tag("★ VIP ÜYE ★", Color("#B45309")))
	else:
		head.add_child(_make_ribbon_tag("4x DEĞER!", Color("#B45309")))
	vb.add_child(head)

	var perks_box := PanelContainer.new()
	perks_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("#120C26")
	psb.border_color = Color("#4C3285")
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(8)
	psb.content_margin_left = 12
	psb.content_margin_right = 12
	psb.content_margin_top = 8
	psb.content_margin_bottom = 8
	perks_box.add_theme_stylebox_override("panel", psb)
	var perks_vb := VBoxContainer.new()
	perks_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	perks_vb.add_theme_constant_override("separation", 6)
	for line in ["Oyun arası reklam yok", "Reklam Yolu'nun bütün ödülleri hemen açılır", "Her gün 1 VIP Çarkı: günlük çarktan ~4,5 kat daha büyük ödüller + VIP şovu", "Haftalık temalı VIP Paylaşım Bayrağı (7 günde 1 değiştirme)"]:
		var l := ThemeManager.make_label("✓  " + ThemeManager.localize(line), 16, Color("#E9DFFE"))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		perks_vb.add_child(l)
	perks_box.add_child(perks_vb)
	vb.add_child(perks_box)

	if GameState.vip:
		var can_spin: bool = GameState.is_vip_wheel_available()
		var spin_btn := _make_cr_button("✦ VIP ÇARKINI ÇEVİR ✦" if can_spin else "YARIN YENİ ÇEVİRME", 19, "purple" if can_spin else "slate", "gift")
		spin_btn.custom_minimum_size = Vector2(0, 52)
		spin_btn.disabled = not can_spin
		spin_btn.pressed.connect(func() -> void:
			if ThemeManager.was_recent_scroll_drag():
				return
			spin_btn.disabled = true
			if not AdManager.show_vip_wheel(func() -> void: _rebuild_shop.call_deferred()):
				_rebuild_shop.call_deferred()
		)
		vb.add_child(spin_btn)
		if can_spin and not JuicyEffectsManager.reduced_motion():
			spin_btn.resized.connect(func() -> void: spin_btn.pivot_offset = spin_btn.size * 0.5)
			var tw_v := spin_btn.create_tween().set_loops()
			tw_v.tween_property(spin_btn, "scale", Vector2(1.025, 1.025), 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw_v.tween_property(spin_btn, "scale", Vector2.ONE, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		var price: String = BillingManager.get_formatted_price(BillingManager.SKU_VIP, "VIP OL")
		var buy := _make_cr_button(price, 20, "purple", "star")
		_price_buttons[BillingManager.SKU_VIP] = buy
		if BillingManager.pending_payment_skus.has(BillingManager.SKU_VIP):
			_show_pending_payment(BillingManager.SKU_VIP)
		buy.custom_minimum_size = Vector2(0, 52)
		buy.pressed.connect(func() -> void:
			if ThemeManager.was_recent_scroll_drag():
				return
			buy.disabled = true
			BillingManager.purchase_product(BillingManager.SKU_VIP, func(ok: bool) -> void:
				if ok:
					AudioManager.play_new_best()
					JuicyEffectsManager.play_record_confetti()
				_rebuild_shop.call_deferred()
			)
		)
		vb.add_child(buy)

	var odds_btn := _make_cr_button("VIP Çarkı oranları", 14, "slate")
	odds_btn.custom_minimum_size = Vector2(236, 36)
	odds_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	odds_btn.pressed.connect(func() -> void:
		if ThemeManager.was_recent_scroll_drag() or is_instance_valid(_odds_modal):
			return
		AudioManager.play_ui_click()
		var m: Control = NoticeModalScript.new()
		m.title_text = "VIP ÇARKI ORANLARI"
		m.body_lines = load("res://scripts/GiftWheel.gd").odds_lines(true)
		m.primary_text = "TAMAM"
		m.icon_name = "gift"
		_odds_modal = m
		m.tree_exited.connect(func() -> void:
			if _odds_modal == m:
				_odds_modal = null
		)
		add_child(m)
	)
	vb.add_child(odds_btn)
	card.add_child(vb)
	return card


func _make_daily_wheel_card() -> PanelContainer:
	var can_spin: bool = GameState.is_daily_wheel_available()
	var card := _make_cr_showcase_card(Color("#2DD4BF") if can_spin else Color("#2C425E"), Color("#102732") if can_spin else Color("#122238"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)

	hb.add_child(ThemeManager.make_relic_medallion("gift", 58, 30, Color("#2DD4BF") if can_spin else Color("#475569"), Color("#FFE699") if can_spin else Color("#8DA3BF")))

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	vb.add_child(_make_cr_text("GÜNLÜK ÇARK", 19, Color("#FFE78A") if can_spin else Color.WHITE, false, 3))
	var sub := ThemeManager.make_label("Her gün 1 ücretsiz çevirme · Mütevazı ödüller", 14, Color("#BFD4EB"))
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sub)
	hb.add_child(vb)

	var spin_btn := _make_cr_button("ÇEVİR" if can_spin else "YARIN", 17, "teal" if can_spin else "slate", "gift")
	spin_btn.custom_minimum_size = Vector2(128, 46)
	spin_btn.disabled = not can_spin
	var do_spin := func() -> void:
		if ThemeManager.was_recent_scroll_drag() or spin_btn.disabled:
			return
		spin_btn.disabled = true
		if not AdManager.show_daily_wheel(func() -> void: _rebuild_shop.call_deferred()):
			_rebuild_shop.call_deferred()
	spin_btn.pressed.connect(do_spin)
	if can_spin:
		ThemeManager.bind_card_tap(card, do_spin)
	hb.add_child(spin_btn)

	card.add_child(hb)
	return card


func _make_weekly_vip_banners_section() -> VBoxContainer:
	var sec := VBoxContainer.new()
	sec.add_theme_constant_override("separation", 8)
	var cd_days: int = GameState.days_until_vip_banner_change()
	var cd_txt: String = (ThemeManager.localize("%d gün kaldı") % cd_days) if (GameState.vip and cd_days > 0) else ThemeManager.localize("7 günde 1 · VIP'ye dahil")
	sec.add_child(_make_cr_section_header("HAFTALIK VIP BAYRAKLARI", Color("#A78BFA"), cd_txt))

	var list_vb := VBoxContainer.new()
	list_vb.add_theme_constant_override("separation", 8)
	var weekly_ids: Array = GameState.get_weekly_vip_banners()
	for bid_var in weekly_ids:
		var bid: String = str(bid_var)
		var bdata: Dictionary = GameState.get_vip_banner_data(bid)
		var equipped: bool = GameState.vip and (GameState.active_vip_banner == bid)
		var card := _make_cr_showcase_card(Color("#E8B94B") if equipped else Color("#583B8A"), Color("#171A33"))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)

		var prev := Control.new()
		prev.custom_minimum_size = Vector2(96, 52)
		prev.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prev.draw.connect(func() -> void:
			InviteCardModalScript.draw_banner_preview(prev, Rect2(Vector2.ZERO, prev.size), bdata, 0.4, true)
		)
		hb.add_child(prev)

		var info_vb := VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		info_vb.add_theme_constant_override("separation", 2)
		info_vb.add_child(_make_cr_text(str(bdata.get("name", bid)), 17, Color("#FFE78A") if equipped else Color.WHITE, false, 3))
		info_vb.add_child(ThemeManager.make_label(str(bdata.get("theme", "")), 14, Color("#BACAE2")))
		hb.add_child(info_vb)

		if equipped:
			var eq_b := _make_cr_button("AKTİF", 16, "green_active", "check")
			eq_b.disabled = true
			eq_b.custom_minimum_size = Vector2(122, 44)
			hb.add_child(eq_b)
		elif GameState.vip:
			var can_chg: bool = GameState.can_change_vip_banner()
			var use_b := _make_cr_button("KUŞAN" if can_chg else (ThemeManager.localize("%d GÜN") % cd_days), 16, "purple" if can_chg else "slate", "star")
			use_b.disabled = not can_chg
			use_b.custom_minimum_size = Vector2(122, 44)
			var do_eq := func() -> void:
				if ThemeManager.was_recent_scroll_drag() or use_b.disabled:
					return
				var res: Dictionary = GameState.equip_vip_banner(bid)
				if bool(res.get("ok", false)):
					AudioManager.play_new_best()
					JuicyEffectsManager.play_record_confetti()
					_rebuild_shop.call_deferred()
				else:
					AudioManager.play_invalid()
			use_b.pressed.connect(do_eq)
			if can_chg:
				ThemeManager.bind_card_tap(card, do_eq)
			hb.add_child(use_b)
		else:
			var lock_b := _make_cr_button("VIP", 16, "slate", "star")
			lock_b.disabled = true
			lock_b.custom_minimum_size = Vector2(122, 44)
			hb.add_child(lock_b)

		card.add_child(hb)
		list_vb.add_child(card)
	sec.add_child(_make_cr_shelf_tray(list_vb))
	return sec


func _make_ad_road_card() -> PanelContainer:
	var card := _make_cr_showcase_card(Color("#38BDF8"), Color("#122238"))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(ThemeManager.make_relic_medallion("star", 36, 20, Color("#38BDF8"), Color("#FFE278")))
	var t := _make_cr_text("REKLAM YOLU", 19, Color("#FFE78A"), false, 3)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(_make_ribbon_tag(ThemeManager.localize("%d reklam") % AdManager.get_ads_total(), Color("#0E2038"), true))
	vb.add_child(head)

	var nxt: Dictionary = AdManager.get_next_milestone()
	if nxt.is_empty():
		vb.add_child(ThemeManager.make_label("Tüm kalıcı ödüller açıldı. Teşekkürler!", 15, Color("#E7F2FF")))
	else:
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = Color("#08111F")
		bg_sb.set_corner_radius_all(7)
		bar.add_theme_stylebox_override("background", bg_sb)
		var fill_sb := StyleBoxFlat.new()
		fill_sb.bg_color = Color("#2DD4BF")
		fill_sb.set_corner_radius_all(7)
		bar.add_theme_stylebox_override("fill", fill_sb)
		bar.max_value = float(int(nxt["ads"]))
		bar.value = float(AdManager.get_ads_total())
		vb.add_child(bar)
		vb.add_child(ThemeManager.make_label(ThemeManager.localize("Sıradaki (%d): %s") % [int(nxt["ads"]), ThemeManager.localize(str(nxt["text"]))], 15, Color("#E7F2FF")))
	var bonus: int = AdManager.get_coin_bonus_pct()
	var got: Array = AdManager.get_unlocked_milestones()
	if not got.is_empty():
		var names: Array = []
		if bonus > 0:
			names.append(ThemeManager.localize("Oyunda kazanılan altına +%d%%") % bonus)
		for m in got:
			if str(m["type"]) == "daily_booster":
				names.append(ThemeManager.localize(str(m["text"])))
		if not names.is_empty():
			var l := ThemeManager.make_label(ThemeManager.localize("Açık: ") + ", ".join(names), 14, Color("#BFD6F5"))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(l)
	vb.add_child(ThemeManager.make_label("İzlediğin bütün reklamlar sayılır.", 13, Color("#9FB8D9")))
	card.add_child(vb)
	return card
