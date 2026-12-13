extends Control
## Macera haritası (hamur tasarım): 200 bölüm, aşağıdan yukarı kıvrılan bir yol üstünde
## tombul yuvarlak düğmeler. Tepeler, ağaçlar ve antik sütunlar kodla çizilir;
## her 20 bölümde bir bölge (biyom) değişir. Sadece ekranda görünen kısım çizilir.

const ROW_H: float = 132.0
const TOP_PAD: float = 120.0
const BOTTOM_PAD: float = 110.0
const NODE_D: float = 88.0
const CUR_D: float = 100.0
const STAGES_PER_BIOME: int = 20

## Bölge zemin renkleri: [aydınlık, karanlık]
const BIOME_GROUND: Array = [
	[Color("#BFE3A0"), Color("#36503F")],
	[Color("#F2D7A0"), Color("#5A4A33")],
	[Color("#CFE6F2"), Color("#34485A")],
	[Color("#F4C79A"), Color("#5A3F33")],
	[Color("#D9C8F0"), Color("#433A5A")]
]

var _bg_rect: ColorRect
var _scroll: ScrollContainer
var _map: Control
var _arrow: Control
var _arrow_base: Vector2 = Vector2.ZERO
var _time: float = 0.0
var _dark: bool = false
var _nodes: Dictionary = {}
## Harita 20'şer bölümlük bölgelere bölünür (telefonda dev tek sayfa yerine): 0 = 1-20, 1 = 21-40 ...
var _chapter: int = 0
var _first: int = 1
var _last: int = 20
var _chapter_lbl: Label
var _prev_btn: Button
var _next_btn: Button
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


func _ready() -> void:
	_dark = not ThemeManager.is_light_theme()
	_bg_rect = ColorRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)
	move_child(_bg_rect, 0)
	_chapter = _chapter_of(GameState.unlocked_stage)
	_build_ui()
	_scroll_to_stage.call_deferred(GameState.unlocked_stage)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		AudioManager.play_sfx("ui_click")
		ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")


func _process(delta: float) -> void:
	if _arrow == null or ThemeManager.reduced_motion:
		return
	_time += delta
	_arrow.position = _arrow_base + Vector2(0, sin(_time * 4.0) * 6.0)


func _build_ui() -> void:
	var td: Dictionary = ThemeManager.get_theme_data()
	_bg_rect.color = td["bg_deep"]

	var main_vbox: VBoxContainer = $SafeMargin/MainVBox
	ThemeManager.apply_safe_area_margins($SafeMargin)
	main_vbox.add_theme_constant_override("separation", 10)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	var back_btn := ThemeManager.make_back_button(func() -> void:
		ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")
	)
	top_bar.add_child(back_btn)
	var title_lbl := ThemeManager.make_title("MACERA", 30, "gold_light", true)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_lbl)
	var focus_btn := ThemeManager.make_button("GİT", 16, "emerald", 16, "play")
	focus_btn.custom_minimum_size = Vector2(114, 52)
	focus_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_scroll_to_stage(GameState.unlocked_stage)
	)
	top_bar.add_child(focus_btn)
	var star_pill := ThemeManager.make_button("%d / %d" % [GameState.get_total_stars(), GameState.MAX_CAMPAIGN_STAGE * 3], 17, "amber_solid", 18, "star")
	star_pill.custom_minimum_size = Vector2(142, 52)
	star_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(star_pill)
	main_vbox.add_child(top_bar)

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 8)
	_prev_btn = ThemeManager.make_button("", 18, "stone", 18, "back")
	_prev_btn.custom_minimum_size = Vector2(64, 50)
	_prev_btn.pressed.connect(func() -> void: _set_chapter(_chapter - 1, true))
	nav.add_child(_prev_btn)
	_chapter_lbl = ThemeManager.make_label("", 18, "text_main", true)
	_chapter_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(_chapter_lbl)
	_next_btn = ThemeManager.make_button("", 18, "stone", 18, "play")
	_next_btn.custom_minimum_size = Vector2(64, 50)
	_next_btn.pressed.connect(func() -> void: _set_chapter(_chapter + 1, false))
	nav.add_child(_next_btn)
	main_vbox.add_child(nav)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = false
	ThemeManager.enable_touch_scroll(_scroll)
	_map = Control.new()
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.mouse_filter = Control.MOUSE_FILTER_PASS
	_map.custom_minimum_size = Vector2(0, TOP_PAD + float(STAGES_PER_BIOME) * ROW_H + BOTTOM_PAD)
	_map.draw.connect(_draw_map)
	_map.resized.connect(_layout_nodes)
	_scroll.add_child(_map)
	main_vbox.add_child(_scroll)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _map.queue_redraw())

	_arrow = Control.new()
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.size = Vector2(40, 40)
	_arrow.draw.connect(func() -> void:
		var pts := PackedVector2Array([Vector2(8, 4), Vector2(32, 4), Vector2(32, 16), Vector2(38, 16), Vector2(20, 36), Vector2(2, 16), Vector2(8, 16)])
		_arrow.draw_colored_polygon(PackedVector2Array(Array(pts).map(func(p: Vector2) -> Vector2: return p + Vector2(0, 3))), Color("#D99A1E"))
		_arrow.draw_colored_polygon(pts, Color("#F6CB47"))
	)
	_map.add_child(_arrow)
	_rebuild_chapter()


func _chapter_of(st: int) -> int:
	return clampi((st - 1) / STAGES_PER_BIOME, 0, (GameState.MAX_CAMPAIGN_STAGE - 1) / STAGES_PER_BIOME)


func _rebuild_chapter() -> void:
	_first = _chapter * STAGES_PER_BIOME + 1
	_last = mini(_first + STAGES_PER_BIOME - 1, GameState.MAX_CAMPAIGN_STAGE)
	for st in _nodes.keys():
		(_nodes[st] as Control).queue_free()
	_nodes.clear()
	for st in range(_first, _last + 1):
		var node := _create_stage_node(st)
		_map.add_child(node)
		_nodes[st] = node
	_map.move_child(_arrow, -1)
	var biome: String = ThemeManager.tr_upper(ThemeManager.localize(LevelGenerator.get_biome_name_for_stage(_first)))
	_chapter_lbl.text = "%s  ·  %d-%d" % [biome, _first, _last]
	_prev_btn.disabled = _chapter <= 0
	_next_btn.disabled = _last >= GameState.MAX_CAMPAIGN_STAGE
	var cur: int = GameState.unlocked_stage
	_arrow.visible = cur >= _first and cur <= _last
	_layout_nodes.call_deferred()


## Bölge değiştir; geri giderken haritanın tepesinden, ileri giderken dibinden başla.
func _set_chapter(c: int, from_top: bool) -> void:
	var nc: int = clampi(c, 0, (GameState.MAX_CAMPAIGN_STAGE - 1) / STAGES_PER_BIOME)
	if nc == _chapter:
		return
	AudioManager.play_sfx("ui_click")
	_chapter = nc
	_rebuild_chapter()
	await get_tree().process_frame
	if not is_instance_valid(self) or _scroll == null or _map == null:
		return
	_scroll.scroll_vertical = 0 if from_top else int(_map.custom_minimum_size.y)
	_map.queue_redraw()


func _node_center(st: int) -> Vector2:
	var w: float = maxf(300.0, _map.size.x)
	var y: float = _map.custom_minimum_size.y - BOTTOM_PAD - float(st - _first) * ROW_H
	var x: float = w * 0.5 + sin(float(st - 1) * 0.85) * w * 0.27
	return Vector2(x, y)


func _layout_nodes() -> void:
	for st in _nodes.keys():
		var n: Control = _nodes[st]
		n.position = _node_center(st) - n.size * 0.5
	var cur: int = clampi(GameState.unlocked_stage, _first, _last)
	_arrow_base = _node_center(cur) + Vector2(-20, -CUR_D * 0.5 - 50)
	_map.queue_redraw()


func _create_stage_node(st: int) -> Control:
	var td: Dictionary = ThemeManager.get_theme_data()
	var v: Dictionary = td.get("variants", {})
	var unlocked: bool = st <= GameState.unlocked_stage
	var current: bool = st == GameState.unlocked_stage
	var stars: int = GameState.get_stage_stars(st)
	var d: float = CUR_D if current else NODE_D

	var holder := Control.new()
	holder.size = Vector2(d, d + 26)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Düğmeler temadan bağımsız parlak: karanlık / gece modunda zemine karışmasınlar
	var col: Color
	if current:
		col = Color("#F6CB47")
	elif unlocked:
		col = Color("#86D39A")
	else:
		col = Color("#FFF4E6") if not _dark else Color("#565068")
	var btn := Button.new()
	btn.size = Vector2(d, d)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS if unlocked else Control.MOUSE_FILTER_IGNORE
	var sb := ClayArt.circle_style(col, d)
	btn.add_theme_stylebox_override("normal", sb)
	var hov: StyleBoxFlat = sb.duplicate()
	hov.bg_color = col.lightened(0.06)
	btn.add_theme_stylebox_override("hover", hov)
	var prs: StyleBoxFlat = sb.duplicate()
	prs.border_width_bottom = 2
	btn.add_theme_stylebox_override("pressed", prs)
	btn.add_theme_stylebox_override("disabled", sb)
	var txt_col: Color = Color("#1F5E33") if (unlocked and not current) else (Color("#6A3F0A") if current else (Color("#9C7F6C") if not _dark else Color("#E4DCEB")))
	if unlocked:
		btn.text = str(st)
		if ThemeManager.font_display != null:
			btn.add_theme_font_override("font", ThemeManager.font_display)
		btn.add_theme_font_size_override("font_size", 36 if current else 30)
		btn.add_theme_color_override("font_color", txt_col)
		btn.add_theme_color_override("font_hover_color", txt_col)
		btn.add_theme_color_override("font_pressed_color", txt_col)
	else:
		btn.disabled = true
		btn.icon = ThemeManager.get_icon("lock")
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = false
		btn.add_theme_color_override("icon_disabled_color", txt_col)
	btn.pressed.connect(func() -> void:
		if _scroll_drag_moved:
			return
		AudioManager.play_sfx("ui_click")
		_launch_stage(st)
	)
	holder.add_child(btn)

	if not unlocked:
		var num_lbl := ThemeManager.make_label(str(st), 15, Color("#F4EDE4") if _dark else td["text_dim"], true)
		num_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5) if _dark else Color(1, 1, 1, 0.6))
		num_lbl.add_theme_constant_override("outline_size", 4)
		num_lbl.position = Vector2(0, d - 2)
		num_lbl.size = Vector2(d, 20)
		num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(num_lbl)

	if unlocked and not current:
		var star_row := Control.new()
		star_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		star_row.position = Vector2(0, d - 6)
		star_row.size = Vector2(d, 26)
		star_row.draw.connect(func() -> void:
			for k in range(3):
				ClayArt.star(star_row, Vector2(d * 0.5 + (k - 1) * 22.0, 13 + (0 if k == 1 else -3)), 10.0, k < stars)
		)
		holder.add_child(star_row)
	# Patron bölümü haritada belli olsun (tahta dolu başlar).
	if LevelGenerator.is_boss_stage(st):
		var boss_lbl := ThemeManager.make_label("PATRON", 13, Color("#DC2626"), true)
		boss_lbl.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.85) if not _dark else Color(0, 0, 0, 0.7))
		boss_lbl.add_theme_constant_override("outline_size", 5)
		boss_lbl.position = Vector2(-10, -18)
		boss_lbl.size = Vector2(d + 20, 16)
		boss_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(boss_lbl)
	if st <= 6 and unlocked:
		var tut := ThemeManager.make_label("ÖĞRETİCİ", 11, txt_col, true)
		tut.position = Vector2(0, d * 0.68)
		tut.size = Vector2(d, 14)
		tut.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(tut)
	return holder


func _biome_idx(st: int) -> int:
	return int((st - 1) / STAGES_PER_BIOME) % BIOME_GROUND.size()


func _path_x(y: float) -> float:
	var total_h: float = _map.custom_minimum_size.y
	var f: float = (total_h - BOTTOM_PAD - y) / ROW_H + float(_first)
	var st: int = clampi(int(floor(f)), _first, _last)
	if f <= float(_first):
		return _node_center(_first).x
	if st >= _last:
		return _node_center(_last).x
	var u: float = clampf(f - float(st), 0.0, 1.0)
	return lerpf(_node_center(st).x, _node_center(st + 1).x, u * u * (3.0 - 2.0 * u))


## Bir bölüm satırındaki süsler (yoldan ve düğmeden uzak, her açılışta aynı yerde).
func _row_decor(st: int) -> Array:
	var w: float = _map.size.x
	var rng := RandomNumberGenerator.new()
	rng.seed = st * 92821 + 17
	var c: Vector2 = _node_center(st)
	# Her bölgenin kendi süsleri: çayır, çöl, karlı, sonbahar, mistik
	var biome_kinds: Array = [
		["tree", "tree", "bush", "bush", "rock", "flowers", "flowers", "column", "tree", "bush"],
		["cactus", "cactus", "rock", "rock", "column", "column", "cactus", "rock", "bush", "column"],
		["pine", "pine", "pine", "rock", "rock", "pine", "bush", "column", "pine", "rock"],
		["autumn", "autumn", "mushroom", "mushroom", "rock", "autumn", "bush", "column", "autumn", "flowers"],
		["crystal", "crystal", "arch", "column", "crystal", "rock", "bush", "crystal", "column", "flowers"]
	]
	var kinds: Array = biome_kinds[_biome_idx(st)]
	var out: Array = []
	for k in range(6):
		var x: float = rng.randf_range(28.0, w - 28.0)
		var y: float = c.y + rng.randf_range(-ROW_H * 0.5, ROW_H * 0.5)
		var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
		if st % 7 == 3 and k == 0:
			kind = "arch"
		if st % 9 == 5 and k == 1 and _biome_idx(st) != 1:
			kind = "pond"
		# Ağaçlar yukarı doğru uzar: hem tabanı hem tepesi yoldan ve düğmelerden uzak olmalı
		var top_y: float = y - 60.0
		if absf(x - _path_x(y)) < 80.0 or absf(x - _path_x(top_y)) < 80.0:
			continue
		var near_node: bool = false
		for nst in [st - 1, st, st + 1]:
			if nst >= _first and nst <= _last:
				var nc: Vector2 = _node_center(nst)
				if Vector2(x, y).distance_to(nc) < 95.0 or Vector2(x, top_y).distance_to(nc) < 95.0:
					near_node = true
		if near_node:
			continue
		out.append({"kind": kind, "pos": Vector2(x, y), "s": rng.randf_range(0.85, 1.2), "seed": st * 10 + k})
	return out


func _draw_map() -> void:
	var w: float = _map.size.x
	var total_h: float = _map.custom_minimum_size.y
	var top: float = float(_scroll.scroll_vertical) - 200.0
	var bot: float = float(_scroll.scroll_vertical) + maxf(_scroll.size.y, 900.0) + 200.0
	var td: Dictionary = ThemeManager.get_theme_data()
	var font: Font = ThemeManager.font_display if ThemeManager.font_display != null else ThemeDB.fallback_font

	var min_st: int = clampi(int((total_h - BOTTOM_PAD - bot) / ROW_H) + _first, _first, _last)
	var max_st: int = clampi(int((total_h - BOTTOM_PAD - top) / ROW_H) + 2 + _first, _first, _last)

	# 1) Zemin (her satır kendi bölgesinin renginde, satır satır çok hafif ton farkı)
	for st in range(min_st, max_st + 1):
		var g: Color = BIOME_GROUND[_biome_idx(st)][1 if _dark else 0]
		var cy: float = _node_center(st).y
		_map.draw_rect(Rect2(Vector2(0, cy - ROW_H * 0.5), Vector2(w, ROW_H + 1)), g.lightened(0.02 if st % 2 == 0 else 0.0), true)
	if min_st == _first:
		_map.draw_rect(Rect2(Vector2(0, _node_center(_first).y + ROW_H * 0.5 - 1), Vector2(w, BOTTOM_PAD + 4)), BIOME_GROUND[_biome_idx(_first)][1 if _dark else 0], true)
	if max_st == _last:
		_map.draw_rect(Rect2(Vector2(0, 0), Vector2(w, TOP_PAD)), BIOME_GROUND[_biome_idx(max_st)][1 if _dark else 0], true)

	# 2) Arkadaki tombul tepeler (kenarlarda, yarısı ekran dışında)
	for st in range(min_st, max_st + 1):
		var g2: Color = BIOME_GROUND[_biome_idx(st)][1 if _dark else 0].darkened(0.06)
		var cy2: float = _node_center(st).y
		var left_side: bool = (st % 2 == 0)
		var hx: float = -30.0 if left_side else w + 30.0
		ClayArt.hill(_map, Vector2(hx, cy2 + 10.0), w * 0.62, 58.0 + float(st % 3) * 12.0, g2)

	# 3) Yol: gölge + koyu kenar + kum dolgu + ortada açık şerit + kenarda çakıllar
	var pts := PackedVector2Array()
	var y0: float = minf(total_h, bot)
	var y1: float = maxf(0.0, top)
	var y: float = y0
	while y >= y1:
		pts.append(Vector2(_path_x(y), y))
		y -= 12.0
	var path_col: Color = Color("#F3E1BF") if not _dark else Color("#6B5A48")
	if pts.size() >= 2:
		var shadow := PackedVector2Array()
		var lite := PackedVector2Array()
		for p in pts:
			shadow.append(p + Vector2(0, 7))
			lite.append(p + Vector2(-6, -2))
		_map.draw_polyline(shadow, Color(0, 0, 0, 0.10), 66.0, true)
		_map.draw_polyline(pts, path_col.darkened(0.16), 66.0, true)
		_map.draw_polyline(pts, path_col, 56.0, true)
		_map.draw_polyline(lite, path_col.lightened(0.25 if not _dark else 0.08), 16.0, true)
		for i in range(0, pts.size(), 3):
			var side: float = -1.0 if i % 2 == 0 else 1.0
			var pp: Vector2 = pts[i] + Vector2(side * 34.0, float(i % 5) * 2.0)
			ClayArt.ellipse(_map, pp, Vector2(4.5, 3.0), path_col.darkened(0.22))

	# 4) Süsler: arkadakiler önce çizilsin diye y'ye göre sıralı
	var items: Array = []
	for st in range(min_st, max_st + 1):
		items.append_array(_row_decor(st))
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].y < b["pos"].y)
	for it in items:
		var p2: Vector2 = it["pos"]
		var s: float = float(it["s"])
		match str(it["kind"]):
			"tree": ClayArt.tree(_map, p2, 58.0 * s, _dark)
			"bush": ClayArt.bush(_map, p2, 40.0 * s, _dark)
			"rock": ClayArt.rock(_map, p2, 32.0 * s, _dark)
			"flowers": ClayArt.flowers(_map, p2, int(it["seed"]))
			"column": ClayArt.column(_map, p2, 54.0 * s, _dark)
			"arch": ClayArt.arch(_map, p2, 64.0 * s, _dark)
			"cactus": ClayArt.cactus(_map, p2, 54.0 * s)
			"pine": ClayArt.pine(_map, p2, 66.0 * s, _dark)
			"autumn": ClayArt.tree_col(_map, p2, 58.0 * s, [Color("#F2A65A"), Color("#E9805A"), Color("#F6CB47")][int(it["seed"]) % 3])
			"mushroom": ClayArt.mushroom(_map, p2, 34.0 * s)
			"crystal": ClayArt.crystal(_map, p2, 50.0 * s)
			"pond": ClayArt.pond(_map, p2, 90.0 * s, _dark)

	# 5) Bulutlar (aydınlık modda, ara ara)
	if not _dark:
		for st in range(min_st, max_st + 1):
			if st % 4 == 1:
				var cc: Vector2 = _node_center(st)
				var cx: float = 70.0 if cc.x > w * 0.5 else w - 70.0
				ClayArt.cloud(_map, Vector2(cx, cc.y - ROW_H * 0.35), 64.0)

	# 6) Mevcut bölümün etrafında ışık huzmeleri
	var cur: int = GameState.unlocked_stage
	if cur >= min_st and cur <= max_st:
		var cc2: Vector2 = _node_center(cur)
		for r in range(10):
			var a: float = float(r) * TAU / 10.0
			var d1: Vector2 = Vector2(cos(a), sin(a))
			var d2: Vector2 = Vector2(cos(a + 0.16), sin(a + 0.16))
			_map.draw_colored_polygon(PackedVector2Array([cc2 + d1 * 54.0, cc2 + d1 * 88.0, cc2 + d2 * 88.0, cc2 + d2 * 54.0]), Color(1.0, 0.86, 0.35, 0.45))
		_map.draw_circle(cc2, 62.0, Color(1.0, 0.9, 0.5, 0.25))

	# 7) Bölge başlığı (her 20 bölümün başında)
	for st in range(min_st, max_st + 1):
		if (st - 1) % STAGES_PER_BIOME != 0:
			continue
		var c3: Vector2 = _node_center(st)
		var name_txt: String = ThemeManager.tr_upper(ThemeManager.localize(LevelGenerator.get_biome_name_for_stage(st)))
		var bw: float = 260.0
		var r3 := Rect2(Vector2(w * 0.5 - bw * 0.5, c3.y + 66), Vector2(bw, 42))
		ClayArt.puffy(_map, r3, td["card_bg"], 21.0, 5.0)
		_map.draw_string(font, Vector2(r3.position.x, r3.position.y + 29), name_txt, HORIZONTAL_ALIGNMENT_CENTER, bw, 20, td["gold_light"])


func _scroll_to_stage(st: int) -> void:
	var want: int = _chapter_of(st)
	if want != _chapter:
		_chapter = want
		_rebuild_chapter()
	await get_tree().process_frame
	if not is_instance_valid(self):
		return
	await get_tree().process_frame
	if not is_instance_valid(self) or _scroll == null or _map == null:
		return
	_layout_nodes()
	var c: Vector2 = _node_center(clampi(st, _first, _last))
	_scroll.scroll_vertical = int(maxf(0.0, c.y - _scroll.size.y * 0.6))
	_map.queue_redraw()


func _launch_stage(stage_num: int) -> void:
	GameState.active_mode = GameState.PlayMode.CAMPAIGN
	GameState.selected_stage = clampi(stage_num, 1, GameState.MAX_CAMPAIGN_STAGE)
	GameState.campaign_page = int((GameState.selected_stage - 1) / STAGES_PER_BIOME)
	ThemeManager.change_scene_smooth("res://scenes/GameScene.tscn")
