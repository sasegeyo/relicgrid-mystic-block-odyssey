class_name PieceLibrary
extends RefCounted
## Tüm blok şekilleri, (0,0) koordinat normalizasyonu, dönme simetrisi tespiti,
## Joker (+) parçası, temaya duyarlı değerli taş paletleri ve vektörel rün çizimleri.

## Parçalara rastgele verilen renkler. Grup 12b: soluk bej "Antik Taş" çıkarıldı, yerine canlı turuncu (Mercan) geldi.
## relic_stone paleti eski kayıtlar ve taş çizimleri için PALETTES içinde kalır.
const PALETTE_ORDER: Array = [
	"jade",
	"amber",
	"amethyst",
	"ruby",
	"sapphire",
	"coral"
]

const PALETTES: Dictionary = {
	"jade": {
		"name": "Yeşim",
		"fill": Color("#3D9678"),
		"highlight": Color("#6EC2A4"),
		"shadow": Color("#26634F"),
		"inner": Color("#358469"),
		"rune": Color("#D2F0E4")
	},
	"amber": {
		"name": "Kehribar",
		"fill": Color("#C48A3E"),
		"highlight": Color("#E2B370"),
		"shadow": Color("#855922"),
		"inner": Color("#B07A34"),
		"rune": Color("#F5E6CC")
	},
	"amethyst": {
		"name": "Ametist",
		"fill": Color("#8267B2"),
		"highlight": Color("#AD96D6"),
		"shadow": Color("#54407A"),
		"inner": Color("#735A9E"),
		"rune": Color("#E6DEF5")
	},
	"ruby": {
		"name": "Yakut",
		"fill": Color("#BE5A5A"),
		"highlight": Color("#DF8888"),
		"shadow": Color("#803838"),
		"inner": Color("#A84D4D"),
		"rune": Color("#F5DADA")
	},
	"sapphire": {
		"name": "Safir",
		"fill": Color("#4B7FB5"),
		"highlight": Color("#7BAAD9"),
		"shadow": Color("#2F557D"),
		"inner": Color("#4170A1"),
		"rune": Color("#DCEAF7")
	},
	"coral": {
		"name": "Mercan",
		"fill": Color("#D9773A"),
		"highlight": Color("#F2A46E"),
		"shadow": Color("#934A1C"),
		"inner": Color("#C46A31"),
		"rune": Color("#FBE3D0")
	},
	"relic_stone": {
		"name": "Antik Taş",
		"fill": Color("#8A7F6E"),
		"highlight": Color("#B8AE9E"),
		"shadow": Color("#595145"),
		"inner": Color("#786E5F"),
		"rune": Color("#EDE5D5")
	}
}

static var _shapes_cache: Array[Dictionary] = []


## Koordinatları (0, 0) tabanına çeker ve kanonik sıraya dizer.
static func normalize_cells(src: Array[Vector2i]) -> Array[Vector2i]:
	if src.is_empty():
		return []
	var min_x: int = src[0].x
	var min_y: int = src[0].y
	for p in src:
		min_x = mini(min_x, p.x)
		min_y = mini(min_y, p.y)

	var out: Array[Vector2i] = []
	for p in src:
		var shifted := Vector2i(p.x - min_x, p.y - min_y)
		if not out.has(shifted):
			out.append(shifted)

	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y == b.y:
			return a.x < b.x
		return a.y < b.y
	)
	return out


## Şekli saat yönünde 90 derece döndürür ve (0, 0) tabanlı normalize eder.
static func rotate_cells_90(src: Array[Vector2i]) -> Array[Vector2i]:
	var rotated: Array[Vector2i] = []
	for p in src:
		rotated.append(Vector2i(-p.y, p.x))
	return normalize_cells(rotated)


## 1x1, 2x2, 3x3 veya Artı gibi 90° dönünce değişmeyen şekilleri tespit eder.
static func is_rotationally_symmetric(cells: Array[Vector2i]) -> bool:
	var norm: Array[Vector2i] = normalize_cells(cells)
	var rot: Array[Vector2i] = rotate_cells_90(norm)
	if norm.size() != rot.size():
		return false
	for i in range(norm.size()):
		if norm[i] != rot[i]:
			return false
	return true


static func compute_bounds(cells: Array[Vector2i]) -> Vector2i:
	var norm: Array[Vector2i] = normalize_cells(cells)
	if norm.is_empty():
		return Vector2i(1, 1)
	var max_x: int = 0
	var max_y: int = 0
	for p in norm:
		max_x = maxi(max_x, p.x)
		max_y = maxi(max_y, p.y)
	return Vector2i(max_x + 1, max_y + 1)


static func get_all_shapes() -> Array[Dictionary]:
	if not _shapes_cache.is_empty():
		return _shapes_cache

	# Grup 12b: merdiven (steps_5) ve çapraz parçalar (diag_2/diag_3) oyuncuyu yorduğu için çıkarıldı.
	# Artı, U ve büyük T seyrekleşti (ağırlık 4 -> 2) ve Normal Sonsuz'da hiç gelmez (PieceTray.AWKWARD_ENDLESS_SHAPES).
	var raw_defs: Array[Dictionary] = [
		{"id": "mono_1", "tier": 0, "weight": 11, "pts": [Vector2i(0, 0)]},
		{"id": "duo_h", "tier": 0, "weight": 12, "pts": [Vector2i(0, 0), Vector2i(1, 0)]},
		{"id": "duo_v", "tier": 0, "weight": 12, "pts": [Vector2i(0, 0), Vector2i(0, 1)]},
		{"id": "trio_h", "tier": 0, "weight": 12, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]},
		{"id": "trio_v", "tier": 0, "weight": 12, "pts": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)]},
		{"id": "sq_2x2", "tier": 0, "weight": 13, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]},
		{"id": "corner_tl", "tier": 0, "weight": 9, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]},
		{"id": "corner_tr", "tier": 0, "weight": 9, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]},
		{"id": "corner_bl", "tier": 0, "weight": 9, "pts": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]},
		{"id": "corner_br", "tier": 0, "weight": 9, "pts": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]},

		{"id": "quad_h", "tier": 1, "weight": 8, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]},
		{"id": "quad_v", "tier": 1, "weight": 8, "pts": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3)]},
		{"id": "l4_up", "tier": 1, "weight": 7, "pts": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2)]},
		{"id": "j4_up", "tier": 1, "weight": 7, "pts": [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 2), Vector2i(1, 2)]},
		{"id": "l4_right", "tier": 1, "weight": 7, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1)]},
		{"id": "j4_left", "tier": 1, "weight": 7, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1)]},
		{"id": "t4_down", "tier": 1, "weight": 7, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1)]},
		{"id": "t4_up", "tier": 1, "weight": 7, "pts": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)]},
		{"id": "t4_right", "tier": 1, "weight": 6, "pts": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 2)]},
		{"id": "t4_left", "tier": 1, "weight": 6, "pts": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)]},
		{"id": "z4_h", "tier": 1, "weight": 6, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1)]},
		{"id": "s4_h", "tier": 1, "weight": 6, "pts": [Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)]},
		{"id": "z4_v", "tier": 1, "weight": 5, "pts": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 2)]},
		{"id": "s4_v", "tier": 1, "weight": 5, "pts": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)]},

		{"id": "penta_h", "tier": 2, "weight": 4, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]},
		{"id": "penta_v", "tier": 2, "weight": 4, "pts": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3), Vector2i(0, 4)]},
		{"id": "big_l_bl", "tier": 2, "weight": 5, "pts": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]},
		{"id": "big_l_br", "tier": 2, "weight": 5, "pts": [Vector2i(2, 0), Vector2i(2, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]},
		{"id": "big_l_tl", "tier": 2, "weight": 5, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(0, 2)]},
		{"id": "big_l_tr", "tier": 2, "weight": 5, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2)]},
		{"id": "plus_5", "tier": 2, "weight": 2, "pts": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2)]},
		{"id": "rect_2x3", "tier": 2, "weight": 5, "pts": [
			Vector2i(0, 0), Vector2i(1, 0),
			Vector2i(0, 1), Vector2i(1, 1),
			Vector2i(0, 2), Vector2i(1, 2)
		]},
		{"id": "rect_3x2", "tier": 2, "weight": 5, "pts": [
			Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0),
			Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)
		]},
		{"id": "u_up", "tier": 2, "weight": 2, "pts": [Vector2i(0, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)]},
		{"id": "u_down", "tier": 2, "weight": 2, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(2, 1)]},
		{"id": "big_t", "tier": 2, "weight": 2, "pts": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(1, 2)]},
		{"id": "sq_3x3", "tier": 2, "weight": 4, "pts": [
			Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0),
			Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1),
			Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)
		]}
	]

	for def in raw_defs:
		var raw_pts: Array[Vector2i] = []
		for p in def["pts"]:
			raw_pts.append(p as Vector2i)
		var norm: Array[Vector2i] = normalize_cells(raw_pts)
		var b: Vector2i = compute_bounds(norm)
		_shapes_cache.append({
			"id": str(def["id"]),
			"tier": int(def["tier"]),
			"weight": int(def["weight"]),
			"cells": norm,
			"width": b.x,
			"height": b.y
		})

	return _shapes_cache


static func get_shape_by_id(shape_id: String) -> Dictionary:
	for sh in get_all_shapes():
		if str(sh["id"]) == shape_id:
			return sh
	return get_all_shapes()[0]


static func create_piece_instance(
	shape: Dictionary,
	rng: RandomNumberGenerator,
	special_rune: bool = false,
	specs: Dictionary = {}
) -> Dictionary:
	var pal_idx: int = rng.randi_range(0, PALETTE_ORDER.size() - 1)
	var pal_id: String = str(PALETTE_ORDER[pal_idx])
	var rune_id: int = rng.randi_range(0, 5)
	var cells_arr: Array[Vector2i] = []
	for p in shape["cells"]:
		cells_arr.append(p as Vector2i)
	var norm: Array[Vector2i] = normalize_cells(cells_arr)
	var b: Vector2i = compute_bounds(norm)
	return {
		"id": str(shape["id"]),
		"tier": int(shape.get("tier", 0)),
		"cells": norm,
		"width": b.x,
		"height": b.y,
		"palette_id": pal_id,
		"rune_id": rune_id,
		"special_rune": special_rune,
		"specs": specs.duplicate(true),
		## Mücevher taşıyan hücrenin sırası (-1: yok). PieceTray atar (Grup 12b).
		"gem": -1
	}


## Pastel tema blok renkleri (aydınlık ve karanlık modda aynı)
## Grup 12b: daha doygun, birbirinden kolay ayrılan renkler (eskisi: #86D39A, #F6CB47, #B08DE6, #F08A97, #6FB1EC).
const PASTEL_FILLS: Dictionary = {
	"jade": Color("#22DF88"),
	"amber": Color("#FFDA24"),
	"amethyst": Color("#B88AFF"),
	"ruby": Color("#FF527A"),
	"sapphire": Color("#38B4FF"),
	"coral": Color("#FF8730"),
	"relic_stone": Color("#CDB79E")
}


static func get_palette(palette_id: String) -> Dictionary:
	var palette := _theme_palette(palette_id)
	var fill: Color = palette["fill"]
	if fill.srgb_to_linear().get_luminance() < 0.19:
		palette = palette.duplicate()
		palette["fill"] = fill.lightened(0.32)
		palette["highlight"] = fill.lightened(0.58)
	return palette


static func _theme_palette(palette_id: String) -> Dictionary:
	var base: Dictionary = PALETTES[palette_id] if PALETTES.has(palette_id) else PALETTES["jade"]
	var tid: String = ThemeManager.get_active_theme_id()
	if tid == "pastel_light" or tid == "pastel_dark":
		var f: Color = PASTEL_FILLS.get(palette_id, PASTEL_FILLS["jade"])
		return {
			"name": base["name"],
			"fill": f,
			"highlight": f.lightened(0.42),
			"shadow": f.darkened(0.24),
			"inner": f.darkened(0.05),
			"rune": f.darkened(0.28)
		}
	if tid == "obsidian_gold":
		return {
			"name": base["name"],
			"fill": (base["fill"] as Color).darkened(0.14).lerp(Color("#D97706"), 0.14),
			"highlight": (base["highlight"] as Color).lerp(Color("#FDE68A"), 0.35),
			"shadow": Color("#120D14"),
			"inner": (base["inner"] as Color).darkened(0.18),
			"rune": Color("#FEF08A")
		}
	elif tid == "glacier_rune":
		return {
			"name": base["name"],
			"fill": (base["fill"] as Color).lerp(Color("#0EA5E9"), 0.22),
			"highlight": (base["highlight"] as Color).lerp(Color("#E0F2FE"), 0.38),
			"shadow": (base["shadow"] as Color).lerp(Color("#082F49"), 0.35),
			"inner": (base["inner"] as Color).lerp(Color("#0369A1"), 0.22),
			"rune": Color("#F0F9FF")
		}
	return base


static func draw_relic_tile(
	canvas: CanvasItem,
	rect: Rect2,
	palette_id: String,
	rune_id: int,
	alpha: float = 1.0,
	gold_pulse: float = 0.0,
	is_special_rune: bool = false,
	override_style: int = -1
) -> void:
	if rect.size.x <= 2.0 or rect.size.y <= 2.0:
		return
	var pal: Dictionary = get_palette(palette_id)
	if override_style >= 0 or block_style != BLOCK_STYLE_CLASSIC or ThemeManager.get_theme_data().get("clay", false):
		_draw_clay_tile(canvas, rect, pal, palette_id, rune_id, alpha, gold_pulse, is_special_rune, override_style)
		return
	var c_fill: Color = pal["fill"]
	var c_hi: Color = pal["highlight"]
	var c_sh: Color = pal["shadow"]
	var c_rune: Color = pal["rune"]

	if is_special_rune:
		c_hi = c_hi.lerp(Color("#FEF08A"), 0.55)
		c_rune = Color("#FEF08A")

	c_fill.a *= alpha
	c_hi.a *= alpha
	c_sh.a *= alpha
	c_rune.a *= alpha

	# Sade, göz yormayan mat tasarım (temiz hatlar, yumuşak derinlik)
	var bevel: float = clampf(rect.size.x * 0.06, 2.0, 3.5)

	# Alt gölge tabanı
	canvas.draw_rect(rect, c_sh * Color(1, 1, 1, 0.85 * alpha), true)

	# Temiz mat ana gövde
	var body_rect := Rect2(rect.position + Vector2(0.5, 0.5), rect.size - Vector2(1.0, bevel + 0.5))
	canvas.draw_rect(body_rect, c_fill, true)

	# İnce yumuşak üst ışık çizgisi
	var top_strip := Rect2(body_rect.position + Vector2(1.0, 1.0), Vector2(body_rect.size.x - 2.0, bevel))
	canvas.draw_rect(top_strip, c_hi * Color(1, 1, 1, 0.36 * alpha), true)

	# İnce temiz dış çerçeve
	var border_col: Color = Color("#D6B87A") if is_special_rune else c_hi.lerp(Color("#E6D7B8"), clampf(gold_pulse, 0.0, 1.0))
	border_col.a = alpha * (0.78 if is_special_rune else (0.34 + 0.24 * gold_pulse))
	canvas.draw_rect(Rect2(rect.position + Vector2(0.5, 0.5), rect.size - Vector2(1.0, 1.0)), border_col, false, 1.5 if is_special_rune else 1.0)

	if is_special_rune and rect.size.x >= 18.0:
		canvas.draw_rect(rect.grow(-3.0), Color(0.92, 0.84, 0.62, 0.36 * alpha), false, 1.0)

	if rect.size.x >= 16.0 and ThemeManager.colorblind_mode:
		draw_colorblind_symbol(canvas, rect.get_center() - Vector2(0.0, bevel * 0.2), rect.size.x * 0.22, palette_id, alpha * 0.88)
	elif rect.size.x >= 22.0:
		draw_rune_glyph(canvas, rect.get_center() - Vector2(0.0, bevel * 0.2), rect.size.x * 0.20, rune_id, c_rune * Color(1, 1, 1, 0.28))


static var _cached_fill_sb: StyleBoxFlat = null
static var _cached_border_sb: StyleBoxFlat = null


static func _round_rect(canvas: CanvasItem, r: Rect2, col: Color, radius: float) -> void:
	if _cached_fill_sb == null:
		_cached_fill_sb = StyleBoxFlat.new()
		_cached_fill_sb.anti_aliasing = true
	_cached_fill_sb.bg_color = col
	_cached_fill_sb.set_corner_radius_all(int(radius))
	_cached_fill_sb.draw(canvas.get_canvas_item(), r)


## Taş görünümü (Grup 12b + Grup 22 Taş Kaplamaları).
## Tamamı kozmetiktir, oyuna avantaj sağlamaz; renk körü sembolleri tüm kaplamalarda çalışır.
const BLOCK_STYLE_CLASSIC: int = 0
const BLOCK_STYLE_PLUMP: int = 1
const BLOCK_STYLE_FACETED: int = 2
const BLOCK_STYLE_CRYSTAL: int = 3
const BLOCK_STYLE_NEON_RUNE: int = 4
const BLOCK_STYLE_GOLD_LEAF: int = 5
const BLOCK_STYLE_MOSAIC: int = 6

const SKIN_ORDER: Array = [
	"faceted",
	"plump",
	"classic",
	"mosaic",
	"crystal",
	"neon_rune",
	"gold_leaf"
]

const SKIN_CATALOG: Dictionary = {
	"faceted": {"name": "KESME TAŞ", "cost": 0, "style": BLOCK_STYLE_FACETED},
	"plump": {"name": "DOLGUN", "cost": 1500, "style": BLOCK_STYLE_PLUMP},
	"classic": {"name": "KLASİK RÜN", "cost": 1500, "style": BLOCK_STYLE_CLASSIC},
	"mosaic": {"name": "MOZAİK", "cost": 2000, "style": BLOCK_STYLE_MOSAIC},
	"crystal": {"name": "KRİSTAL", "cost": 2500, "style": BLOCK_STYLE_CRYSTAL},
	"neon_rune": {"name": "NEON RÜN", "cost": 2500, "style": BLOCK_STYLE_NEON_RUNE},
	"gold_leaf": {"name": "ALTIN VARAK", "cost": 3000, "style": BLOCK_STYLE_GOLD_LEAF}
}

static var block_style: int = BLOCK_STYLE_FACETED


static func get_skin_data(skin_id: String) -> Dictionary:
	return SKIN_CATALOG.get(skin_id, SKIN_CATALOG["faceted"])


static func apply_skin(skin_id: String) -> void:
	var d: Dictionary = get_skin_data(skin_id)
	block_style = int(d.get("style", BLOCK_STYLE_FACETED))


## Hamur (clay) / kaplama blok dağıtıcı.
static func _draw_clay_tile(canvas: CanvasItem, rect: Rect2, pal: Dictionary, palette_id: String, rune_id: int, alpha: float, gold_pulse: float, is_special_rune: bool, override_style: int = -1) -> void:
	var st: int = override_style if override_style >= 0 else block_style
	match st:
		BLOCK_STYLE_PLUMP:
			_draw_plump_tile(canvas, rect, pal, palette_id, rune_id, alpha, gold_pulse, is_special_rune)
			return
		BLOCK_STYLE_FACETED:
			_draw_faceted_tile(canvas, rect, pal, palette_id, rune_id, alpha, gold_pulse, is_special_rune)
			return
		BLOCK_STYLE_CRYSTAL:
			_draw_crystal_tile(canvas, rect, pal, palette_id, rune_id, alpha, gold_pulse, is_special_rune)
			return
		BLOCK_STYLE_NEON_RUNE:
			_draw_neon_rune_tile(canvas, rect, pal, palette_id, rune_id, alpha, gold_pulse, is_special_rune)
			return
		BLOCK_STYLE_GOLD_LEAF:
			_draw_gold_leaf_tile(canvas, rect, pal, palette_id, rune_id, alpha, gold_pulse, is_special_rune)
			return
		BLOCK_STYLE_MOSAIC:
			_draw_mosaic_tile(canvas, rect, pal, palette_id, rune_id, alpha, gold_pulse, is_special_rune)
			return
	var sz: float = rect.size.x
	var rad: float = sz * 0.26
	var base_h: float = clampf(sz * 0.09, 2.0, 5.0)
	var c_fill: Color = pal["fill"]
	var c_sh: Color = pal["shadow"]
	var c_hi: Color = pal["highlight"]
	c_fill.a *= alpha
	c_sh.a *= alpha
	# Taban (alt koyu kalınlık)
	_round_rect(canvas, Rect2(rect.position + Vector2(0, base_h), rect.size - Vector2(0, base_h)), c_sh, rad)
	# Gövde
	var body := Rect2(rect.position, rect.size - Vector2(0, base_h))
	_round_rect(canvas, body, c_fill, rad)
	# Üst yumuşak ışık
	var hi := Rect2(body.position + Vector2(sz * 0.12, sz * 0.08), Vector2(body.size.x - sz * 0.24, body.size.y * 0.32))
	_round_rect(canvas, hi, Color(c_hi.r, c_hi.g, c_hi.b, 0.55 * alpha), hi.size.y * 0.5)
	# Alınabilir satır/ özel parlama
	_draw_tile_glow(canvas, body, rad, alpha, gold_pulse, is_special_rune)
	var center: Vector2 = body.get_center() + Vector2(0, sz * 0.03)
	if sz >= 16.0 and ThemeManager.colorblind_mode:
		draw_colorblind_symbol(canvas, center, sz * 0.22, palette_id, alpha * 0.9)
	elif sz >= 22.0:
		# Kabartma rün: altta açık, üstte koyu (bastırılmış gibi)
		var rc: Color = pal["rune"]
		draw_rune_glyph(canvas, center + Vector2(0, 1.2), sz * 0.21, rune_id, Color(c_hi.r, c_hi.g, c_hi.b, 0.55 * alpha))
		draw_rune_glyph(canvas, center, sz * 0.21, rune_id, Color(rc.r, rc.g, rc.b, 0.75 * alpha))


static func _draw_tile_glow(canvas: CanvasItem, body: Rect2, rad: float, alpha: float, gold_pulse: float, is_special_rune: bool) -> void:
	if gold_pulse > 0.3 or is_special_rune:
		if _cached_border_sb == null:
			_cached_border_sb = StyleBoxFlat.new()
			_cached_border_sb.draw_center = false
			_cached_border_sb.set_border_width_all(2)
			_cached_border_sb.anti_aliasing = true
		_cached_border_sb.border_color = Color(1.0, 0.86, 0.35, alpha * (0.9 if is_special_rune else gold_pulse))
		_cached_border_sb.set_corner_radius_all(int(rad))
		_cached_border_sb.draw(canvas.get_canvas_item(), body.grow(-1.0))


## Özel rün taşında (temizlenince +250) rün kalır; normal taşlar sade.
static func _draw_tile_center(canvas: CanvasItem, center: Vector2, sz: float, _pal: Dictionary, palette_id: String, rune_id: int, alpha: float, is_special_rune: bool) -> void:
	if sz >= 16.0 and ThemeManager.colorblind_mode:
		draw_colorblind_symbol(canvas, center, sz * 0.22, palette_id, alpha * 0.9)
	elif is_special_rune and sz >= 18.0:
		draw_rune_glyph(canvas, center, sz * 0.22, rune_id, Color(1.0, 0.97, 0.78, 0.92 * alpha))


## Stil 1 "Tombul": kalın taban, büyük yumuşak ışık ve parlak nokta; rün yok.
static func _draw_plump_tile(canvas: CanvasItem, rect: Rect2, pal: Dictionary, palette_id: String, rune_id: int, alpha: float, gold_pulse: float, is_special_rune: bool) -> void:
	var sz: float = rect.size.x
	var rad: float = sz * 0.24
	var base_h: float = clampf(sz * 0.13, 2.5, 7.0)
	var c_fill: Color = pal["fill"]
	var c_sh: Color = pal["shadow"]
	var c_hi: Color = pal["highlight"]
	c_fill.a *= alpha
	c_sh.a *= alpha
	_round_rect(canvas, Rect2(rect.position + Vector2(0, base_h), rect.size - Vector2(0, base_h)), c_sh, rad)
	var body := Rect2(rect.position, rect.size - Vector2(0, base_h))
	_round_rect(canvas, body, c_fill, rad)
	# Alt yarıda hafif koyulaşma (hacim)
	var lower := Rect2(body.position + Vector2(0, body.size.y * 0.55), Vector2(body.size.x, body.size.y * 0.45))
	_round_rect(canvas, lower, Color(c_sh.r, c_sh.g, c_sh.b, 0.18 * alpha), rad)
	# Büyük yumuşak üst ışık
	var hi := Rect2(body.position + Vector2(sz * 0.10, sz * 0.07), Vector2(body.size.x - sz * 0.20, body.size.y * 0.40))
	_round_rect(canvas, hi, Color(c_hi.r, c_hi.g, c_hi.b, 0.62 * alpha), hi.size.y * 0.5)
	# Parlak nokta
	canvas.draw_circle(body.position + Vector2(sz * 0.27, sz * 0.22), maxf(1.5, sz * 0.07), Color(1, 1, 1, 0.75 * alpha))
	_draw_tile_glow(canvas, body, rad, alpha, gold_pulse, is_special_rune)
	_draw_tile_center(canvas, body.get_center() + Vector2(0, sz * 0.03), sz, pal, palette_id, rune_id, alpha, is_special_rune)


## Stil 2 "Mücevher": yuvarlatılmış kesme değerli taş. Yuvarlak yuvalara tam oturur,
## canlı alt derinlik, iç parlaklık, cam parlama şeridi ve net ayırıcı kontur içerir.
static func _draw_faceted_tile(canvas: CanvasItem, rect: Rect2, pal: Dictionary, palette_id: String, rune_id: int, alpha: float, gold_pulse: float, is_special_rune: bool) -> void:
	var sz: float = rect.size.x
	var r: Rect2 = rect.grow(-0.6)
	var c_fill: Color = pal["fill"]
	var a: float = alpha
	if r.size.x <= 4.0 or r.size.y <= 4.0:
		canvas.draw_rect(rect, Color(c_fill.r, c_fill.g, c_fill.b, a), true)
		return
	var rad: float = clampf(sz * 0.19, 2.0, 12.0)
	var c_hi: Color = (pal["highlight"] as Color)
	var c_sh: Color = (pal["shadow"] as Color)
	var lip: float = clampf(sz * 0.10, 1.8, 5.5)

	# 1) Alt koyu 3B taş tabanı (hacim ve derinlik)
	_round_rect(canvas, r, Color(c_sh.darkened(0.22), a), rad)

	# 2) Ana yuvarlatılmış gövde (alt dudak üstünde)
	var body := Rect2(r.position, Vector2(r.size.x, r.size.y - lip * 0.65))
	_round_rect(canvas, body, Color(c_fill.r, c_fill.g, c_fill.b, a), rad)

	# 3) Üst parlak yontu kenarı
	var bevel_inset: float = clampf(sz * 0.11, 1.5, 6.5)
	var top_rim := Rect2(body.position + Vector2(1.5, 1.2), Vector2(body.size.x - 3.0, body.size.y * 0.44))
	_round_rect(canvas, top_rim, Color(c_hi.r, c_hi.g, c_hi.b, 0.46 * a), maxf(1.5, rad - 1.5))

	# 4) Kesme iç yüz (mücevher kalbi)
	var face := body.grow(-bevel_inset)
	if face.size.x > 4.0 and face.size.y > 4.0:
		var inner_rad: float = maxf(1.5, rad * 0.62)
		_round_rect(canvas, face, Color(c_fill.lerp(c_hi, 0.14), a), inner_rad)
		# Üst cam parlama bandı
		var gloss := Rect2(face.position + Vector2(1.0, 1.0), Vector2(face.size.x - 2.0, face.size.y * 0.36))
		_round_rect(canvas, gloss, Color(1.0, 1.0, 1.0, 0.24 * a), maxf(1.0, inner_rad * 0.7))
		# Alt ince gölge yansıması
		var shade := Rect2(Vector2(face.position.x + 1.0, face.end.y - face.size.y * 0.22), Vector2(face.size.x - 2.0, face.size.y * 0.22))
		_round_rect(canvas, shade, Color(c_sh.r, c_sh.g, c_sh.b, 0.26 * a), maxf(1.0, inner_rad * 0.6))
		# Köşe parıltı noktası
		if sz >= 20.0:
			var glint_r: float = maxf(1.5, sz * 0.055)
			canvas.draw_circle(face.position + Vector2(glint_r * 1.45, glint_r * 1.35), glint_r, Color(1.0, 1.0, 1.0, 0.68 * a))

	# 5) İnce keskin dış çerçeve (bitişik taşları net ayırır)
	if _cached_border_sb == null:
		_cached_border_sb = StyleBoxFlat.new()
		_cached_border_sb.draw_center = false
		_cached_border_sb.anti_aliasing = true
	_cached_border_sb.set_border_width_all(1)
	_cached_border_sb.border_color = Color(c_sh.r * 0.65, c_sh.g * 0.65, c_sh.b * 0.65, 0.58 * a)
	_cached_border_sb.set_corner_radius_all(int(rad))
	_cached_border_sb.draw(canvas.get_canvas_item(), r)

	if gold_pulse > 0.3 or is_special_rune:
		_cached_border_sb.set_border_width_all(2)
		_cached_border_sb.border_color = Color(1.0, 0.88, 0.38, a * (0.95 if is_special_rune else gold_pulse))
		_cached_border_sb.set_corner_radius_all(int(rad))
		_cached_border_sb.draw(canvas.get_canvas_item(), r.grow(-1.0))

	_draw_tile_center(canvas, body.get_center(), sz, pal, palette_id, rune_id, alpha, is_special_rune)


## Stil 3 "Kristal": yarı saydam cam yüzey, çapraz ışık kırılması ve parlak kenar.
static func _draw_crystal_tile(canvas: CanvasItem, rect: Rect2, pal: Dictionary, palette_id: String, rune_id: int, alpha: float, gold_pulse: float, is_special_rune: bool) -> void:
	var sz: float = rect.size.x
	var r: Rect2 = rect.grow(-0.5)
	var rad: float = sz * 0.20
	var c_fill: Color = pal["fill"]
	var c_hi: Color = pal["highlight"]
	var c_sh: Color = pal["shadow"]
	_round_rect(canvas, r, Color(c_sh.r, c_sh.g, c_sh.b, 0.88 * alpha), rad)
	var body := r.grow(-1.8)
	_round_rect(canvas, body, Color(c_fill.r, c_fill.g, c_fill.b, 0.78 * alpha), rad * 0.85)
	var p0: Vector2 = body.position
	var bsz: Vector2 = body.size
	var glint_poly := PackedVector2Array([
		p0 + Vector2(bsz.x * 0.08, bsz.y * 0.08),
		p0 + Vector2(bsz.x * 0.62, bsz.y * 0.08),
		p0 + Vector2(bsz.x * 0.22, bsz.y * 0.68),
		p0 + Vector2(bsz.x * 0.08, bsz.y * 0.44)
	])
	canvas.draw_colored_polygon(glint_poly, Color(1.0, 1.0, 1.0, 0.26 * alpha))
	var inner_c: Rect2 = body.grow(-sz * 0.14)
	if inner_c.size.x > 4.0:
		_round_rect(canvas, inner_c, Color(c_hi.r, c_hi.g, c_hi.b, 0.34 * alpha), rad * 0.5)
	canvas.draw_rect(r.grow(-0.5), Color(c_hi.r, c_hi.g, c_hi.b, 0.85 * alpha), false, 1.6)
	_draw_tile_glow(canvas, r, rad, alpha, gold_pulse, is_special_rune)
	_draw_tile_center(canvas, r.get_center(), sz, pal, palette_id, rune_id, alpha, is_special_rune)


## Stil 4 "Neon Rün": koyu taş gövde, parlayan neon çerçeve ve parlak rün çizgisi.
static func _draw_neon_rune_tile(canvas: CanvasItem, rect: Rect2, pal: Dictionary, palette_id: String, rune_id: int, alpha: float, gold_pulse: float, is_special_rune: bool) -> void:
	var sz: float = rect.size.x
	var r: Rect2 = rect.grow(-0.5)
	var rad: float = sz * 0.18
	var c_hi: Color = (pal["highlight"] as Color).lightened(0.18)
	var c_fill: Color = pal["fill"]
	var dark_body: Color = c_fill.darkened(0.68)
	_round_rect(canvas, r, Color(dark_body.r, dark_body.g, dark_body.b, 0.96 * alpha), rad)
	canvas.draw_rect(r.grow(-2.0), Color(c_fill.r, c_fill.g, c_fill.b, 0.42 * alpha), false, 4.0)
	canvas.draw_rect(r.grow(-2.0), Color(c_hi.r, c_hi.g, c_hi.b, 0.95 * alpha), false, 1.8)
	_draw_tile_glow(canvas, r, rad, alpha, gold_pulse, is_special_rune)
	var center: Vector2 = r.get_center()
	if sz >= 16.0 and ThemeManager.colorblind_mode:
		draw_colorblind_symbol(canvas, center, sz * 0.22, palette_id, alpha * 0.95)
	elif sz >= 18.0:
		draw_rune_glyph(canvas, center, sz * 0.24, rune_id, Color(c_hi.r, c_hi.g, c_hi.b, 0.95 * alpha))


## Stil 5 "Altın Varak": koyu değerli taş üstünde çift altın çerçeve ve köşe yaldızı.
static func _draw_gold_leaf_tile(canvas: CanvasItem, rect: Rect2, pal: Dictionary, palette_id: String, rune_id: int, alpha: float, gold_pulse: float, is_special_rune: bool) -> void:
	var sz: float = rect.size.x
	var r: Rect2 = rect.grow(-0.5)
	var c_fill: Color = (pal["fill"] as Color).darkened(0.18)
	var c_sh: Color = pal["shadow"]
	var gold := Color(0.98, 0.80, 0.30, 0.92 * alpha)
	var gold_hi := Color(1.0, 0.94, 0.65, 0.90 * alpha)
	canvas.draw_rect(r, Color(c_sh.r, c_sh.g, c_sh.b, alpha), true)
	canvas.draw_rect(r.grow(-2.0), Color(c_fill.r, c_fill.g, c_fill.b, alpha), true)
	canvas.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, r.size.y * 0.36)), Color(1, 0.96, 0.80, 0.14 * alpha), true)
	canvas.draw_rect(r.grow(-1.0), gold, false, 2.0)
	if sz >= 24.0:
		canvas.draw_rect(r.grow(-5.0), Color(gold.r, gold.g, gold.b, 0.55 * alpha), false, 1.0)
		var dot_r: float = maxf(1.3, sz * 0.045)
		for corner in [
			r.position + Vector2(4.0, 4.0),
			Vector2(r.end.x - 4.0, r.position.y + 4.0),
			Vector2(r.position.x + 4.0, r.end.y - 4.0),
			r.end - Vector2(4.0, 4.0)
		]:
			canvas.draw_circle(corner, dot_r, gold_hi)
	if gold_pulse > 0.3 or is_special_rune:
		canvas.draw_rect(r.grow(-0.5), Color(1.0, 0.92, 0.50, alpha * (0.95 if is_special_rune else gold_pulse)), false, 2.5)
	_draw_tile_center(canvas, r.get_center(), sz, pal, palette_id, rune_id, alpha, is_special_rune)


## Stil 6 "Mozaik": 4 küçük antik karo + ince derz çizgisi + parlak merkez taşı.
static func _draw_mosaic_tile(canvas: CanvasItem, rect: Rect2, pal: Dictionary, palette_id: String, rune_id: int, alpha: float, gold_pulse: float, is_special_rune: bool) -> void:
	var sz: float = rect.size.x
	var r: Rect2 = rect.grow(-0.5)
	var c_fill: Color = pal["fill"]
	var c_hi: Color = pal["highlight"]
	var c_sh: Color = pal["shadow"]
	canvas.draw_rect(r, Color(c_sh.r * 0.65, c_sh.g * 0.65, c_sh.b * 0.65, alpha), true)
	var gap: float = maxf(1.5, sz * 0.055)
	var sub_w: float = (r.size.x - gap * 3.0) * 0.5
	var sub_h: float = (r.size.y - gap * 3.0) * 0.5
	if sub_w > 2.0 and sub_h > 2.0:
		var tints: Array[Color] = [
			c_fill.lerp(c_hi, 0.28),
			c_fill,
			c_fill.lerp(c_sh, 0.14),
			c_fill.lerp(c_hi, 0.14)
		]
		for k in range(4):
			var gx: int = k % 2
			var gy: int = k / 2
			var sr := Rect2(
				r.position + Vector2(gap + float(gx) * (sub_w + gap), gap + float(gy) * (sub_h + gap)),
				Vector2(sub_w, sub_h)
			)
			var tc: Color = tints[k]
			canvas.draw_rect(sr, Color(tc.r, tc.g, tc.b, alpha), true)
			canvas.draw_rect(Rect2(sr.position, Vector2(sr.size.x, sr.size.y * 0.32)), Color(1, 1, 1, 0.16 * alpha), true)
	if gold_pulse > 0.3 or is_special_rune:
		canvas.draw_rect(r.grow(-1.0), Color(1.0, 0.86, 0.35, alpha * (0.95 if is_special_rune else gold_pulse)), false, 2.0)
	_draw_tile_center(canvas, r.get_center(), sz, pal, palette_id, rune_id, alpha, is_special_rune)


## Mücevher (Macera/Günlük hedefi): altın sarısı, altıgen kesimli kristal ve küçük parıltı.
## Taşın üstüne çizilir; mücevherli taşın satırı/sütunu temizlenince toplanır.
static func draw_gem(canvas: CanvasItem, center: Vector2, radius: float, alpha: float = 1.0, sparkle: float = 0.0) -> void:
	var r: float = maxf(4.0, radius)
	var outer := PackedVector2Array()
	for i in range(6):
		var ang: float = -PI * 0.5 + float(i) * TAU / 6.0
		outer.append(center + Vector2(cos(ang), sin(ang)) * r)
	var inner := PackedVector2Array()
	for i in range(6):
		var ang2: float = -PI * 0.5 + float(i) * TAU / 6.0
		inner.append(center + Vector2(cos(ang2), sin(ang2)) * r * 0.52)
	canvas.draw_circle(center, r * 1.12, Color(1.0, 0.92, 0.45, 0.28 * alpha))
	canvas.draw_colored_polygon(outer, Color(0.98, 0.72, 0.12, alpha))
	# Üst yüzeyler açık, alt yüzeyler koyu
	for i in range(6):
		var j: int = (i + 1) % 6
		var shade: float = [0.35, 0.18, -0.05, -0.22, -0.05, 0.25][i]
		var base := Color(0.99, 0.78, 0.20)
		var col: Color = base.lightened(shade) if shade >= 0.0 else base.darkened(-shade)
		canvas.draw_colored_polygon(PackedVector2Array([outer[i], outer[j], inner[j], inner[i]]), Color(col.r, col.g, col.b, alpha))
	canvas.draw_colored_polygon(inner, Color(1.0, 0.93, 0.55, alpha))
	var edge := outer.duplicate()
	edge.append(outer[0])
	canvas.draw_polyline(edge, Color(0.55, 0.32, 0.02, 0.9 * alpha), maxf(1.0, r * 0.12), true)
	# Parıltı
	var sp: Vector2 = center + Vector2(-r * 0.22, -r * 0.30)
	var sl: float = r * (0.30 + 0.12 * sparkle)
	canvas.draw_line(sp + Vector2(-sl, 0), sp + Vector2(sl, 0), Color(1, 1, 1, 0.9 * alpha), maxf(1.0, r * 0.10), true)
	canvas.draw_line(sp + Vector2(0, -sl), sp + Vector2(0, sl), Color(1, 1, 1, 0.9 * alpha), maxf(1.0, r * 0.10), true)


## Renk körü modu açıkken her renk paleti için belirgin geometrik sembol çizer:
## jade=daire, amber=üçgen, amethyst=baklava, ruby=kare, coral=çarpı, sapphire=artı.
static func draw_colorblind_symbol(canvas: CanvasItem, center: Vector2, radius: float, palette_id: String, alpha: float = 1.0) -> void:
	var r: float = maxf(3.5, radius)
	var fill_col := Color(1.0, 1.0, 1.0, 0.92 * alpha)
	var edge_col := Color(0.05, 0.08, 0.07, 0.88 * alpha)
	var edge_w: float = clampf(r * 0.24, 1.4, 2.6)

	match palette_id:
		"jade":
			canvas.draw_circle(center, r * 0.78, edge_col)
			canvas.draw_circle(center, r * 0.62, fill_col)
		"amber":
			var tri := PackedVector2Array([
				center + Vector2(0.0, -r * 0.88),
				center + Vector2(r * 0.84, r * 0.68),
				center + Vector2(-r * 0.84, r * 0.68)
			])
			canvas.draw_colored_polygon(tri, fill_col)
			var tri_edge := PackedVector2Array([tri[0], tri[1], tri[2], tri[0]])
			canvas.draw_polyline(tri_edge, edge_col, edge_w, true)
		"amethyst":
			var dia := PackedVector2Array([
				center + Vector2(0.0, -r * 0.92),
				center + Vector2(r * 0.82, 0.0),
				center + Vector2(0.0, r * 0.92),
				center + Vector2(-r * 0.82, 0.0)
			])
			canvas.draw_colored_polygon(dia, fill_col)
			var dia_edge := PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]])
			canvas.draw_polyline(dia_edge, edge_col, edge_w, true)
		"ruby":
			var sq := Rect2(center - Vector2(r * 0.66, r * 0.66), Vector2(r * 1.32, r * 1.32))
			canvas.draw_rect(sq, fill_col, true)
			canvas.draw_rect(sq, edge_col, false, edge_w)
		"coral":
			# Çarpı (X): mercan/turuncu
			var arm2: float = r * 0.70
			var w2: float = maxf(2.4, r * 0.40)
			for dvec in [Vector2(1, 1), Vector2(1, -1)]:
				canvas.draw_line(center - dvec * arm2, center + dvec * arm2, edge_col, w2 + 2.0, true)
			for dvec in [Vector2(1, 1), Vector2(1, -1)]:
				canvas.draw_line(center - dvec * arm2, center + dvec * arm2, fill_col, w2, true)
		"relic_stone":
			# İçi boş halka: kalıntı taşı (safir "+" ile çakışmaz)
			canvas.draw_arc(center, r * 0.72, 0.0, TAU, 24, edge_col, edge_w + 2.4, true)
			canvas.draw_arc(center, r * 0.72, 0.0, TAU, 24, fill_col, edge_w + 0.6, true)
		_:
			var arm: float = r * 0.82
			var w: float = maxf(2.4, r * 0.44)
			canvas.draw_line(center + Vector2(-arm, 0.0), center + Vector2(arm, 0.0), edge_col, w + 2.0, true)
			canvas.draw_line(center + Vector2(0.0, -arm), center + Vector2(0.0, arm), edge_col, w + 2.0, true)
			canvas.draw_line(center + Vector2(-arm, 0.0), center + Vector2(arm, 0.0), fill_col, w, true)
			canvas.draw_line(center + Vector2(0.0, -arm), center + Vector2(0.0, arm), fill_col, w, true)


static func draw_rune_glyph(canvas: CanvasItem, center: Vector2, radius: float, rune_id: int, col: Color) -> void:
	var r: float = maxf(3.0, radius)
	var w: float = clampf(r * 0.22, 1.4, 2.8)
	var glow_col := Color(col.r, col.g, col.b, col.a * 0.28)
	canvas.draw_circle(center, r * 0.85, glow_col)

	match posmod(rune_id, 6):
		0:
			var pts := PackedVector2Array([
				center + Vector2(0, -r),
				center + Vector2(r * 0.78, 0),
				center + Vector2(0, r),
				center + Vector2(-r * 0.78, 0),
				center + Vector2(0, -r)
			])
			canvas.draw_polyline(pts, col, w, true)
			canvas.draw_circle(center, r * 0.22, col)
		1:
			canvas.draw_line(center + Vector2(0, r), center + Vector2(0, -r), col, w, true)
			canvas.draw_line(center + Vector2(0, -r), center + Vector2(-r * 0.68, -r * 0.25), col, w, true)
			canvas.draw_line(center + Vector2(0, -r), center + Vector2(r * 0.68, -r * 0.25), col, w, true)
		2:
			var pts2 := PackedVector2Array([
				center + Vector2(-r * 0.7, -r * 0.8),
				center + Vector2(r * 0.7, -r * 0.8),
				center + Vector2(-r * 0.7, r * 0.8),
				center + Vector2(r * 0.7, r * 0.8),
				center + Vector2(-r * 0.7, -r * 0.8)
			])
			canvas.draw_polyline(pts2, col, w, true)
		3:
			canvas.draw_arc(center, r * 0.72, 0.0, TAU, 16, col, w, true)
			canvas.draw_line(center + Vector2(-r * 0.35, 0), center + Vector2(r * 0.35, 0), col, w, true)
			canvas.draw_line(center + Vector2(0, -r * 0.35), center + Vector2(0, r * 0.35), col, w, true)
		4:
			canvas.draw_line(center + Vector2(0, r), center + Vector2(0, -r * 0.9), col, w, true)
			canvas.draw_line(center + Vector2(0, -r * 0.1), center + Vector2(-r * 0.72, -r * 0.82), col, w, true)
			canvas.draw_line(center + Vector2(0, -r * 0.1), center + Vector2(r * 0.72, -r * 0.82), col, w, true)
		_:
			canvas.draw_line(center + Vector2(-r * 0.65, -r * 0.85), center + Vector2(-r * 0.65, r * 0.85), col, w, true)
			canvas.draw_line(center + Vector2(r * 0.65, -r * 0.85), center + Vector2(r * 0.65, r * 0.85), col, w, true)
			canvas.draw_line(center + Vector2(-r * 0.65, 0), center + Vector2(r * 0.65, 0), col, w, true)
			canvas.draw_circle(center + Vector2(0, -r * 0.5), r * 0.18, col)
