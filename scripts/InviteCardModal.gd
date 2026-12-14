extends Control
## Animasyonlu Oyuncu Davet & Skor Kartı:
## Oyuncunun adını (#kod ile), aktif VIP Paylaşım Bayrağını, skorunu ve kişiselleştirilmiş
## davet linkini animasyonlu kart olarak gösterir. Paylaşım ve yerel kayıt yalnızca oyuncu dokununca çalışır.

signal closed

const ShareBackendScript := preload("res://scripts/platform/ShareBackend.gd")

var share_score: int = 0
var share_mode_label: String = ""
var _t: float = 0.0
var _card_canvas: Control = null
var _closed_once: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 46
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


func _process(delta: float) -> void:
	if ThemeManager.reduced_motion or _card_canvas == null or not is_instance_valid(_card_canvas):
		return
	_t += delta
	_card_canvas.queue_redraw()


func build_invite_link() -> String:
	var tag_clean: String = GameState.get_player_tag().replace("#", "")
	var raw_name: String = GameState.player_callsign.strip_edges().uri_encode()
	return "https://relicgrid.app/invite?ref=%s&from=%s" % [tag_clean, raw_name]


func build_invite_message() -> String:
	var disp: String = GameState.get_display_callsign()
	var lines: Array = []
	if share_score > 0:
		var m_lbl: String = share_mode_label if share_mode_label != "" else ThemeManager.localize("Sonsuz Mod")
		lines.append(ThemeManager.localize("%s seni RelicGrid'e davet ediyor! (%s: %d puan)") % [disp, m_lbl, share_score])
	else:
		var best_v: int = maxi(GameState.best_normal_endless, GameState.best_special_endless)
		lines.append(ThemeManager.localize("%s seni RelicGrid'e davet ediyor! (En iyi skor: %d)") % [disp, best_v])
	lines.append(build_invite_link())
	return "\n".join(lines)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.04, 0.05, 0.92)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := ThemeManager.make_card_panel(true, 24, 22)
	dialog.custom_minimum_size = Vector2(620, 0)
	center.add_child(dialog)
	ThemeManager.bind_backdrop_close(center, dialog, _close)
	ThemeManager.animate_modal_open(dialog, bg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	dialog.add_child(vb)

	# Üst başlık
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var title := ThemeManager.make_title("DAVET KARTI", 34, "gold_light", false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_btn := ThemeManager.make_button("", 22, "stone", 14, "close")
	close_btn.custom_minimum_size = Vector2(56, 56)
	close_btn.pressed.connect(_close)
	head.add_child(close_btn)
	vb.add_child(head)

	# Animasyonlu Davet Bayrağı / Kartı Tuvali
	_card_canvas = Control.new()
	_card_canvas.custom_minimum_size = Vector2(560, 320)
	_card_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_canvas.draw.connect(_draw_animated_card)
	vb.add_child(_card_canvas)

	# Davet linki önizleme kutusu
	var link_box := PanelContainer.new()
	link_box.add_theme_stylebox_override("panel", ThemeManager.make_card_style(ThemeManager.get_color("bg_deep"), ThemeManager.get_color("border_stone"), 12, 12, 8))
	var link_lbl := ThemeManager.make_label(build_invite_link(), 14, "text_dim", true)
	link_lbl.clip_text = true
	link_box.add_child(link_lbl)
	vb.add_child(link_box)

	# Paylaş & Kaydet düğmeleri
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)

	var copy_btn := ThemeManager.make_button("GÖRSELLE PAYLAŞ", 20, "purple" if GameState.vip else "gold", 16, "share")
	copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_btn.custom_minimum_size = Vector2(0, 62)
	copy_btn.pressed.connect(func() -> void:
		var card_img: Image = capture_card_image()
		var res: Dictionary = ShareBackendScript.share_image_and_text(card_img, build_invite_message(), "RelicGrid")
		AudioManager.play_new_best()
		if bool(res.get("shared", false)):
			copy_btn.text = ThemeManager.localize("PAYLAŞILDI ✓")
		else:
			copy_btn.text = ThemeManager.localize("KOPYALANDI ✓")
		copy_btn.icon = ThemeManager.get_icon("check")
	)
	btn_row.add_child(copy_btn)

	var save_btn := ThemeManager.make_button("KARTI KAYDET", 19, "stone", 16, "star")
	save_btn.custom_minimum_size = Vector2(180, 62)
	save_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		var ok: bool = _save_card_png()
		save_btn.text = ThemeManager.localize("KAYDEDİLDİ ✓") if ok else ThemeManager.localize("KAYDEDİLEMEDİ")
		if ok:
			save_btn.icon = ThemeManager.get_icon("check")
	)
	btn_row.add_child(save_btn)
	vb.add_child(btn_row)


## Yalnızca animasyonlu davet/flama kartı alanını temiz bir PNG görseli olarak kırpar.
func capture_card_image() -> Image:
	if DisplayServer.get_name() == "headless" or _card_canvas == null or not is_instance_valid(_card_canvas):
		return null
	var vp: Viewport = get_viewport()
	if vp == null or vp.get_texture() == null:
		return null
	var full_img: Image = vp.get_texture().get_image()
	if full_img == null or full_img.is_empty():
		return null
	var xf: Transform2D = vp.get_final_transform()
	var g_rect: Rect2 = _card_canvas.get_global_rect()
	var tl: Vector2 = xf * g_rect.position
	var br: Vector2 = xf * g_rect.end
	var img_w: int = full_img.get_width()
	var img_h: int = full_img.get_height()
	var x0: int = clampi(int(floor(tl.x)), 0, maxi(0, img_w - 1))
	var y0: int = clampi(int(floor(tl.y)), 0, maxi(0, img_h - 1))
	var x1: int = clampi(int(ceil(br.x)), x0 + 1, img_w)
	var y1: int = clampi(int(ceil(br.y)), y0 + 1, img_h)
	var crop_rect := Rect2i(x0, y0, x1 - x0, y1 - y0)
	if crop_rect.size.x < 32 or crop_rect.size.y < 32:
		return full_img
	return full_img.get_region(crop_rect)


func _save_card_png() -> bool:
	var card_img: Image = capture_card_image()
	if card_img == null or card_img.is_empty():
		return false
	DirAccess.make_dir_recursive_absolute("user://shares")
	var path: String = "user://shares/relicgrid_invite_%d.png" % Time.get_unix_time_from_system()
	return card_img.save_png(path) == OK


static func draw_banner_preview(canvas: CanvasItem, rect: Rect2, banner_data: Dictionary, anim_t: float = 0.0, is_vip_card: bool = false) -> void:
	var bg1: Color = banner_data.get("bg1", Color("#1E293B"))
	var bg2: Color = banner_data.get("bg2", Color("#0F172A"))
	var accent: Color = banner_data.get("accent", Color("#F59E0B"))
	var pulse: float = 0.5 + 0.5 * sin(anim_t * 2.8)
	# Ana sancak gövdesi (iki tonlu derinlik)
	PieceLibrary._round_rect(canvas, rect, bg2, 22.0)
	PieceLibrary._round_rect(canvas, Rect2(rect.position + Vector2(3, 3), Vector2(rect.size.x - 6, rect.size.y * 0.58)), bg1, 20.0)
	# Sancak kenar parıltısı + hareketli ışık şeridi
	var shine_x: float = rect.position.x + fmod(anim_t * 140.0, rect.size.x + 120.0) - 60.0
	var sx0: float = clampf(shine_x, rect.position.x + 8.0, rect.end.x - 8.0)
	var sx1: float = clampf(shine_x + 48.0, rect.position.x + 8.0, rect.end.x - 8.0)
	if sx1 > sx0 + 4.0:
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(sx0, rect.position.y + 6.0),
			Vector2(sx1, rect.position.y + 6.0),
			Vector2(clampf(sx1 - 26.0, rect.position.x + 8.0, rect.end.x - 8.0), rect.end.y - 6.0),
			Vector2(clampf(sx0 - 26.0, rect.position.x + 8.0, rect.end.x - 8.0), rect.end.y - 6.0)
		]), Color(1.0, 1.0, 1.0, 0.07 + 0.03 * pulse))
	# Dış altın/tema çerçeve
	canvas.draw_rect(rect.grow(-2.0), Color(accent.r, accent.g, accent.b, 0.72 + 0.24 * pulse), false, 3.0 if is_vip_card else 2.2)
	# Üst-orta flama amblemi
	var cx: float = rect.get_center().x
	var em_y: float = rect.position.y + rect.size.y * 0.26
	var r: float = minf(rect.size.x, rect.size.y) * 0.14
	canvas.draw_circle(Vector2(cx, em_y), r * (1.25 + 0.12 * pulse), Color(accent.r, accent.g, accent.b, 0.18))
	var emblem: String = str(banner_data.get("emblem", "star"))
	if emblem == "diamond" or emblem == "crystal":
		var pts := PackedVector2Array([
			Vector2(cx, em_y - r), Vector2(cx + r * 0.8, em_y),
			Vector2(cx, em_y + r), Vector2(cx - r * 0.8, em_y)
		])
		canvas.draw_colored_polygon(pts, accent)
	elif emblem == "crown":
		var pts := PackedVector2Array([
			Vector2(cx - r, em_y + r * 0.55), Vector2(cx - r * 0.85, em_y - r * 0.45),
			Vector2(cx - r * 0.3, em_y + r * 0.05), Vector2(cx, em_y - r * 0.75),
			Vector2(cx + r * 0.3, em_y + r * 0.05), Vector2(cx + r * 0.85, em_y - r * 0.45),
			Vector2(cx + r, em_y + r * 0.55)
		])
		canvas.draw_colored_polygon(pts, accent)
	else:
		var pts := PackedVector2Array()
		for k in range(10):
			var a: float = -PI * 0.5 + float(k) * PI / 5.0
			var rr: float = r if k % 2 == 0 else r * 0.46
			pts.append(Vector2(cx + cos(a) * rr, em_y + sin(a) * rr))
		canvas.draw_colored_polygon(pts, accent)


func _resolve_card_banner() -> Dictionary:
	if GameState.vip and GameState.active_vip_banner != "default":
		return GameState.get_vip_banner_data()
	# Aktif oyun temasına uyumlu standart flama renkleri
	var td: Dictionary = ThemeManager.get_theme_data()
	var bg_d: Color = td.get("bg_deep", Color("#0F172A"))
	var card_d: Color = td.get("card_bg", Color("#1E293B"))
	var acc: Color = td.get("border_gold", Color("#F59E0B"))
	if ThemeManager.is_light_theme():
		bg_d = Color("#1E293B")
		card_d = Color("#334155")
	return {
		"name": ThemeManager.tr_upper(ThemeManager.localize(str(td.get("name", "KLASİK SANCAK")))),
		"bg1": card_d,
		"bg2": bg_d,
		"accent": acc,
		"emblem": "crown" if GameState.vip else "star"
	}


func _draw_animated_card() -> void:
	if _card_canvas == null:
		return
	var r := Rect2(Vector2.ZERO, _card_canvas.size)
	var bdata: Dictionary = _resolve_card_banner()
	draw_banner_preview(_card_canvas, r, bdata, _t, GameState.vip)
	var accent: Color = bdata.get("accent", Color("#F59E0B"))
	var f_title: Font = ThemeManager.font_display if ThemeManager.font_display != null else ThemeDB.fallback_font
	var f_body: Font = ThemeManager.font_body if ThemeManager.font_body != null else ThemeDB.fallback_font
	if f_title == null:
		return
	var disp_name: String = GameState.get_display_callsign()
	if GameState.vip:
		disp_name = "★ " + disp_name + " ★"
	_card_canvas.draw_string(f_title, Vector2(16, r.size.y * 0.56), disp_name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 32, 32, Color("#FFFDF7"))
	var sub_line: String = ThemeManager.localize("RELICGRID'E DAVET EDİYOR!")
	_card_canvas.draw_string(f_body, Vector2(16, r.size.y * 0.69), sub_line, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 32, 18, accent)
	var stat_val: int = share_score if share_score > 0 else maxi(GameState.best_normal_endless, GameState.best_special_endless)
	var stat_lbl: String = (ThemeManager.localize("Skor: %d") % stat_val) if share_score > 0 else (ThemeManager.localize("EN İYİ: %d") % stat_val)
	_card_canvas.draw_string(f_title, Vector2(16, r.size.y * 0.84), stat_lbl, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 32, 24, Color("#E2E8F0"))
	var tag_note: String = ThemeManager.localize(str(bdata.get("name", "KLASİK SANCAK")))
	_card_canvas.draw_string(f_body, Vector2(16, r.size.y * 0.94), tag_note, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 32, 13, Color(1, 1, 1, 0.55))
