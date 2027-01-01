class_name ClayArt
extends RefCounted
## Hamur (clay) temasının kodla çizilen ortak süsleri: oyuncu figürleri, madalya,
## tepe, ağaç, sütun, tombul düğme stili. Resim dosyası kullanmaz.

const AVATAR_COLORS: Array = [
	Color("#B08DE6"), Color("#6FB1EC"), Color("#86D39A"), Color("#F08A97"),
	Color("#F6CB47"), Color("#F4A26B"), Color("#7FD1C9"), Color("#C9A27E")
]
const SKIN_COLORS: Array = [Color("#F6D2B8"), Color("#E9B994"), Color("#C98F6A"), Color("#8E5B3F")]


static func round_rect(canvas: CanvasItem, r: Rect2, col: Color, radius: float) -> void:
	PieceLibrary._round_rect(canvas, r, col, radius)


## Tombul hamur yüzey: altında aynı rengin koyusu kalın taban + üstte yumuşak ışık.
static func puffy(canvas: CanvasItem, r: Rect2, col: Color, radius: float, depth: float = 6.0) -> void:
	round_rect(canvas, Rect2(r.position + Vector2(0, depth), r.size), col.darkened(0.18), radius)
	round_rect(canvas, r, col, radius)
	var hi := Rect2(r.position + Vector2(radius * 0.5, r.size.y * 0.08), Vector2(r.size.x - radius, r.size.y * 0.22))
	if hi.size.x > 4.0 and hi.size.y > 2.0:
		round_rect(canvas, hi, Color(1, 1, 1, 0.22), hi.size.y * 0.5)


## Sevimli hamur oyuncu figürü (seed'e göre renk, ten ve şapka).
static func avatar(canvas: CanvasItem, center: Vector2, radius: float, seed_val: int, crown: bool = false) -> void:
	var body_col: Color = AVATAR_COLORS[posmod(seed_val, AVATAR_COLORS.size())]
	var skin: Color = SKIN_COLORS[posmod(seed_val / 7, SKIN_COLORS.size())]
	# gövde (yarım yuvarlak)
	var body := Rect2(center + Vector2(-radius * 0.95, radius * 0.35), Vector2(radius * 1.9, radius * 1.0))
	round_rect(canvas, Rect2(body.position + Vector2(0, 3), body.size), body_col.darkened(0.2), radius * 0.5)
	round_rect(canvas, body, body_col, radius * 0.5)
	# kafa
	canvas.draw_circle(center + Vector2(0, 2), radius * 0.72, skin.darkened(0.15))
	canvas.draw_circle(center, radius * 0.72, skin)
	# saç / şapka
	var hat_col: Color = AVATAR_COLORS[posmod(seed_val * 3 + 1, AVATAR_COLORS.size())]
	canvas.draw_arc(center, radius * 0.62, PI * 1.05, PI * 1.95, 18, hat_col, radius * 0.32, true)
	# gözler + gülümseme
	var eye_y: float = center.y + radius * 0.05
	canvas.draw_circle(Vector2(center.x - radius * 0.24, eye_y), maxf(1.5, radius * 0.08), Color("#3B2A22"))
	canvas.draw_circle(Vector2(center.x + radius * 0.24, eye_y), maxf(1.5, radius * 0.08), Color("#3B2A22"))
	canvas.draw_arc(Vector2(center.x, eye_y + radius * 0.12), radius * 0.2, 0.2, PI - 0.2, 10, Color("#3B2A22"), maxf(1.2, radius * 0.06), true)
	canvas.draw_circle(Vector2(center.x - radius * 0.42, eye_y + radius * 0.2), radius * 0.1, Color(1.0, 0.55, 0.55, 0.45))
	canvas.draw_circle(Vector2(center.x + radius * 0.42, eye_y + radius * 0.2), radius * 0.1, Color(1.0, 0.55, 0.55, 0.45))
	if crown:
		var cy: float = center.y - radius * 0.95
		var w: float = radius * 0.7
		var pts := PackedVector2Array([
			Vector2(center.x - w, cy + radius * 0.3), Vector2(center.x - w, cy - radius * 0.05),
			Vector2(center.x - w * 0.5, cy + radius * 0.12), Vector2(center.x, cy - radius * 0.2),
			Vector2(center.x + w * 0.5, cy + radius * 0.12), Vector2(center.x + w, cy - radius * 0.05),
			Vector2(center.x + w, cy + radius * 0.3)])
		canvas.draw_colored_polygon(pts, Color("#F6CB47"))
		canvas.draw_polyline(pts, Color("#D99A1E"), 1.5, true)


## Lig madalyası: renkli hamur disk + yıldız.
static func medal(canvas: CanvasItem, center: Vector2, radius: float, col: Color) -> void:
	canvas.draw_circle(center + Vector2(0, 4), radius, col.darkened(0.3))
	canvas.draw_circle(center, radius, col)
	canvas.draw_circle(center, radius * 0.74, col.lightened(0.12))
	var pts := PackedVector2Array()
	for i in range(10):
		var a: float = -PI / 2.0 + float(i) * PI / 5.0
		var rr: float = radius * (0.5 if i % 2 == 0 else 0.22)
		pts.append(center + Vector2(cos(a), sin(a)) * rr)
	canvas.draw_colored_polygon(pts, col.darkened(0.25))


static func star(canvas: CanvasItem, center: Vector2, radius: float, filled: bool) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var a: float = -PI / 2.0 + float(i) * PI / 5.0
		var rr: float = radius * (1.0 if i % 2 == 0 else 0.45)
		pts.append(center + Vector2(cos(a), sin(a)) * rr)
	var base: Color = Color("#F6C343") if filled else Color(0, 0, 0, 0.15)
	canvas.draw_colored_polygon(pts, base)
	if filled:
		var edge: PackedVector2Array = pts.duplicate()
		edge.append(pts[0])
		canvas.draw_polyline(edge, Color("#D99A1E"), 1.4, true)


## Yerde yumuşak gölge (her nesnenin altına).
static func ground_shadow(canvas: CanvasItem, c: Vector2, w: float) -> void:
	ellipse(canvas, c, Vector2(w * 0.5, w * 0.14), Color(0, 0, 0, 0.13))


static func ellipse(canvas: CanvasItem, c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(28):
		var a: float = TAU * float(i) / 28.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	canvas.draw_colored_polygon(pts, col)


## Tombul hamur top: altta koyu gölge yarımı, üstte parlak ışık.
static func clay_ball(canvas: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	canvas.draw_circle(c + Vector2(0, r * 0.12), r, col.darkened(0.2))
	canvas.draw_circle(c, r, col)
	canvas.draw_circle(c + Vector2(-r * 0.3, -r * 0.35), r * 0.38, col.lightened(0.18))


static func tree(canvas: CanvasItem, base: Vector2, s: float, dark: bool) -> void:
	var leaf: Color = Color("#4E8A4F") if dark else Color("#6FBF62")
	var trunk: Color = Color("#6E4B33") if dark else Color("#A8744A")
	ground_shadow(canvas, base + Vector2(0, 2), s * 0.9)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.11, -s * 0.55), Vector2(s * 0.22, s * 0.56)), trunk, s * 0.08)
	clay_ball(canvas, base + Vector2(-s * 0.26, -s * 0.72), s * 0.32, leaf.darkened(0.06))
	clay_ball(canvas, base + Vector2(s * 0.27, -s * 0.74), s * 0.33, leaf.darkened(0.03))
	clay_ball(canvas, base + Vector2(0, -s * 1.0), s * 0.42, leaf)


## Renkli yuvarlak ağaç (sonbahar vb.).
static func tree_col(canvas: CanvasItem, base: Vector2, s: float, leaf: Color) -> void:
	ground_shadow(canvas, base + Vector2(0, 2), s * 0.9)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.11, -s * 0.55), Vector2(s * 0.22, s * 0.56)), Color("#A8744A"), s * 0.08)
	clay_ball(canvas, base + Vector2(-s * 0.26, -s * 0.72), s * 0.32, leaf.darkened(0.06))
	clay_ball(canvas, base + Vector2(s * 0.27, -s * 0.74), s * 0.33, leaf.darkened(0.03))
	clay_ball(canvas, base + Vector2(0, -s * 1.0), s * 0.42, leaf)


static func cactus(canvas: CanvasItem, base: Vector2, s: float) -> void:
	var g := Color("#6DBE7A")
	ground_shadow(canvas, base + Vector2(0, 2), s * 0.7)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.14, -s), Vector2(s * 0.28, s)), g, s * 0.14)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.42, -s * 0.66), Vector2(s * 0.18, s * 0.34)), g.darkened(0.05), s * 0.09)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.42, -s * 0.4), Vector2(s * 0.34, s * 0.14)), g.darkened(0.05), s * 0.07)
	round_rect(canvas, Rect2(base + Vector2(s * 0.24, -s * 0.8), Vector2(s * 0.18, s * 0.36)), g.darkened(0.05), s * 0.09)
	round_rect(canvas, Rect2(base + Vector2(s * 0.08, -s * 0.52), Vector2(s * 0.34, s * 0.14)), g.darkened(0.05), s * 0.07)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.06, -s * 0.94), Vector2(s * 0.08, s * 0.8)), g.lightened(0.15), s * 0.04)
	canvas.draw_circle(base + Vector2(0, -s * 1.02), s * 0.07, Color("#F7A8B8"))


## Karlı çam: üç katlı üçgen, tepelerde kar.
static func pine(canvas: CanvasItem, base: Vector2, s: float, dark: bool) -> void:
	var g: Color = Color("#3F7A5A") if dark else Color("#5FA97A")
	ground_shadow(canvas, base + Vector2(0, 2), s * 0.8)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.08, -s * 0.25), Vector2(s * 0.16, s * 0.26)), Color("#8A5E3E"), s * 0.05)
	for k in range(3):
		var yb: float = -s * (0.22 + k * 0.3)
		var w: float = s * (0.5 - k * 0.12)
		var tri := PackedVector2Array([base + Vector2(-w, yb), base + Vector2(w, yb), base + Vector2(0, yb - s * 0.45)])
		canvas.draw_colored_polygon(tri, g.darkened(0.04 * k))
		var snow := PackedVector2Array([base + Vector2(-w * 0.35, yb - s * 0.29), base + Vector2(w * 0.35, yb - s * 0.29), base + Vector2(0, yb - s * 0.45)])
		canvas.draw_colored_polygon(snow, Color("#F4F8FB"))


static func crystal(canvas: CanvasItem, base: Vector2, s: float) -> void:
	var cols: Array = [Color("#B08DE6"), Color("#8FC9F0"), Color("#E9A8F0")]
	ground_shadow(canvas, base + Vector2(0, 2), s * 0.8)
	for k in range(3):
		var off: float = (k - 1) * s * 0.24
		var h: float = s * (0.9 if k == 1 else 0.6)
		var w: float = s * 0.14
		var c: Color = cols[k]
		var poly := PackedVector2Array([base + Vector2(off - w, 0), base + Vector2(off - w, -h * 0.75), base + Vector2(off, -h), base + Vector2(off + w, -h * 0.75), base + Vector2(off + w, 0)])
		canvas.draw_colored_polygon(poly, c)
		canvas.draw_colored_polygon(PackedVector2Array([base + Vector2(off - w, -h * 0.75), base + Vector2(off, -h), base + Vector2(off, 0), base + Vector2(off - w, 0)]), c.lightened(0.2))


static func mushroom(canvas: CanvasItem, base: Vector2, s: float) -> void:
	ground_shadow(canvas, base + Vector2(0, 2), s * 0.7)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.12, -s * 0.42), Vector2(s * 0.24, s * 0.42)), Color("#F6EBDD"), s * 0.1)
	ellipse(canvas, base + Vector2(0, -s * 0.44), Vector2(s * 0.42, s * 0.26), Color("#E2574C").darkened(0.12))
	ellipse(canvas, base + Vector2(0, -s * 0.48), Vector2(s * 0.4, s * 0.24), Color("#E2574C"))
	for d in [Vector2(-0.18, -0.55), Vector2(0.12, -0.6), Vector2(0.24, -0.47)]:
		canvas.draw_circle(base + d * s, s * 0.06, Color("#FFF4E6"))


static func pond(canvas: CanvasItem, c: Vector2, s: float, dark: bool) -> void:
	var water: Color = Color("#7EC4E8") if not dark else Color("#3F6E8A")
	ellipse(canvas, c + Vector2(0, 4), Vector2(s * 0.62, s * 0.3), Color("#D9C4A0") if not dark else Color("#4A4036"))
	ellipse(canvas, c, Vector2(s * 0.56, s * 0.26), water)
	ellipse(canvas, c + Vector2(-s * 0.18, -s * 0.08), Vector2(s * 0.18, s * 0.05), water.lightened(0.35))
	ellipse(canvas, c + Vector2(s * 0.2, s * 0.06), Vector2(s * 0.1, s * 0.03), water.lightened(0.25))


static func bush(canvas: CanvasItem, base: Vector2, s: float, dark: bool) -> void:
	var leaf: Color = Color("#4A7F4A") if dark else Color("#7DCB6E")
	ground_shadow(canvas, base + Vector2(0, 2), s * 1.1)
	clay_ball(canvas, base + Vector2(-s * 0.3, -s * 0.22), s * 0.28, leaf.darkened(0.05))
	clay_ball(canvas, base + Vector2(s * 0.32, -s * 0.2), s * 0.26, leaf.darkened(0.05))
	clay_ball(canvas, base + Vector2(0, -s * 0.34), s * 0.34, leaf)


static func rock(canvas: CanvasItem, base: Vector2, s: float, dark: bool) -> void:
	var stone: Color = Color("#6B6670") if dark else Color("#B9B3AE")
	ground_shadow(canvas, base + Vector2(0, 2), s)
	ellipse(canvas, base + Vector2(0, -s * 0.18), Vector2(s * 0.5, s * 0.32), stone.darkened(0.15))
	ellipse(canvas, base + Vector2(0, -s * 0.24), Vector2(s * 0.46, s * 0.28), stone)
	ellipse(canvas, base + Vector2(-s * 0.14, -s * 0.36), Vector2(s * 0.18, s * 0.08), stone.lightened(0.2))


static func flowers(canvas: CanvasItem, base: Vector2, seed_val: int) -> void:
	var cols: Array = [Color("#F7A8B8"), Color("#FFFFFF"), Color("#F6CB47"), Color("#C3A8EE")]
	for k in range(4):
		var p: Vector2 = base + Vector2(float((seed_val * 13 + k * 17) % 34) - 17.0, float((seed_val * 7 + k * 11) % 14) - 7.0)
		var c: Color = cols[(seed_val + k) % cols.size()]
		for q in range(5):
			var a: float = TAU * float(q) / 5.0
			canvas.draw_circle(p + Vector2(cos(a), sin(a)) * 3.2, 2.6, c)
		canvas.draw_circle(p, 2.0, Color("#F6CB47") if c != Color("#F6CB47") else Color("#FFFFFF"))


static func cloud(canvas: CanvasItem, c: Vector2, s: float) -> void:
	var col := Color(1, 1, 1, 0.92)
	canvas.draw_circle(c + Vector2(-s * 0.35, 0), s * 0.28, col)
	canvas.draw_circle(c + Vector2(s * 0.32, s * 0.02), s * 0.26, col)
	canvas.draw_circle(c + Vector2(0, -s * 0.12), s * 0.36, col)
	round_rect(canvas, Rect2(c + Vector2(-s * 0.62, 0), Vector2(s * 1.24, s * 0.28)), col, s * 0.14)


## Antik kemer (iki sütun + üst taş).
static func arch(canvas: CanvasItem, base: Vector2, s: float, dark: bool) -> void:
	var stone: Color = Color("#8D8072") if dark else Color("#EAD9BC")
	ground_shadow(canvas, base + Vector2(0, 2), s * 1.3)
	for side in [-1.0, 1.0]:
		round_rect(canvas, Rect2(base + Vector2(side * s * 0.42 - s * 0.13, -s * 0.95), Vector2(s * 0.26, s * 0.95)), stone.darkened(0.04 if side < 0 else 0.1), 5)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.62, -s * 1.15), Vector2(s * 1.24, s * 0.24)), stone, 6)
	canvas.draw_arc(base + Vector2(0, -s * 0.9), s * 0.3, PI, TAU, 16, stone.darkened(0.12), s * 0.08, true)


static func column(canvas: CanvasItem, base: Vector2, s: float, dark: bool) -> void:
	var stone: Color = Color("#8D8072") if dark else Color("#E8D6B8")
	round_rect(canvas, Rect2(base + Vector2(-s * 0.32, -s * 0.16), Vector2(s * 0.64, s * 0.16)), stone.darkened(0.12), 4)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.2, -s * 1.1), Vector2(s * 0.4, s * 0.96)), stone, 4)
	for k in range(3):
		canvas.draw_line(base + Vector2(-s * 0.1 + k * s * 0.1, -s * 1.05), base + Vector2(-s * 0.1 + k * s * 0.1, -s * 0.2), stone.darkened(0.1), 1.5)
	round_rect(canvas, Rect2(base + Vector2(-s * 0.3, -s * 1.22), Vector2(s * 0.6, s * 0.14)), stone.darkened(0.06), 4)


static func hill(canvas: CanvasItem, center: Vector2, w: float, h: float, col: Color) -> void:
	# Tombul tepe: koyu taban + gövde + üstte ışık şeridi
	ellipse(canvas, center + Vector2(0, h * 0.12), Vector2(w * 0.5, h), col.darkened(0.12))
	ellipse(canvas, center, Vector2(w * 0.5, h), col)
	ellipse(canvas, center + Vector2(-w * 0.08, -h * 0.55), Vector2(w * 0.3, h * 0.28), col.lightened(0.1))


## Tombul, yuvarlak (daire) düğme stili.
static func circle_style(col: Color, size_px: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(size_px))
	sb.border_color = col.darkened(0.2)
	sb.border_width_bottom = 6
	sb.anti_aliasing = true
	return sb


## Klan amblemi: hamur kalkan + ortada kabartma rün.
const CLAN_MARKS := preload("res://assets/icons/clan_marks.svg")


static func shield(canvas: CanvasItem, center: Vector2, s: float, col: Color, rune_id: int) -> void:
	var outline := PackedVector2Array()
	for vertex: Vector2 in [Vector2(0, -0.56), Vector2(0.46, -0.37), Vector2(0.39, 0.18), Vector2(0, 0.56), Vector2(-0.39, 0.18), Vector2(-0.46, -0.37)]:
		outline.append(center + vertex * s)
	var enamel := PackedVector2Array()
	for point in outline:
		enamel.append(center.lerp(point, 0.86))
	canvas.draw_colored_polygon(outline, Color("#DEBA71"))
	canvas.draw_colored_polygon(enamel, col.darkened(0.46))
	canvas.draw_colored_polygon(PackedVector2Array([enamel[0], enamel[1], enamel[2], center]), col.darkened(0.13))
	canvas.draw_colored_polygon(PackedVector2Array([enamel[3], enamel[4], enamel[5], center]), col.darkened(0.32))
	canvas.draw_line(enamel[5], enamel[0], Color("#FFE3A4"), maxf(1, s * 0.024), true)
	var glyph := Rect2(center - Vector2.ONE * s * 0.32, Vector2.ONE * s * 0.64)
	canvas.draw_texture_rect_region(CLAN_MARKS, glyph, Rect2(clampi(rune_id, 0, GameState.CLAN_LOGO_NAMES.size() - 1) * 96, 0, 96, 96))


## Tombul liste satırı: sıra rozeti, figür (ya da amblem), isim, puan hapı.
static func make_row(rank: int, seed_val: int, name_txt: String, points_txt: String, highlight: bool, emblem_pal: String = "", emblem_rune: int = 0) -> PanelContainer:
	var td: Dictionary = ThemeManager.get_theme_data()
	var v: Dictionary = td.get("variants", {})
	var bg_col: Color = (v["amber_solid"][0] if v.has("amber_solid") else Color("#2D210B")) if highlight else td["card_bg"]
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.set_corner_radius_all(20)
	sb.border_color = bg_col.darkened(0.12)
	sb.border_width_bottom = 4
	sb.content_margin_left = 10
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	sb.anti_aliasing = true
	panel.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var badge := Control.new()
	badge.custom_minimum_size = Vector2(40, 40)
	var badge_col: Color = td["card_dark"]
	badge.draw.connect(func() -> void:
		round_rect(badge, Rect2(Vector2(2, 4), Vector2(36, 34)), badge_col.darkened(0.15), 12)
		round_rect(badge, Rect2(Vector2(2, 2), Vector2(36, 32)), badge_col, 12)
	)
	var r_lbl := ThemeManager.make_label(str(rank), 18, "text_main", true)
	r_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	r_lbl.offset_bottom = -4
	r_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(r_lbl)
	hb.add_child(badge)
	var av := Control.new()
	av.custom_minimum_size = Vector2(40, 42)
	if emblem_pal != "":
		var ecol: Color = PieceLibrary.get_palette(emblem_pal)["fill"]
		av.draw.connect(func() -> void: shield(av, Vector2(20, 20), 34.0, ecol, emblem_rune))
	else:
		av.draw.connect(func() -> void: avatar(av, Vector2(20, 18), 15.0, seed_val))
	hb.add_child(av)
	var n_lbl := ThemeManager.make_label(name_txt, 19, "text_main")
	n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n_lbl.clip_text = true
	hb.add_child(n_lbl)
	var pts_panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = td["bg_deep"] if not highlight else bg_col.lightened(0.25)
	psb.set_corner_radius_all(14)
	psb.content_margin_left = 12
	psb.content_margin_right = 12
	psb.content_margin_top = 3
	psb.content_margin_bottom = 3
	pts_panel.add_theme_stylebox_override("panel", psb)
	pts_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pts_panel.add_child(ThemeManager.make_label(points_txt, 18, "text_main", true))
	hb.add_child(pts_panel)
	panel.add_child(hb)
	return panel


## Hamur sandık (ilerleme çubuğu üstünde).
static func chest(canvas: CanvasItem, center: Vector2, s: float, open: bool, ready: bool) -> void:
	var wood: Color = Color("#C98A4B") if not open else Color("#9FD8AE")
	var body := Rect2(center + Vector2(-s * 0.5, -s * 0.15), Vector2(s, s * 0.55))
	round_rect(canvas, Rect2(body.position + Vector2(0, 3), body.size), wood.darkened(0.25), s * 0.12)
	round_rect(canvas, body, wood, s * 0.12)
	var lid := Rect2(center + Vector2(-s * 0.52, -s * 0.45 - (s * 0.12 if open else 0.0)), Vector2(s * 1.04, s * 0.34))
	round_rect(canvas, lid, wood.lightened(0.08), s * 0.16)
	canvas.draw_rect(Rect2(center + Vector2(-s * 0.08, -s * 0.2), Vector2(s * 0.16, s * 0.2)), Color("#F6CB47"))
	if ready:
		canvas.draw_circle(center + Vector2(s * 0.45, -s * 0.5), s * 0.14, Color("#F08A97"))
