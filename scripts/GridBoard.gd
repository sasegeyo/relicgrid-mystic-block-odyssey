class_name GridBoard
extends Control
const BoardSim := preload("res://scripts/BoardSim.gd")
## 8x8 / 9x9 Izgara Tahtası: Object Pooling patlama düğümleri, 2 hamlelik Combo Grace,
## Bomba ilk tur koruması (skip_next_tick), Buz canı (*2/1) & buz-beyaz önizleme,
## Joker (+) çapraz temizleme, dalga patlamaları (distance * 0.035), Revive ve Kayıt/Yükleme.

signal board_resolved(summary: Dictionary)
signal booster_executed(booster_id: String, summary: Dictionary)
signal combo_changed(combo_streak: int, remaining_grace: int, max_grace: int)
signal fever_changed(charge: float, moves_left: int)

const COMBO_GRACE_MAX: int = 6
## "Tahta temizlendi" ödülü için en az bu kadar taş patlamalı (6. tur: 10 -> 8, tahta temizleme anları daha sık). Sekizgen tahtanın
## 4 hücrelik kenar satırı tek 1x4 parçayla doldurulup boş tahtada bedava bonus alınabiliyordu.
const ALL_CLEAR_MIN_CELLS: int = 8
const COLOR_GOLD_HIGHLIGHT := Color("#F59E0B")
const COLOR_GOLD_GLOW := Color("#FDE68A")
const COLOR_PARCHMENT := Color("#F3EFE6")
const COLOR_ICE_PREVIEW := Color(0.86, 0.96, 1.0, 0.90)

var rows: int = 8
var cols: int = 8
var cells: Array = []

var scoring_mode: String = "standard"
var spawn_dynamic_endless: bool = false
var is_boss_board: bool = false
## Grup 12b: mücevher hedefi olan bölümlerde tepsi parçalarına mücevher konma olasılığı (PieceTray kullanır).
var gem_rate: float = 0.0
var _turn_counter: int = 0
var _last_clear_turn := -2

# Çizim geometrisi
var cell_size: float = 64.0
var cell_gap: float = 5.0
var board_origin: Vector2 = Vector2.ZERO
var board_pixel_size: Vector2 = Vector2.ZERO

# Hayalet önizleme
var ghost_active: bool = false
var ghost_valid: bool = false
var ghost_anchor: Vector2i = Vector2i(-1, -1)
var ghost_piece: Dictionary = {}
var ghost_clear_rows: Array[int] = []
var ghost_clear_cols: Array[int] = []
var _ghost_invalid_cells: Array[Vector2i] = []

# Güçlendirici hedefleme modu ("", "hammer", "bomb")
var active_booster: String = ""
var _booster_hover_cell: Vector2i = Vector2i(-1, -1)
var _booster_touch_idx: int = -1

# Combo Grace durumu + FEVER / ATEŞ MODU durumu
var streak_count: int = 0
var moves_since_clear: int = 0
## Tur tabanlı kombo: her 3'lü turda en az bir temizleme -> kombo sürer.
## Yüksek komboda (COMBO_PAUSE_MIN+) bir tur kaçarsa kombo DURAKLAR; sonraki turun
## ilk taşı temizlerse KURTULUR (zincir başına bir kez). Aksi halde kombo biter.
const COMBO_PAUSE_MIN: int = 3
var round_had_clear: bool = false
var round_moves: int = 0
var combo_paused: bool = false
var combo_rescue_used: bool = false
var fever_charge: float = 0.0
var fever_moves_left: int = 0

# Object Pool (Sürekli instantiate / queue_free olmadan patlama animasyonları)
var _fx_node_pool: Array[Node] = []
var _pool_tile_tex: ImageTexture = null

# Görsel animasyon durumları
var _pulse_time: float = 0.0
var _rng := RandomNumberGenerator.new()
var _active_floating_labels: Array[Label] = []
## Oyun sonu perde kapanışı: >= 0 iken r >= _curtain_row_cutoff satırları grileşir (Revive'da -1 olur).
var _curtain_row_cutoff: int = -1
var _curtain_tween: Tween = null
const RuneSweep := preload("res://scripts/RuneSweep.gd")
var _sweep := RuneSweep.new()


func _ready() -> void:
	ThemeManager.register_hit_blocker(self)  # düğme dokunma halkaları buraya taşmaz
	_sweep.z_index = 5
	add_child(_sweep)
	_rng.randomize()
	_pool_tile_tex = _build_tile_fx_texture(24)
	resized.connect(_recalculate_metrics)
	ThemeManager.theme_changed.connect(_on_theme_changed)
	_ensure_static_layer()
	_recalculate_metrics()


func _on_theme_changed(_tid: String) -> void:
	queue_redraw()
	if _static_layer != null:
		_static_sig = 0
		_static_dirty = true
		_static_layer.queue_redraw()


func _process(delta: float) -> void:
	_pulse_time += delta
	var needs_redraw: bool = ghost_active or (active_booster != "") or not tutorial_cells.is_empty()
	_ensure_static_layer()

	for r in range(rows):
		if r >= cells.size():
			break
		var row_arr: Array = cells[r]
		for c in range(cols):
			var cell: Dictionary = row_arr[c]
			var anim_t: float = float(cell.get("pop_t", 1.0))
			if anim_t < 1.0:
				cell["pop_t"] = 1.0 if JuicyEffectsManager.reduced_motion() else minf(1.0, anim_t + delta / 0.13)
				needs_redraw = true
				if float(cell["pop_t"]) >= 1.0:
					_static_dirty = true  # animasyon bitti: taş sabit katmana geçer
			var flash_t: float = float(cell.get("flash_t", 0.0))
			if flash_t > 0.0:
				cell["flash_t"] = maxf(0.0, flash_t - delta * 12.0)
				needs_redraw = true
				if float(cell["flash_t"]) <= 0.0:
					_static_dirty = true
			if bool(cell.get("occupied", false)):
				var obs: int = int(cell.get("obstacle", 0))
				if obs == LevelGenerator.ObstacleType.CURSED_SEAL or bool(cell.get("special_rune", false)):
					needs_redraw = true

	if needs_redraw:
		queue_redraw()
	refresh_static_layer()


## Tahta durumu değiştiyse sabit katmanı yeniden çizer (imza karşılaştırması).
## Hücreleri hangi yoldan değiştirirse değiştirsin (yerleştirme, güçlendirici,
## kayıt yükleme, test) bir sonraki karede yakalanır.
func refresh_static_layer() -> bool:
	if _static_layer == null:
		return false
	# Tahtayı değiştiren her fonksiyon _static_dirty koyar (ucuz yol). İmza ise
	# emniyet ağı: dışarıdan doğrudan hücre yazan bir yol olursa en geç
	# SIG_CHECK_FRAMES karede yakalanır. Her karede tam tarama yapılmaz.
	_sig_frame += 1
	if not _static_dirty and _sig_frame < SIG_CHECK_FRAMES:
		return false
	_sig_frame = 0
	_static_dirty = false
	var sig: int = _compute_static_sig()
	if sig == _static_sig:
		return false
	_static_sig = sig
	_static_layer.queue_redraw()
	return true


## Öğretici: boş değilse parça sadece bu hücrelere bırakılabilir ve bu hücreler parlar.
var tutorial_cells: Array[Vector2i] = []


func set_tutorial_cells(list: Array) -> void:
	tutorial_cells.clear()
	for p in list:
		tutorial_cells.append(Vector2i(int(p[0]), int(p[1])))
	queue_redraw()


## Öğretici adımı için tahtaya hazır blok koyar. list: [[sütun, satır], ...]
func add_tutorial_blocks(list: Array, pal: String = "jade") -> void:
	_static_dirty = true
	for p in list:
		var c: int = int(p[0])
		var r: int = int(p[1])
		if not _in_bounds(r, c) or not bool(cells[r][c]["active"]):
			continue
		var cell: Dictionary = _make_empty_cell(true)
		cell["occupied"] = true
		cell["palette_id"] = pal
		cell["rune_id"] = (c + r) % 6
		cell["pop_t"] = 0.0
		cells[r][c] = cell
	queue_redraw()


func _fits_tutorial(piece_data: Dictionary, anchor: Vector2i) -> bool:
	if tutorial_cells.is_empty():
		return true
	for off in piece_data["cells"]:
		var v: Vector2i = off
		if not tutorial_cells.has(Vector2i(anchor.x + v.x, anchor.y + v.y)):
			return false
	return true


func setup_from_level(config: Dictionary) -> void:
	_sweep.reset()
	_static_dirty = true
	rows = int(config.get("rows", 8))
	cols = int(config.get("cols", 8))
	scoring_mode = str(config.get("scoring_mode", "standard"))
	spawn_dynamic_endless = bool(config.get("spawn_dynamic", false))
	is_boss_board = bool(config.get("boss", false))
	gem_rate = clampf(float(config.get("gem_rate", 0.0)), 0.0, 1.0)
	_turn_counter = 0
	_last_clear_turn = -2
	streak_count = 0
	moves_since_clear = 0
	round_had_clear = false
	round_moves = 0
	combo_paused = false
	combo_rescue_used = false
	fever_charge = 0.0
	fever_moves_left = 0
	fever_changed.emit(fever_charge, fever_moves_left)
	active_booster = ""
	_booster_hover_cell = Vector2i(-1, -1)
	reset_game_over_curtain()
	clear_ghost_preview()

	var mask: Array = config.get("active_mask", [])
	cells.clear()
	for r in range(rows):
		var row_arr: Array = []
		for c in range(cols):
			var is_active: bool = true
			if r < mask.size() and c < mask[r].size():
				is_active = bool(mask[r][c])
			row_arr.append(_make_empty_cell(is_active))
		cells.append(row_arr)

	var init_list: Array = config.get("initial_cells", [])
	for item in init_list:
		var r: int = int(item["row"])
		var c: int = int(item["col"])
		if _in_bounds(r, c) and bool(cells[r][c]["active"]):
			var obs_t: int = int(item["obstacle"])
			var ice_val: int = int(item.get("ice_layers", 0))
			if obs_t == LevelGenerator.ObstacleType.FROZEN_RELIC and ice_val <= 0:
				ice_val = 2
			cells[r][c] = {
				"active": true,
				"occupied": true,
				"obstacle": obs_t,
				"hp": int(item.get("hp", 1)),
				"max_hp": int(item.get("hp", 1)),
				"ice_layers": ice_val,
				"curse_timer": int(item.get("curse_timer", 0)),
				"curse_max": maxi(1, int(item.get("curse_max", 7))),
				"skip_next_tick": false,
				"palette_id": str(item.get("palette_id", "relic_stone")),
				"rune_id": int(item.get("rune_id", 0)),
				"special_rune": bool(item.get("special_rune", false)),
				"boss_tile": bool(item.get("boss_tile", false)),
				"pop_t": 0.0,
				"flash_t": 0.0
			}

	_recalculate_metrics()
	_emit_combo_state()
	queue_redraw()


func _make_empty_cell(is_active: bool) -> Dictionary:
	return {
		"active": is_active,
		"occupied": false,
		"obstacle": LevelGenerator.ObstacleType.NONE,
		"hp": 0,
		"max_hp": 0,
		"ice_layers": 0,
		"curse_timer": 0,
		"curse_max": 7,
		"skip_next_tick": false,
		"palette_id": "jade",
		"rune_id": 0,
		"special_rune": false,
		"pop_t": 1.0,
		"flash_t": 0.0
	}


func _recalculate_metrics() -> void:
	if size.x <= 10.0 or size.y <= 10.0:
		return
	_static_dirty = true
	var pad: float = 4.0
	var avail_w: float = maxf(64.0, size.x - pad * 2.0)
	var avail_h: float = maxf(64.0, size.y - pad * 2.0)
	cell_gap = 2.0 if maxi(rows, cols) <= 8 else 1.5
	var max_cw: float = (avail_w - cell_gap * float(cols - 1)) / float(cols)
	var max_ch: float = (avail_h - cell_gap * float(rows - 1)) / float(rows)
	cell_size = floorf(clampf(minf(max_cw, max_ch), 28.0, 104.0))
	board_pixel_size = Vector2(
		cell_size * float(cols) + cell_gap * float(cols - 1),
		cell_size * float(rows) + cell_gap * float(rows - 1)
	)
	board_origin = (size - board_pixel_size) * 0.5
	queue_redraw()


func _in_bounds(r: int, c: int) -> bool:
	return r >= 0 and r < rows and c >= 0 and c < cols


func get_cell_rect(r: int, c: int) -> Rect2:
	var step: float = cell_size + cell_gap
	var pos := board_origin + Vector2(float(c) * step, float(r) * step)
	return Rect2(pos, Vector2(cell_size, cell_size))


func get_cell_global_center(r: int, c: int) -> Vector2:
	return get_global_transform() * get_cell_rect(r, c).get_center()


func get_board_center_global() -> Vector2:
	return get_global_transform() * (board_origin + board_pixel_size * 0.5)


## Tahtanın (hücrelerin) ekrandaki gerçek dikdörtgeni; HUD ve bildirimler buna göre yerleşir.
func get_board_global_rect() -> Rect2:
	var xf: Transform2D = get_global_transform()
	return Rect2(xf * board_origin, board_pixel_size * xf.get_scale())


## Gerçek bir tahta temizleme mi: satır patladı, tahta boş kaldı ve yeterince taş temizlendi.
static func is_real_all_clear(lines: int, cleared_cells: int, occupied_after: int) -> bool:
	return lines > 0 and occupied_after == 0 and cleared_cells >= ALL_CLEAR_MIN_CELLS


func get_occupied_count() -> int:
	var count: int = 0
	for r in range(rows):
		for c in range(cols):
			if bool(cells[r][c]["active"]) and bool(cells[r][c]["occupied"]):
				count += 1
	return count


func get_remaining_grace_moves() -> int:
	if streak_count <= 0:
		return 0
	if combo_paused:
		return 1
	# Bu turda temizleme yapıldıysa kombo güvende (3); yoksa kalan taş sayısı
	return 3 if round_had_clear else maxi(0, 3 - round_moves)


func _emit_combo_state() -> void:
	combo_changed.emit(streak_count, get_remaining_grace_moves(), 3)


func restore_combo_state(
	saved_streak: int,
	saved_moves_since_clear: int,
	saved_round_had_clear: Variant = null,
	saved_round_moves: int = 0,
	saved_combo_paused: bool = false,
	saved_combo_rescue_used: bool = false
) -> void:
	streak_count = maxi(0, saved_streak)
	moves_since_clear = clampi(saved_moves_since_clear, 0, COMBO_GRACE_MAX)
	round_had_clear = (streak_count > 0) if saved_round_had_clear == null else bool(saved_round_had_clear)
	round_moves = maxi(0, saved_round_moves)
	combo_paused = saved_combo_paused
	combo_rescue_used = saved_combo_rescue_used
	_emit_combo_state()


func restore_fever_state(saved_charge: float, saved_moves_left: int) -> void:
	fever_charge = clampf(saved_charge, 0.0, 1.0)
	fever_moves_left = maxi(0, saved_moves_left)
	fever_changed.emit(fever_charge, fever_moves_left)


func export_rng_state() -> Dictionary:
	return {
		"seed": str(_rng.seed),
		"state": str(_rng.state)
	}


func import_rng_state(d: Dictionary) -> void:
	if d.has("seed") and str(d["seed"]) != "":
		_rng.seed = str(d["seed"]).to_int()
	if d.has("state") and str(d["state"]) != "":
		_rng.state = str(d["state"]).to_int()


# --- OBJECT POOLING (Blok Patlama Düğümleri) ---

func _get_pooled_fx_node() -> Sprite2D:
	while not _fx_node_pool.is_empty():
		var n: Node = _fx_node_pool.pop_back()
		if is_instance_valid(n) and n is Sprite2D:
			var sp: Sprite2D = n
			sp.show()
			return sp
	var fresh := Sprite2D.new()
	fresh.texture = _pool_tile_tex
	fresh.z_index = 18
	add_child(fresh)
	return fresh


func _return_fx_node(sp: Sprite2D) -> void:
	if not is_instance_valid(sp):
		return
	sp.hide()
	_fx_node_pool.append(sp)


func _spawn_pooled_wave_pop(r: int, c: int, col: Color, delay: float) -> void:
	if JuicyEffectsManager.reduced_motion():
		return
	var sp: Sprite2D = _get_pooled_fx_node()
	var rect: Rect2 = get_cell_rect(r, c)
	var tex_sz: float = maxf(1.0, float(_pool_tile_tex.get_width()))
	var base_scale: float = rect.size.x / tex_sz
	sp.position = rect.get_center()
	sp.scale = Vector2(base_scale, base_scale)
	sp.modulate = Color(col.r, col.g, col.b, 0.95)

	if not is_inside_tree():
		_return_fx_node(sp)
		return

	var world_pos: Vector2 = get_cell_global_center(r, c)
	var tile_w: float = rect.size.x
	var tw := create_tween()
	if delay > 0.001:
		tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		JuicyEffectsManager.shatter_tile_at(world_pos, tile_w, col)
		JuicyEffectsManager.burst_at(world_pos, col, 9)
	)
	tw.tween_property(sp, "scale", Vector2(base_scale * 1.38, base_scale * 1.38), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(sp, "scale", Vector2(0.05, 0.05), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(sp, "modulate:a", 0.0, 0.10)
	tw.tween_callback(func() -> void: _return_fx_node(sp))


func _build_tile_fx_texture(px_size: int) -> ImageTexture:
	var img := Image.create(px_size, px_size, false, Image.FORMAT_RGBA8)
	for y in range(px_size):
		for x in range(px_size):
			var edge: bool = (x == 0 or y == 0 or x == px_size - 1 or y == px_size - 1)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.65 if edge else 1.0))
	return ImageTexture.create_from_image(img)


# --- GÜÇLENDİRİCİ (ÇEKİÇ & BOMBA) ---

func set_booster_targeting(booster_id: String) -> void:
	active_booster = booster_id
	_booster_hover_cell = Vector2i(-1, -1)
	_booster_touch_idx = -1
	if active_booster != "":
		clear_ghost_preview()
	queue_redraw()


func _local_pos_to_cell(local_pos: Vector2) -> Vector2i:
	var step: float = cell_size + cell_gap
	var c: int = int(floor((local_pos.x - board_origin.x + cell_gap * 0.5) / step))
	var r: int = int(floor((local_pos.y - board_origin.y + cell_gap * 0.5) / step))
	if _in_bounds(r, c) and bool(cells[r][c]["active"]):
		return Vector2i(c, r)
	return Vector2i(-1, -1)


func _gui_input(event: InputEvent) -> void:
	if active_booster == "":
		return

	if event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION or _booster_touch_idx >= 0:
			return
		var mm: InputEventMouseMotion = event
		_booster_hover_cell = _local_pos_to_cell(mm.position)
		queue_redraw()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION or _booster_touch_idx >= 0:
			return
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var target: Vector2i = _local_pos_to_cell(mb.position)
			if target.x >= 0:
				_try_execute_booster_at(target.y, target.x)
				accept_event()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			# Mobilde basılı tutup hedefi görerek bırakma (press-drag-release): 1 hücrelik yanlış dokunuş gücü yakmaz
			_booster_touch_idx = st.index
			_booster_hover_cell = _local_pos_to_cell(st.position)
			queue_redraw()
			accept_event()
		elif _booster_touch_idx < 0 or st.index == _booster_touch_idx:
			_booster_touch_idx = -1
			var rel_target: Vector2i = _local_pos_to_cell(st.position)
			if rel_target.x >= 0:
				_try_execute_booster_at(rel_target.y, rel_target.x)
			else:
				_booster_hover_cell = Vector2i(-1, -1)
				queue_redraw()
			accept_event()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _booster_touch_idx < 0 or sd.index == _booster_touch_idx:
			var drag_target: Vector2i = _local_pos_to_cell(sd.position)
			if drag_target != _booster_hover_cell:
				_booster_hover_cell = drag_target
				queue_redraw()
			accept_event()


func _try_execute_booster_at(r: int, c: int) -> void:
	if active_booster == "hammer":
		use_hammer_at(r, c)
	elif active_booster == "bomb":
		use_bomb_at(r, c)


func use_hammer_at(r: int, c: int) -> bool:
	_static_dirty = true
	if not _in_bounds(r, c) or not bool(cells[r][c]["active"]) or not bool(cells[r][c]["occupied"]):
		AudioManager.play_invalid()
		return false

	var cell: Dictionary = cells[r][c]
	var was_obs: bool = (int(cell["obstacle"]) != LevelGenerator.ObstacleType.NONE)
	var was_special: bool = bool(cell.get("special_rune", false))
	var had_gem: bool = bool(cell.get("gem", false))
	var gem_g: Vector2 = get_cell_global_center(r, c)
	cells[r][c] = _make_empty_cell(true)

	active_booster = ""
	_booster_hover_cell = Vector2i(-1, -1)
	AudioManager.play_booster()
	JuicyEffectsManager.shake(6.0, 0.18)
	_spawn_pooled_wave_pop(r, c, COLOR_GOLD_GLOW, 0.0)

	var pts: int = 150 if was_obs else (250 if was_special else 60)
	_spawn_floating_text("+%d" % pts, get_cell_rect(r, c).get_center(), COLOR_GOLD_GLOW, 26)
	queue_redraw()

	var summary: Dictionary = {
		"score_gained": pts,
		"obstacles_broken": 1 if was_obs else 0,
		"gems_collected": 1 if had_gem else 0,
		"gem_globals": [gem_g] if had_gem else [],
		"coins_gained": 0,
		"occupied_count": get_occupied_count()
	}
	booster_executed.emit("hammer", summary)
	return true


func use_bomb_at(center_r: int, center_c: int) -> bool:
	_static_dirty = true
	if not _in_bounds(center_r, center_c) or not bool(cells[center_r][center_c]["active"]):
		AudioManager.play_invalid()
		return false

	var hit_any: bool = false
	var obs_broken: int = 0
	var tiles_cleared: int = 0
	var specials_cleared: int = 0
	var gems_got: int = 0
	var gem_globals: Array = []

	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			var rr: int = center_r + dr
			var cc: int = center_c + dc
			if not _in_bounds(rr, cc) or not bool(cells[rr][cc]["active"]):
				continue
			if bool(cells[rr][cc]["occupied"]):
				hit_any = true
				if int(cells[rr][cc]["obstacle"]) != LevelGenerator.ObstacleType.NONE:
					obs_broken += 1
				if bool(cells[rr][cc].get("special_rune", false)):
					specials_cleared += 1
				if bool(cells[rr][cc].get("gem", false)):
					gems_got += 1
					gem_globals.append(get_cell_global_center(rr, cc))
				tiles_cleared += 1
				cells[rr][cc] = _make_empty_cell(true)
				var dist: float = Vector2(float(dc), float(dr)).length()
				_spawn_pooled_wave_pop(rr, cc, COLOR_GOLD_HIGHLIGHT, dist * 0.035)

	if not hit_any:
		AudioManager.play_invalid()
		return false

	active_booster = ""
	_booster_hover_cell = Vector2i(-1, -1)
	AudioManager.play_bomb_explode()
	JuicyEffectsManager.shake(9.5, 0.28)

	var pts: int = tiles_cleared * 40 + obs_broken * 150 + specials_cleared * 250
	_spawn_floating_text(ThemeManager.localize("BOMBA +%d") % pts, get_cell_rect(center_r, center_c).get_center(), COLOR_GOLD_GLOW, 30)
	queue_redraw()

	var summary: Dictionary = {
		"score_gained": pts,
		"obstacles_broken": obs_broken,
		"gems_collected": gems_got,
		"gem_globals": gem_globals,
		"coins_gained": 0,
		"occupied_count": get_occupied_count()
	}
	booster_executed.emit("bomb", summary)
	return true


## Revive (İkinci Şans): Tahtadaki en yoğun (2*radius+1)x(2*radius+1) bölgeyi temizler
## (eşitlikte merkeze en yakın bölge seçilir) — ortası boş kenarları tıkalı tahtalarda alan boşa gitmez.
func clear_densest_area(radius: int = 1) -> Vector2i:
	var best_r: int = int(rows / 2)
	var best_c: int = int(cols / 2)
	var best_occ: int = -1
	var best_dist_sq: float = INF
	var mid_r: float = float(rows - 1) * 0.5
	var mid_c: float = float(cols - 1) * 0.5
	var r_lo: int = mini(radius, rows - 1)
	var r_hi: int = maxi(r_lo, rows - 1 - radius)
	var c_lo: int = mini(radius, cols - 1)
	var c_hi: int = maxi(c_lo, cols - 1 - radius)
	for cr in range(r_lo, r_hi + 1):
		for cc in range(c_lo, c_hi + 1):
			var occ_n: int = 0
			for r in range(maxi(0, cr - radius), mini(rows, cr + radius + 1)):
				for c in range(maxi(0, cc - radius), mini(cols, cc + radius + 1)):
					if bool(cells[r][c]["active"]) and bool(cells[r][c]["occupied"]):
						occ_n += 1
			var dsq: float = (float(cr) - mid_r) * (float(cr) - mid_r) + (float(cc) - mid_c) * (float(cc) - mid_c)
			if occ_n > best_occ or (occ_n == best_occ and dsq < best_dist_sq):
				best_occ = occ_n
				best_dist_sq = dsq
				best_r = cr
				best_c = cc
	_clear_area_around(best_r, best_c, radius)
	return Vector2i(best_c, best_r)


## Revive (İkinci Şans): Merkez (2*radius+1)x(2*radius+1) alanı ve value <= 1 kalan kritik bombaları temizler.
func clear_center_area(radius: int = 1) -> void:
	_clear_area_around(int(rows / 2), int(cols / 2), radius)


func _clear_area_around(cr: int, cc: int, radius: int) -> void:
	_static_dirty = true
	for r in range(maxi(0, cr - radius), mini(rows, cr + radius + 1)):
		for c in range(maxi(0, cc - radius), mini(cols, cc + radius + 1)):
			if bool(cells[r][c]["active"]) and bool(cells[r][c]["occupied"]):
				cells[r][c] = _make_empty_cell(true)
				_spawn_pooled_wave_pop(r, c, COLOR_GOLD_GLOW, 0.0)

	# Tahtada patlamak üzere olan (curse_timer <= 1) kritik bombaları da etkisizleştir
	for r in range(rows):
		for c in range(cols):
			var cell: Dictionary = cells[r][c]
			if bool(cell["occupied"]) and int(cell["obstacle"]) == LevelGenerator.ObstacleType.CURSED_SEAL:
				if int(cell["curse_timer"]) <= 1:
					cells[r][c] = _make_empty_cell(true)
					_spawn_pooled_wave_pop(r, c, Color("#F87171"), 0.04)

	AudioManager.play_rescue()
	JuicyEffectsManager.shake(7.5, 0.25)
	queue_redraw()


# --- KAYIT / YÜKLEME ---

func export_occupied_cells() -> Array:
	var out: Array = []
	for r in range(rows):
		for c in range(cols):
			var cell: Dictionary = cells[r][c]
			if bool(cell["active"]) and bool(cell["occupied"]):
				var obs: int = int(cell["obstacle"])
				var block_val: int = int(cell["hp"])
				if obs == LevelGenerator.ObstacleType.FROZEN_RELIC:
					block_val = int(cell["ice_layers"])
				elif obs == LevelGenerator.ObstacleType.CURSED_SEAL:
					block_val = int(cell["curse_timer"])
				out.append({
					"x": c,
					"y": r,
					"color": str(cell["palette_id"]),
					"block_type": obs,
					"block_value": block_val,
					"rune_id": int(cell["rune_id"]),
					"special_rune": bool(cell.get("special_rune", false)),
					"lightning": bool(cell.get("lightning", false)),
					"gem": bool(cell.get("gem", false)),
					"skip_next_tick": bool(cell.get("skip_next_tick", false))
				})
	return out


const _SS := preload("res://scripts/SafeSave.gd")

func import_occupied_cells(saved_cells: Array) -> void:
	_static_dirty = true
	for r in range(rows):
		for c in range(cols):
			var was_active: bool = bool(cells[r][c]["active"])
			cells[r][c] = _make_empty_cell(was_active)

	for item_var in saved_cells:
		if typeof(item_var) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = item_var
		var c: int = _SS.as_int(item, "x", -1)
		var r: int = _SS.as_int(item, "y", -1)
		if not _in_bounds(r, c) or not bool(cells[r][c]["active"]):
			continue
		var obs: int = clampi(_SS.as_int(item, "block_type", 0), 0, LevelGenerator.ObstacleType.CURSED_SEAL)
		var bval: int = clampi(_SS.as_int(item, "block_value", 1), 1, 99)
		cells[r][c] = {
			"active": true,
			"occupied": true,
			"obstacle": obs,
			"hp": bval if obs == LevelGenerator.ObstacleType.CRACKED_STONE else 1,
			"max_hp": maxi(2, bval) if obs == LevelGenerator.ObstacleType.CRACKED_STONE else 1,
			"ice_layers": bval if obs == LevelGenerator.ObstacleType.FROZEN_RELIC else 0,
			"curse_timer": bval if obs == LevelGenerator.ObstacleType.CURSED_SEAL else 0,
			"curse_max": maxi(5, bval),
			"skip_next_tick": _SS.as_bool(item, "skip_next_tick", false),
			"palette_id": _SS.as_str(item, "color", "jade"),
			"rune_id": _SS.as_int(item, "rune_id", 0),
			"special_rune": _SS.as_bool(item, "special_rune", false),
			"lightning": _SS.as_bool(item, "lightning", false),
			"gem": _SS.as_bool(item, "gem", false),
			"pop_t": 1.0,
			"flash_t": 0.0
		}
	queue_redraw()


# --- PARÇA UYUM VE YERLEŞTİRME ---

func can_place_piece(piece_data: Dictionary, anchor: Vector2i) -> bool:
	if piece_data.is_empty() or not piece_data.has("cells"):
		return false

	for offset in piece_data["cells"]:
		var vp: Vector2i = offset
		var c: int = anchor.x + vp.x
		var r: int = anchor.y + vp.y
		if not _in_bounds(r, c):
			return false
		var cell: Dictionary = cells[r][c]
		if not bool(cell["active"]) or bool(cell["occupied"]):
			return false
	return true


func has_any_valid_move(pieces: Array) -> bool:
	for p in pieces:
		if typeof(p) != TYPE_DICTIONARY or p.is_empty():
			continue
		if can_piece_fit_anywhere(p):
			return true
	return false


func can_piece_fit_anywhere(piece_data: Dictionary) -> bool:
	for r in range(rows):
		for c in range(cols):
			if can_place_piece(piece_data, Vector2i(c, r)):
				return true
	return false


func get_occupancy_ratio() -> float:
	var active_total: int = 0
	var occ_total: int = 0
	for r in range(rows):
		for c in range(cols):
			if bool(cells[r][c]["active"]):
				active_total += 1
				if bool(cells[r][c]["occupied"]):
					occ_total += 1
	if active_total == 0:
		return 0.0
	return float(occ_total) / float(active_total)


func get_remaining_obstacle_count() -> int:
	var total: int = 0
	for r in range(rows):
		for c in range(cols):
			var cell: Dictionary = cells[r][c]
			if bool(cell["occupied"]) and int(cell["obstacle"]) != LevelGenerator.ObstacleType.NONE:
				total += 1
	return total


func update_hover_preview(piece_data: Dictionary, global_visual_center: Vector2) -> Dictionary:
	if piece_data.is_empty():
		clear_ghost_preview()
		return {"valid": false, "anchor": Vector2i(-1, -1)}

	var local_center: Vector2 = get_global_transform().affine_inverse() * global_visual_center
	var step: float = cell_size + cell_gap
	var pw: float = float(piece_data["width"]) * step - cell_gap
	var ph: float = float(piece_data["height"]) * step - cell_gap
	var local_top_left: Vector2 = local_center - Vector2(pw, ph) * 0.5

	var margin: float = step * 1.15
	var board_rect := Rect2(board_origin - Vector2(margin, margin), board_pixel_size + Vector2(margin * 2.0, margin * 2.0))
	if not board_rect.has_point(local_center):
		clear_ghost_preview()
		return {"valid": false, "anchor": Vector2i(-1, -1)}

	var exact_x: float = (local_top_left.x - board_origin.x) / step
	var exact_y: float = (local_top_left.y - board_origin.y) / step
	var base_anchor := Vector2i(int(round(exact_x)), int(round(exact_y)))
	var best_anchor := base_anchor
	var valid: bool = false
	var best_score: float = 999.0
	var max_snap: float = 0.78 if tutorial_cells.is_empty() else 1.8

	# Oyuncunun tam nişan aldığı hücre geçerliyse (merkeze <= 0.48 hücre) asla yan hücreye kaydırma!
	var base_dist: float = Vector2(exact_x - float(base_anchor.x), exact_y - float(base_anchor.y)).length()
	if base_dist <= 0.48 and can_place_piece(piece_data, base_anchor) and _fits_tutorial(piece_data, base_anchor):
		best_anchor = base_anchor
		valid = true
	else:
		# Yalnızca tam hücre doluysa/kenardaysa yumuşak mıknatısla en yakın boş yuvaya oturt
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var cand := Vector2i(base_anchor.x + dx, base_anchor.y + dy)
				if not can_place_piece(piece_data, cand) or not _fits_tutorial(piece_data, cand):
					continue
				var dist: float = Vector2(exact_x - float(cand.x), exact_y - float(cand.y)).length()
				if dist > max_snap:
					continue
				var sim_c: Dictionary = _simulate_completed_lines(piece_data, cand)
				var clr_cnt: int = (sim_c["rows"] as Array).size() + (sim_c["cols"] as Array).size()
				var score: float = dist - float(clr_cnt) * 0.15
				# Sınırdaki ufak el titreşimlerinde mevcut önizlemeyi koru.
				# Merkeze doğrudan nişan alma ve öğretici hedefleri önceliklidir.
				if ghost_valid and cand == ghost_anchor and is_same(piece_data, ghost_piece) and tutorial_cells.is_empty():
					score -= 0.04
				if score < best_score:
					best_score = score
					best_anchor = cand
					valid = true

	# Bir hücre üzerinde çok sayıda dokunma olayı gelebilir.
	if valid and ghost_valid and best_anchor == ghost_anchor and is_same(piece_data, ghost_piece) and not _static_dirty:
		return {"valid": true, "anchor": best_anchor}
	var prev_rows := ghost_clear_rows
	var prev_cols := ghost_clear_cols
	ghost_active = valid
	ghost_valid = valid
	ghost_anchor = best_anchor
	ghost_piece = piece_data
	ghost_clear_rows = []
	ghost_clear_cols = []
	_ghost_invalid_cells.clear()

	if valid:
		var sim: Dictionary = _simulate_completed_lines(piece_data, best_anchor)
		ghost_clear_rows = sim["rows"]
		ghost_clear_cols = sim["cols"]
	else:
		# Sığmayan konumda tahta içindeyse hangi hücreye takıldığını gösteren ince kırmızı ipucu
		var board_r := Rect2(board_origin, board_pixel_size)
		if board_r.has_point(local_center):
			for off in piece_data["cells"]:
				var vp: Vector2i = off
				var ir: int = base_anchor.y + vp.y
				var ic: int = base_anchor.x + vp.x
				if _in_bounds(ir, ic) and bool(cells[ir][ic]["active"]):
					_ghost_invalid_cells.append(Vector2i(ic, ir))

	if ghost_clear_rows != prev_rows or ghost_clear_cols != prev_cols:
		_static_dirty = true
	queue_redraw()
	return {"valid": valid, "anchor": best_anchor}


func clear_ghost_preview() -> void:
	if ghost_active or not ghost_clear_rows.is_empty() or not ghost_clear_cols.is_empty() or not _ghost_invalid_cells.is_empty():
		if not ghost_clear_rows.is_empty() or not ghost_clear_cols.is_empty():
			_static_dirty = true
		ghost_active = false
		ghost_valid = false
		ghost_piece = {}
		ghost_clear_rows.clear()
		ghost_clear_cols.clear()
		_ghost_invalid_cells.clear()
		queue_redraw()


func _simulate_completed_lines(piece_data: Dictionary, anchor: Vector2i) -> Dictionary:
	var placed_set: Dictionary = {}
	for offset in piece_data["cells"]:
		var vp: Vector2i = offset
		placed_set[Vector2i(anchor.x + vp.x, anchor.y + vp.y)] = true

	var full_rows: Array[int] = []
	for r in range(rows):
		var active_cnt: int = 0
		var full: bool = true
		for c in range(cols):
			var cell: Dictionary = cells[r][c]
			if not bool(cell["active"]):
				continue
			active_cnt += 1
			if not bool(cell["occupied"]) and not placed_set.has(Vector2i(c, r)):
				full = false
				break
		if active_cnt > 0 and full:
			full_rows.append(r)

	var full_cols: Array[int] = []
	for c in range(cols):
		var active_cnt: int = 0
		var full: bool = true
		for r in range(rows):
			var cell: Dictionary = cells[r][c]
			if not bool(cell["active"]):
				continue
			active_cnt += 1
			if not bool(cell["occupied"]) and not placed_set.has(Vector2i(c, r)):
				full = false
				break
		if active_cnt > 0 and full:
			full_cols.append(c)

	# Yıldırım (+) artı patlama önizlemesi (BoardSim.resolve_clears ile birebir aynı kural)
	if not full_rows.is_empty() or not full_cols.is_empty():
		var lightning_pts: Array[Vector2i] = []
		var specs: Dictionary = piece_data.get("specs", {}) if typeof(piece_data.get("specs", {})) == TYPE_DICTIONARY else {}
		if str(specs.get("type", "")) == "lightning" and not (piece_data["cells"] as Array).is_empty():
			var p0: Vector2i = piece_data["cells"][0]
			var lr0: int = anchor.y + p0.y
			var lc0: int = anchor.x + p0.x
			if full_rows.has(lr0) or full_cols.has(lc0):
				lightning_pts.append(Vector2i(lc0, lr0))
		for rr in full_rows:
			for c in range(cols):
				if bool(cells[rr][c]["occupied"]) and bool(cells[rr][c].get("lightning", false)):
					lightning_pts.append(Vector2i(c, rr))
		for cc in full_cols:
			for r in range(rows):
				if bool(cells[r][cc]["occupied"]) and bool(cells[r][cc].get("lightning", false)):
					lightning_pts.append(Vector2i(cc, r))
		for lp in lightning_pts:
			if not full_rows.has(lp.y):
				full_rows.append(lp.y)
			if not full_cols.has(lp.x):
				full_cols.append(lp.x)

	return {"rows": full_rows, "cols": full_cols}


func place_piece(piece_data: Dictionary, anchor: Vector2i) -> Dictionary:
	_static_dirty = true
	clear_ghost_preview()
	if not can_place_piece(piece_data, anchor):
		return {"placed": false}

	_turn_counter += 1
	var pal_id: String = str(piece_data.get("palette_id", "jade"))
	var rune_id: int = int(piece_data.get("rune_id", 0))
	var piece_is_special: bool = bool(piece_data.get("special_rune", false))
	var specs: Dictionary = piece_data.get("specs", {})
	var gem_idx: int = int(piece_data.get("gem", -1))
	var placed_coords: Array[Vector2i] = []

	var idx_in_piece: int = 0
	for offset in piece_data["cells"]:
		var vp: Vector2i = offset
		var c: int = anchor.x + vp.x
		var r: int = anchor.y + vp.y
		var cell_special: bool = (piece_is_special and idx_in_piece == 0)
		var obs_t: int = LevelGenerator.ObstacleType.NONE
		var ice_val: int = 0
		var bomb_val: int = 0
		var skip_tick: bool = false

		var is_lightning: bool = false
		# DDA özel parça özellikleri (ilk hücrede buz, bomba veya sürpriz YILDIRIM bloğu gelebilir)
		if idx_in_piece == 0 and not specs.is_empty():
			var spec_type: String = str(specs.get("type", ""))
			if spec_type == "ice":
				obs_t = LevelGenerator.ObstacleType.FROZEN_RELIC
				ice_val = maxi(1, int(specs.get("value", 2)))
			elif spec_type == "bomb":
				obs_t = LevelGenerator.ObstacleType.CURSED_SEAL
				bomb_val = maxi(4, int(specs.get("value", 8)))
				skip_tick = true # Bomba ilk tur koruması!
			elif spec_type == "lightning":
				is_lightning = true

		cells[r][c] = {
			"active": true,
			"occupied": true,
			"obstacle": obs_t,
			"hp": 1,
			"max_hp": 1,
			"ice_layers": ice_val,
			"curse_timer": bomb_val,
			"curse_max": maxi(5, bomb_val),
			"skip_next_tick": skip_tick,
			"palette_id": pal_id,
			"rune_id": rune_id,
			"special_rune": cell_special,
			"lightning": is_lightning,
			"gem": idx_in_piece == gem_idx,
			"pop_t": 0.0,
			"flash_t": 0.25
		}
		placed_coords.append(Vector2i(c, r))
		idx_in_piece += 1


	# Tamamlanan satır/sütun, yıldırım, engel/komşu hasarı ve Fever ek temizlemeleri ortak saf simülatörden hesaplanır
	var sim_state: Dictionary = BoardSim.snapshot_from_board(self)
	var sim_res: Dictionary = BoardSim.resolve_clears(sim_state)
	var full_rows: Array = sim_res["full_rows"]
	var full_cols: Array = sim_res["full_cols"]
	var lines_count: int = int(sim_res["lines_count"])
	var obstacles_broken: int = int(sim_res["obstacles_broken"])
	var obstacles_damaged: int = int(sim_res["obstacles_damaged"])
	var special_runes_cleared: int = 0
	var gems_collected: int = 0
	var gem_globals: Array = []
	var cleared_n: int = 0
	var ice_cracked_any: bool = bool(sim_res["ice_cracked_any"])

	var wave_origin := Vector2.ZERO
	for coord in placed_coords:
		wave_origin += Vector2(coord)
	wave_origin /= float(maxi(1, placed_coords.size()))
	if lines_count > 0 and not JuicyEffectsManager.reduced_motion() and DisplayServer.get_name() != "headless" and JuicyEffectsManager.fx_admit(1.0, JuicyEffectsManager.FxPrio.MID):
		_sweep.play(full_rows, full_cols, wave_origin, get_cell_rect(0, 0).get_center(), cell_size + cell_gap, rows, cols, fever_moves_left > 0, PieceLibrary.get_palette(pal_id).highlight, _last_clear_turn == _turn_counter - 1)

	if lines_count > 0:
		_last_clear_turn = _turn_counter

	var combo_rescued: bool = false
	var combo_lost: bool = false
	if lines_count > 0:
		if combo_paused:
			combo_paused = false
			combo_rescue_used = true
			combo_rescued = true
		streak_count += 1
		moves_since_clear = 0
		round_had_clear = true

		# Satır ve sütun ışık dalgaları (JuicyEffectsManager.flash_line)
		for r in full_rows:
			var r_center: Vector2 = get_global_transform() * Vector2(
				board_origin.x + board_pixel_size.x * 0.5,
				get_cell_rect(int(r), 0).get_center().y
			)
			JuicyEffectsManager.flash_line(r_center, Vector2(board_pixel_size.x, cell_size * 0.72), COLOR_GOLD_GLOW)
		for c in full_cols:
			var c_center: Vector2 = get_global_transform() * Vector2(
				get_cell_rect(0, int(c)).get_center().x,
				board_origin.y + board_pixel_size.y * 0.5
			)
			JuicyEffectsManager.flash_line(c_center, Vector2(cell_size * 0.72, board_pixel_size.y), COLOR_GOLD_GLOW)

		for lc in sim_res["lightning_hits"]:
			var lcv: Vector2i = lc
			var r_center: Vector2 = get_global_transform() * Vector2(board_origin.x + board_pixel_size.x * 0.5, get_cell_rect(lcv.y, 0).get_center().y)
			var c_center: Vector2 = get_global_transform() * Vector2(get_cell_rect(0, lcv.x).get_center().x, board_origin.y + board_pixel_size.y * 0.5)
			JuicyEffectsManager.flash_line(r_center, Vector2(board_pixel_size.x, cell_size * 0.85), Color("#38BDF8"))
			JuicyEffectsManager.flash_line(c_center, Vector2(cell_size * 0.85, board_pixel_size.y), Color("#38BDF8"))

		cleared_n = (sim_res["cleared_cells"] as Array).size()
		for coord_var in sim_res["cleared_cells"]:
			var coord: Vector2i = coord_var
			var cell: Dictionary = cells[coord.y][coord.x]
			var obs: int = int(cell["obstacle"])
			var wave_delay: float = Vector2(coord).distance_to(wave_origin) * 0.032
			if bool(cell.get("gem", false)):
				gems_collected += 1
				gem_globals.append(get_cell_global_center(coord.y, coord.x))
			if obs == LevelGenerator.ObstacleType.NONE:
				var pal_info: Dictionary = PieceLibrary.get_palette(str(cell["palette_id"]))
				var burst_col: Color = COLOR_GOLD_GLOW if bool(cell.get("special_rune", false)) else pal_info["highlight"]
				var shatter_col: Color = COLOR_GOLD_GLOW if bool(cell.get("special_rune", false)) else pal_info["fill"]
				if bool(cell.get("special_rune", false)):
					special_runes_cleared += 1
				_spawn_pooled_wave_pop(coord.y, coord.x, burst_col, wave_delay)
				if DisplayServer.get_name() != "headless" and not JuicyEffectsManager.reduced_motion():
					var g_pos: Vector2 = get_cell_global_center(coord.y, coord.x)
					var t_sz: float = cell_size * 0.90
					if wave_delay <= 0.01:
						JuicyEffectsManager.shatter_tile_at(g_pos, t_sz, shatter_col)
					else:
						get_tree().create_timer(wave_delay, true, false, true).timeout.connect(func() -> void:
							JuicyEffectsManager.shatter_tile_at(g_pos, t_sz, shatter_col)
						)
			elif obs == LevelGenerator.ObstacleType.FROZEN_RELIC:
				_spawn_pooled_wave_pop(coord.y, coord.x, Color("#93C5FD"), wave_delay)
			elif obs == LevelGenerator.ObstacleType.CRACKED_STONE:
				_spawn_pooled_wave_pop(coord.y, coord.x, Color("#D6C7AE"), wave_delay)
			elif obs == LevelGenerator.ObstacleType.CURSED_SEAL:
				_spawn_pooled_wave_pop(coord.y, coord.x, Color("#C084FC"), wave_delay)
			cells[coord.y][coord.x] = _make_empty_cell(true)

		var sim_hp: PackedByteArray = sim_state["hp"]
		var sim_ice: PackedByteArray = sim_state["ice"]
		for coord_var in sim_res["damaged_cells"]:
			var coord: Vector2i = coord_var
			var cell: Dictionary = cells[coord.y][coord.x]
			var obs: int = int(cell["obstacle"])
			var cidx: int = coord.y * cols + coord.x
			if obs == LevelGenerator.ObstacleType.FROZEN_RELIC:
				cell["ice_layers"] = int(sim_ice[cidx])
				cell["flash_t"] = 1.0
				cell["pop_t"] = 0.25
				JuicyEffectsManager.burst_at(get_cell_global_center(coord.y, coord.x), Color("#BAE6FD"), 10)
			elif obs == LevelGenerator.ObstacleType.CRACKED_STONE:
				cell["hp"] = int(sim_hp[cidx])
				cell["flash_t"] = 1.0
				cell["pop_t"] = 0.3
				JuicyEffectsManager.burst_at(get_cell_global_center(coord.y, coord.x), Color("#F59E0B"), 8)

		for nb_var in sim_res["neighbor_cleared"]:
			var nb: Vector2i = nb_var
			cells[nb.y][nb.x] = _make_empty_cell(true)
			_spawn_pooled_wave_pop(nb.y, nb.x, Color("#D6C7AE"), 0.05)

		for nb_var in sim_res["neighbor_damaged"]:
			var nb: Vector2i = nb_var
			var nb_cell: Dictionary = cells[nb.y][nb.x]
			nb_cell["hp"] = int(sim_hp[nb.y * cols + nb.x])
			nb_cell["flash_t"] = 1.0
			nb_cell["pop_t"] = 0.35
			JuicyEffectsManager.burst_at(get_cell_global_center(nb.y, nb.x), Color("#FDE68A"), 8)
	else:
		# Duraklamış kombo: yeni turun ilk taşı temizlemediyse kombo biter
		if combo_paused and round_moves == 0:
			combo_paused = false
			combo_lost = streak_count > 0
			streak_count = 0
			combo_rescue_used = false
		if streak_count > 0:
			moves_since_clear += 1
	round_moves += 1

	# Fever ek temizlemeleri bomba sayacından ÖNCE uygulanır (BoardSim ile aynı sıra: önce tüm temizleme)
	var fever_idx: int = 0
	for ep_var in sim_res["fever_extras"]:
		var ep: Vector2i = ep_var
		if bool(cells[ep.y][ep.x].get("gem", false)):
			gems_collected += 1
			gem_globals.append(get_cell_global_center(ep.y, ep.x))
		var ep_delay: float = 0.08 + float(fever_idx) * 0.085
		_spawn_pooled_wave_pop(ep.y, ep.x, Color("#FDE047"), ep_delay)
		JuicyEffectsManager.shatter_tile_at(get_cell_global_center(ep.y, ep.x), cell_size * 0.85, Color("#F97316"))
		cells[ep.y][ep.x] = _make_empty_cell(true)
		fever_idx += 1

	var curse_spread_count: int = _tick_cursed_seals()

	if spawn_dynamic_endless and (_turn_counter % 4 == 0):
		_spawn_dynamic_special_tile()

	# Puanlama
	var place_pts: int = placed_coords.size() * 10
	var combo_factor: float = _combo_multiplier_for_lines(lines_count)
	var total_gained: int = 0
	var streak_mult: float = 1.0

	if scoring_mode == LevelGenerator.MODE_NORMAL_ENDLESS:
		if lines_count > 0 and streak_count >= 2:
			streak_mult = _endless_streak_mult(streak_count)
		var line_pts: int = int(round(float(lines_count * 100) * combo_factor * streak_mult))
		total_gained = place_pts + line_pts
	elif scoring_mode == LevelGenerator.MODE_SPECIAL_ENDLESS:
		var base_clear: float = float(lines_count * 100) * combo_factor
		var obs_pts: float = float(obstacles_broken * 150 + (obstacles_damaged - obstacles_broken) * 35)
		var spec_pts: float = float(special_runes_cleared * 250)
		if lines_count > 0 and streak_count >= 2:
			streak_mult = _endless_streak_mult(streak_count)
		total_gained = place_pts + int(round((base_clear + obs_pts + spec_pts) * streak_mult))
	else:
		if lines_count > 0 and streak_count >= 2:
			streak_mult = minf(5.0, 1.0 + float(streak_count - 1) * 0.4)
		var line_pts_std: int = int(round(float(lines_count * 100) * combo_factor * streak_mult))
		var obs_pts_std: int = obstacles_broken * 100 + (obstacles_damaged - obstacles_broken) * 25
		total_gained = place_pts + line_pts_std + obs_pts_std

	# FEVER / ATEŞ MODU: 2x puan + her temizlemede 2 ekstra blok zincirleme patlar!
	var was_fever: bool = bool(sim_res["was_fever"])
	var fever_activated: bool = false
	if was_fever:
		total_gained *= 2
		fever_moves_left = int(sim_state["fever_moves_left"])
		fever_charge = float(fever_moves_left) / 5.0
	elif lines_count > 0:
		var per_line: float = float(AnalyticsManager.ab_value("fever_charge", 0.15))
		fever_charge = minf(1.0, fever_charge + per_line * float(lines_count) + (per_line * 0.4 if streak_count >= 2 else 0.0))
		if fever_charge >= 1.0:
			fever_moves_left = 5
			fever_activated = true
	fever_changed.emit(fever_charge, fever_moves_left)

	var coins_gained: int = 0
	if lines_count > 0:
		# Çok sıkı oyun içi altın (13 Ara 2026): 1–2 satır 0, yalnızca 3+ satır (+1) ve özel rün (+1)
		coins_gained = (1 if lines_count >= 3 else 0) + special_runes_cleared

	# Ses, Kamera Sarsıntısı ve Yüzen Puanlar
	var anchor_center: Vector2 = _compute_piece_visual_center(placed_coords)
	if lines_count > 0:
		if not is_real_all_clear(lines_count, cleared_n, get_occupied_count()):
			if fever_activated:
				AudioManager.play_fever_activate()
			else:
				AudioManager.play_line_clear(maxi(lines_count, streak_count), lines_count)
		if ice_cracked_any:
			AudioManager.play_ice_crack()
		if lines_count >= 2 or streak_count >= 3:
			var shake_amt: float = 4.5 + float(lines_count) * 1.8
			JuicyEffectsManager.shake(shake_amt, 0.16)
			if lines_count >= 2 or get_occupied_count() == 0:
				JuicyEffectsManager.hit_stop(0.035)
		var center := Vector2.ZERO
		for row in full_rows:
			center += Vector2(board_origin.x + board_pixel_size.x * 0.5, get_cell_rect(row, 0).get_center().y)
		for col in full_cols:
			center += Vector2(get_cell_rect(0, col).get_center().x, board_origin.y + board_pixel_size.y * 0.5)
		_spawn_floating_text("+%d" % total_gained, center / float(lines_count), COLOR_GOLD_GLOW, 36, 0.14)
	else:
		AudioManager.play_place()
		_spawn_floating_text("+%d" % total_gained, anchor_center, COLOR_PARCHMENT, 21)

	if curse_spread_count > 0:
		AudioManager.play_bomb_explode()
		JuicyEffectsManager.shake(7.5, 0.24)

	_emit_combo_state()
	queue_redraw()

	var summary: Dictionary = {
		"placed": true,
		"score_gained": total_gained,
		"coins_gained": coins_gained,
		"lines_cleared": lines_count,
		"combo_count": lines_count,
		"combo_factor": combo_factor,
		"streak_count": streak_count,
		"streak_mult": streak_mult,
		"obstacles_broken": obstacles_broken,
		"special_runes_cleared": special_runes_cleared,
		"gems_collected": gems_collected,
		"gem_globals": gem_globals,
		"remaining_obstacles": get_remaining_obstacle_count(),
		"occupied_count": get_occupied_count(),
		"all_clear": is_real_all_clear(lines_count, cleared_n, get_occupied_count()),
		"board_center_global": get_board_center_global(),
		"curse_spread": curse_spread_count,
		"fever_active": fever_moves_left > 0,
		"fever_activated": fever_activated,
		"combo_paused": combo_paused,
		"combo_rescued": combo_rescued,
		"combo_lost": combo_lost,
		"anchor_global": get_global_transform() * anchor_center
	}
	board_resolved.emit(summary)
	return summary


## Sonsuz modlarda tur kombosu çarpanı (A/B: combo_curve = [artış, tavan]; tavan <= 0 ise tavansız).
## Puan tavansız büyür; altın ve lig puanı ödülleri GameState'te ayrıca tavanlı olduğu için ekonomi bozulmaz.
func _endless_streak_mult(p_streak_count: int) -> float:
	var curve: Array = AnalyticsManager.ab_value("combo_curve", [0.25, 0.0])
	var m: float = 1.0 + float(maxi(0, p_streak_count - 1)) * float(curve[0])
	return minf(float(curve[1]), m) if float(curve[1]) > 0.0 else m


func _combo_multiplier_for_lines(lines_count: int) -> float:
	if lines_count <= 0:
		return 0.0
	elif lines_count == 1:
		return 1.0
	elif lines_count == 2:
		return 2.0
	elif lines_count == 3:
		return 3.2
	return 5.0


## Tahtada şu an tüm tahtayı sıfırlayan (all_clear), 3+ satır (mega), 2 satır (multi) veya 1 satır (single) patlatan parçaları tarar.
func get_combo_finisher_shapes(shape_pool: Array[Dictionary]) -> Dictionary:
	var all_clear: Array[Dictionary] = []
	var mega: Array[Dictionary] = []
	var multi: Array[Dictionary] = []
	var single: Array[Dictionary] = []
	var cur_occ: int = get_occupied_count()
	for sh in shape_pool:
		var best_clr: int = 0
		var wipes_board: bool = false
		var w: int = int(sh["width"])
		var h: int = int(sh["height"])
		var piece_cells: int = (sh["cells"] as Array).size()
		for r in range(rows - h + 1):
			for c in range(cols - w + 1):
				var anchor := Vector2i(c, r)
				if not can_place_piece(sh, anchor):
					continue
				var sim: Dictionary = _simulate_completed_lines(sh, anchor)
				var s_rows: Array = sim["rows"]
				var s_cols: Array = sim["cols"]
				var cnt: int = s_rows.size() + s_cols.size()
				if cnt > 0:
					# Bu hamle tahtadaki TÜM blokları sıfırlıyor mu?
					var cleared_set: Dictionary = {}
					for rr in s_rows:
						for cc in range(cols):
							cleared_set[Vector2i(cc, int(rr))] = true
					for cc in s_cols:
						for rr in range(rows):
							cleared_set[Vector2i(int(cc), rr)] = true
					if cleared_set.size() >= cur_occ + piece_cells and cur_occ + piece_cells >= ALL_CLEAR_MIN_CELLS:
						wipes_board = true
				if cnt > best_clr:
					best_clr = cnt
				if wipes_board and best_clr >= 3:
					break
			if wipes_board and best_clr >= 3:
				break
		if wipes_board:
			all_clear.append(sh)
		if best_clr >= 3:
			mega.append(sh)
			multi.append(sh)
		elif best_clr == 2:
			multi.append(sh)
		elif best_clr == 1:
			single.append(sh)
	return {"all_clear": all_clear, "mega": mega, "multi": multi, "single": single}


func _spawn_dynamic_special_tile() -> void:
	_static_dirty = true
	# Kural ve RNG çağrıları ortak simülatörde (BoardSim.spawn_dynamic): tepsi planlayıcı da aynısını görür.
	var st: Dictionary = BoardSim.snapshot_from_board(self)
	var sp: Dictionary = BoardSim.spawn_dynamic(st, _rng)
	if sp.is_empty():
		return
	var pick: Vector2i = sp["pos"]
	var pal_id: String = str(PieceLibrary.PALETTE_ORDER[int(sp["pal_idx"])])
	var rune_id: int = int(sp["rune_id"])
	match str(sp["kind"]):
		"rune":
			cells[pick.y][pick.x] = {
				"active": true, "occupied": true, "obstacle": LevelGenerator.ObstacleType.NONE,
				"hp": 1, "max_hp": 1, "ice_layers": 0, "curse_timer": 0, "curse_max": 7,
				"skip_next_tick": false, "palette_id": pal_id, "rune_id": rune_id,
				"special_rune": true, "pop_t": 0.0, "flash_t": 1.0
			}
		"stone":
			cells[pick.y][pick.x] = {
				"active": true, "occupied": true, "obstacle": LevelGenerator.ObstacleType.CRACKED_STONE,
				"hp": int(sp["hp"]), "max_hp": 2, "ice_layers": 0, "curse_timer": 0, "curse_max": 7,
				"skip_next_tick": false, "palette_id": "relic_stone", "rune_id": 0,
				"special_rune": false, "pop_t": 0.0, "flash_t": 0.8
			}
		"ice":
			cells[pick.y][pick.x] = {
				"active": true, "occupied": true, "obstacle": LevelGenerator.ObstacleType.FROZEN_RELIC,
				"hp": 1, "max_hp": 1, "ice_layers": 2, "curse_timer": 0, "curse_max": 7,
				"skip_next_tick": false, "palette_id": pal_id, "rune_id": rune_id,
				"special_rune": false, "pop_t": 0.0, "flash_t": 0.8
			}
		_:
			cells[pick.y][pick.x] = {
				"active": true, "occupied": true, "obstacle": LevelGenerator.ObstacleType.CURSED_SEAL,
				"hp": 1, "max_hp": 1, "ice_layers": 0, "curse_timer": 7, "curse_max": 7,
				"skip_next_tick": true, "palette_id": "amethyst", "rune_id": rune_id,
				"special_rune": false, "pop_t": 0.0, "flash_t": 0.8
			}


## Bomba / Lanetli Mühür sayacı: skip_next_tick == true ise ilk turda azalmaz!
## Kural ve RNG çağrıları ortak simülatörde (BoardSim.tick_seals); burada sadece hücreler ve efektler.
func _tick_cursed_seals() -> int:
	_static_dirty = true
	var st: Dictionary = BoardSim.snapshot_from_board(self)
	var res: Dictionary = BoardSim.tick_seals(st, func() -> RandomNumberGenerator:
		return _rng
	)
	var curse: PackedInt32Array = st["curse"]
	var skip: PackedByteArray = st["skip"]
	for r in range(rows):
		for c in range(cols):
			var cell: Dictionary = cells[r][c]
			if bool(cell["occupied"]) and int(cell["obstacle"]) == LevelGenerator.ObstacleType.CURSED_SEAL:
				var idx: int = r * cols + c
				cell["curse_timer"] = curse[idx]
				cell["skip_next_tick"] = skip[idx] == 1
	var spread: Array = res["spread"]
	for target in spread:
		cells[target.y][target.x] = {
			"active": true, "occupied": true, "obstacle": LevelGenerator.ObstacleType.CRACKED_STONE,
			"hp": 1, "max_hp": 1, "ice_layers": 0, "curse_timer": 0, "curse_max": 7,
			"skip_next_tick": false, "palette_id": "relic_stone", "rune_id": 0,
			"special_rune": false, "pop_t": 0.0, "flash_t": 1.0
		}
		JuicyEffectsManager.burst_at(get_cell_global_center(target.y, target.x), Color("#C084FC"), 10)
	# Bomba 1 kez taş yaydıktan sonra sonsuz döngüye girmek yerine 1-HP çatlak taşa dönüşür
	for sp in res["expired"]:
		var cell: Dictionary = cells[sp.y][sp.x]
		cell["obstacle"] = LevelGenerator.ObstacleType.CRACKED_STONE
		cell["hp"] = 1
		cell["max_hp"] = 1
		cell["curse_timer"] = 0
		cell["palette_id"] = "relic_stone"
		cell["flash_t"] = 1.0
	for sp in res["danger"]:
		cells[sp.y][sp.x]["pop_t"] = 0.25
	var min_danger_tick: int = int(res["min_danger"])
	if min_danger_tick <= 3 and spread.is_empty():
		AudioManager.play_bomb_tick(min_danger_tick)
	return spread.size()


func _compute_piece_visual_center(coords: Array[Vector2i]) -> Vector2:
	if coords.is_empty():
		return size * 0.5
	var sum := Vector2.ZERO
	for p in coords:
		sum += get_cell_rect(p.y, p.x).get_center()
	return sum / float(coords.size())


func _spawn_floating_text(text_val: String, pos: Vector2, col: Color, font_sz: int, delay: float = 0.0) -> void:
	# Süresi dolmuş etiketleri temizle
	var alive: Array[Label] = []
	for prev in _active_floating_labels:
		if is_instance_valid(prev) and not prev.is_queued_for_deletion():
			alive.append(prev)
	_active_floating_labels = alive
	while _active_floating_labels.size() >= 2:
		var old: Label = _active_floating_labels.pop_front()
		old.hide()
		old.queue_free()

	var target_pos: Vector2 = pos - Vector2(130, 22)
	# Çakışma önleme: yakın konumda aktif uçan yazı varsa yukarı kaydır
	for _pass in range(6):
		var overlaps: bool = false
		for prev in _active_floating_labels:
			if absf(prev.position.y - target_pos.y) < 38.0 and absf(prev.position.x - target_pos.x) < 130.0:
				target_pos.y -= 40.0
				overlaps = true
				break
		if not overlaps:
			break
	target_pos.y = maxf(4.0, target_pos.y)

	var lbl := Label.new()
	lbl.text = ThemeManager.localize(text_val)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var fnt: Font = ThemeManager.font_display if ThemeManager.font_display != null else ThemeManager.font_body
	if fnt != null:
		lbl.add_theme_font_override("font", fnt)
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color("#06100C"))
	lbl.add_theme_constant_override("outline_size", 9)
	lbl.size = Vector2(260, 44)
	lbl.position = target_pos
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.z_index = 20
	add_child(lbl)
	_active_floating_labels.append(lbl)

	if is_inside_tree():
		var tw := lbl.create_tween()
		if delay > 0.0 and not JuicyEffectsManager.reduced_motion():
			lbl.hide()
			tw.tween_interval(delay)
			tw.tween_callback(lbl.show)
		tw.set_parallel(true)
		tw.chain()
		if not JuicyEffectsManager.reduced_motion():
			tw.tween_property(lbl, "position:y", lbl.position.y - 52.0, 0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(lbl, "modulate:a", 0.0, 0.72).set_delay(0.16)
		tw.chain().tween_callback(func() -> void:
			_active_floating_labels.erase(lbl)
			if is_instance_valid(lbl):
				lbl.queue_free()
		)


## --- Çizim iki katmanda (performans) ---
## Sabit katman (_static_layer, ebeveynin arkasında): çerçeve, boş hücreler ve
## hareketsiz taşlar. Sadece tahta durumu değişince yeniden çizilir (imza ile).
## Hareketli katman (bu düğümün _draw'ı): animasyonlu/parlayan taşlar, hayalet
## önizleme, satır parıltısı, auralar. Sürükleme sırasında sadece bu çizilir.
var _static_layer: Control = null
var _static_sig: int = 0
var _static_dirty: bool = true
var _sig_frame: int = 0
const SIG_CHECK_FRAMES: int = 15


func _ensure_static_layer() -> void:
	if _static_layer != null:
		return
	_static_layer = Control.new()
	_static_layer.name = "StaticBoardLayer"
	_static_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_static_layer.show_behind_parent = true
	_static_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_static_layer.draw.connect(_draw_static)
	add_child(_static_layer)
	move_child(_static_layer, 0)


## Bu hücre her karede değişebilir mi? (animasyon, nabız, önizleme)
func _is_dynamic_cell(r: int, c: int, cell: Dictionary) -> bool:
	if not bool(cell["active"]) or not bool(cell["occupied"]):
		return false
	if float(cell.get("pop_t", 1.0)) < 1.0 or float(cell.get("flash_t", 0.0)) > 0.0:
		return true
	if bool(cell.get("lightning", false)) or bool(cell.get("special_rune", false)):
		return true
	if int(cell.get("obstacle", 0)) == LevelGenerator.ObstacleType.CURSED_SEAL:
		return true
	if _curtain_row_cutoff >= 0 and r >= _curtain_row_cutoff:
		return true
	return ghost_clear_rows.has(r) or ghost_clear_cols.has(c)


## Sabit katmanın imzası: değişirse sabit katman yeniden çizilir.
func _compute_static_sig() -> int:
	var h: int = rows * 131 + cols * 7 + int(cell_size * 10.0) + int(board_origin.x) * 3 + int(board_origin.y) * 5
	h = h * 31 + hash(str(GameState.active_theme)) + (1 if ThemeManager.dark_mode else 0) * 17 + hash(ThemeManager.appearance_mode)
	h = h * 31 + (1 if ThemeManager.colorblind_mode else 0) + (2 if is_boss_board else 0) + PieceLibrary.block_style * 13
	for r in range(rows):
		if r >= cells.size():
			break
		var row_arr: Array = cells[r]
		for c in range(cols):
			var cell: Dictionary = row_arr[c]
			var v: int = (1 if bool(cell["active"]) else 0) | ((1 if bool(cell["occupied"]) else 0) << 1)
			if bool(cell["occupied"]):
				v |= (int(cell.get("obstacle", 0)) & 7) << 2
				v |= (int(cell.get("hp", 0)) & 15) << 5
				v |= (int(cell.get("ice_layers", 0)) & 15) << 9
				v |= (int(cell.get("rune_id", 0)) & 255) << 13
				v |= (1 if _is_dynamic_cell(r, c, cell) else 0) << 21
				v |= (1 if bool(cell.get("gem", false)) else 0) << 22
				v |= (1 if bool(cell.get("boss_tile", false)) else 0) << 23
				v ^= hash(str(cell.get("palette_id", ""))) & 0x7FFFFF
			h = (h * 1000003) ^ v
	return h


func _draw_static() -> void:
	if cells.is_empty() or _static_layer == null:
		return
	var canvas: Control = _static_layer
	var td: Dictionary = ThemeManager.get_theme_data()
	var c_frame_bg: Color = Color("#131931")
	var c_frame_border: Color = td["border_gold"]
	var c_empty_a: Color = Color("#293454")
	var c_empty_b: Color = Color("#273251")
	var c_stroke: Color = Color("#19213D")
	var c_void: Color = Color("#10142A")

	var outer_pad: float = 4.0
	var frame_rect := Rect2(
		board_origin - Vector2(outer_pad, outer_pad),
		board_pixel_size + Vector2(outer_pad * 2.0, outer_pad * 2.0)
	)
	var clay: bool = bool(td.get("clay", false))
	if clay:
		# Hamur tepsi: yuvarlak köşeli, altında kalın koyu taban
		var tray_r: Rect2 = frame_rect.grow(6.0)
		PieceLibrary._round_rect(canvas, Rect2(tray_r.position + Vector2(0, 6), tray_r.size), c_frame_bg.darkened(0.12), 22.0)
		PieceLibrary._round_rect(canvas, tray_r, c_frame_bg, 22.0)
		if is_boss_board:
			var boss_sb := StyleBoxFlat.new()
			boss_sb.draw_center = false
			boss_sb.border_color = Color(0.96, 0.72, 0.18, 0.90)
			boss_sb.set_border_width_all(3)
			boss_sb.set_corner_radius_all(22)
			boss_sb.anti_aliasing = true
			boss_sb.draw(canvas.get_canvas_item(), tray_r)
	else:
		canvas.draw_rect(frame_rect, c_frame_bg, true)
		if is_boss_board:
			canvas.draw_rect(frame_rect.grow(2.5), Color(0.96, 0.72, 0.18, 0.90), false, 3.0)
	# Hafif iç gölge + ince 3px kenarlık (kalın çerçeve ve köşe süsleri kaldırıldı)
	if not clay:
		canvas.draw_rect(Rect2(frame_rect.position + Vector2(2.0, 2.0), Vector2(frame_rect.size.x - 4.0, 5.0)), Color(0, 0, 0, 0.28), true)
		canvas.draw_rect(frame_rect, td["border_stone"].lerp(c_frame_border, 0.30), false, 3.0)

	for r in range(rows):
		for c in range(cols):
			var rect: Rect2 = get_cell_rect(r, c)
			var cell: Dictionary = cells[r][c]

			if not bool(cell["active"]):
				canvas.draw_rect(rect.grow(-1.0), c_void, true)
				continue

			var base_col: Color = c_empty_a if ((r + c) % 2 == 0) else c_empty_b
			if clay:
				# Yuvarlak cep: üstte ince gölge (içe basık görünüm)
				var crad: float = rect.size.x * 0.24
				PieceLibrary._round_rect(canvas, rect.grow(-1.0), c_stroke, crad)
				PieceLibrary._round_rect(canvas, Rect2(rect.position + Vector2(1.0, 3.0), rect.size - Vector2(2.0, 4.0)), base_col, crad)
			else:
				canvas.draw_rect(rect, base_col, true)
				canvas.draw_rect(rect, Color(c_stroke.r, c_stroke.g, c_stroke.b, 0.45), false, 1.0)

			if bool(cell["occupied"]) and not _is_dynamic_cell(r, c, cell):
				_draw_target = canvas
				_draw_occupied_cell(rect, cell, 0.0, false, "")
				_draw_target = self


## _draw_occupied_cell ve yardımcıları hangi tuvale çizsin (sabit katman ya da bu düğüm).
var _draw_target: CanvasItem = self


func _draw() -> void:
	if cells.is_empty():
		return

	var outer_pad: float = 4.0
	var frame_rect := Rect2(
		board_origin - Vector2(outer_pad, outer_pad),
		board_pixel_size + Vector2(outer_pad * 2.0, outer_pad * 2.0)
	)
	var gold_wave: float = 0.65 if JuicyEffectsManager.reduced_motion() else (0.5 + 0.5 * sin(_pulse_time * 7.5))

	# Sadece hareketli taşlar burada (diğerleri sabit katmanda)
	for r in range(rows):
		for c in range(cols):
			var cell: Dictionary = cells[r][c]
			if not _is_dynamic_cell(r, c, cell):
				continue
			var rect: Rect2 = get_cell_rect(r, c)
			var pop_t: float = float(cell.get("pop_t", 1.0))
			var tile_rect: Rect2 = rect
			# Tek temiz 0.12sn Hamur Squash & Stretch eğrisi
			if pop_t < 1.0:
				var sq: float = sin(pop_t * PI)
				var sx: float = 1.0 + sq * 0.16
				var sy: float = 1.0 - sq * 0.12
				var nsz := Vector2(tile_rect.size.x * sx, tile_rect.size.y * sy)
				tile_rect = Rect2(tile_rect.get_center() - nsz * 0.5, nsz)
			var in_clear_preview: bool = ghost_clear_rows.has(r) or ghost_clear_cols.has(c)
			if in_clear_preview:
				tile_rect = _scaled_rect(tile_rect, 1.0 + 0.055 * gold_wave)
			var glow_amt: float = (0.70 + 0.30 * gold_wave) if in_clear_preview else float(cell.get("flash_t", 0.0))
			var preview_pal: String = str(ghost_piece.get("palette_id", "")) if (in_clear_preview and ghost_active and ghost_valid and not ghost_piece.is_empty()) else ""
			if _curtain_row_cutoff >= 0 and r >= _curtain_row_cutoff:
				preview_pal = "relic_stone"
				glow_amt = 0.0
			_draw_occupied_cell(tile_rect, cell, glow_amt, in_clear_preview, preview_pal)
			# Sürpriz YILDIRIM Süper Bloğu çizimi
			if bool(cell.get("lightning", false)):
				var lc: Vector2 = tile_rect.get_center()
				var lr: float = tile_rect.size.x * 0.28
				var bolt := PackedVector2Array([
					lc + Vector2(lr * 0.15, -lr),
					lc + Vector2(-lr * 0.55, lr * 0.05),
					lc + Vector2(lr * 0.05, lr * 0.05),
					lc + Vector2(-lr * 0.15, lr),
					lc + Vector2(lr * 0.55, -lr * 0.05),
					lc + Vector2(-lr * 0.05, -lr * 0.05)
				])
				draw_circle(lc, lr * 1.15, Color(0.22, 0.74, 0.97, 0.28 + 0.18 * gold_wave))
				draw_colored_polygon(bolt, Color("#FEF08A"))

	# Hayalet Önizleme (%35 opaklıkta taşın kendi rengi + belirgin çerçeve + temizlenecek satır/sütun parıltısı)
	if ghost_active and ghost_valid and not ghost_piece.is_empty():
		var g_pal: String = str(ghost_piece.get("palette_id", "jade"))
		var g_pal_data: Dictionary = PieceLibrary.get_palette(g_pal)
		var g_hi: Color = g_pal_data["highlight"]
		var g_rune: int = int(ghost_piece.get("rune_id", 0))
		var g_spec: bool = bool(ghost_piece.get("special_rune", false))
		var will_clear: bool = (not ghost_clear_rows.is_empty() or not ghost_clear_cols.is_empty())
		var g_idx: int = 0
		for offset in ghost_piece["cells"]:
			var vp: Vector2i = offset
			var gr: int = ghost_anchor.y + vp.y
			var gc: int = ghost_anchor.x + vp.x
			if _in_bounds(gr, gc):
				var grect: Rect2 = get_cell_rect(gr, gc)
				# Tek katman tam %35 opaklıkta hayalet taş + belirgin hedef çerçevesi
				PieceLibrary.draw_relic_tile(self, grect, g_pal, g_rune, 0.35, 0.85 if will_clear else 0.20, g_spec and g_idx == 0)
				var frame_col: Color = Color(1.0, 0.90, 0.42, 0.92) if will_clear else Color(g_hi.r, g_hi.g, g_hi.b, 0.82)
				draw_rect(grect.grow(-1.0), frame_col, false, 2.5)
				if g_idx == int(ghost_piece.get("gem", -1)):
					PieceLibrary.draw_gem(self, grect.get_center(), grect.size.x * 0.30, 0.6)
			g_idx += 1
	elif not _ghost_invalid_cells.is_empty():
		# Sığmayan konumda çakışan/takılan kareler için ince kırmızımsı ipucu
		for icell in _ghost_invalid_cells:
			var irect: Rect2 = get_cell_rect(icell.y, icell.x)
			var is_blocked: bool = bool(cells[icell.y][icell.x]["occupied"])
			var fill_a: float = 0.28 if is_blocked else 0.12
			draw_rect(irect, Color(0.95, 0.32, 0.28, fill_a), true)
			draw_rect(irect.grow(-1.0), Color(0.98, 0.42, 0.36, 0.72 if is_blocked else 0.42), false, 2.0)

	for rr in ghost_clear_rows:
		_draw_line_preview_row(rr, gold_wave)
		RuneSweep.draw_mark(self, get_cell_rect(rr, 0).get_center(), cell_size * 0.17, gold_wave)
		RuneSweep.draw_mark(self, get_cell_rect(rr, cols - 1).get_center(), cell_size * 0.17, gold_wave)
	for cc in ghost_clear_cols:
		_draw_line_preview_col(cc, gold_wave)
		RuneSweep.draw_mark(self, get_cell_rect(0, cc).get_center(), cell_size * 0.17, gold_wave)
		RuneSweep.draw_mark(self, get_cell_rect(rows - 1, cc).get_center(), cell_size * 0.17, gold_wave)

	# FEVER / ATEŞ MODU veya Aktif Kombo Tahta Aurası
	if fever_moves_left > 0 and active_booster == "":
		var fa: float = 0.42 + 0.34 * gold_wave
		draw_rect(frame_rect.grow(6.0), Color(0.98, 0.62, 0.08, fa * 0.45), false, 10.0)
		draw_rect(frame_rect.grow(3.0), Color(0.99, 0.85, 0.28, fa), false, 4.0)
	elif streak_count >= 2 and active_booster == "":
		var aura_col: Color = Color("#34D399") if streak_count == 2 else (Color("#FDE047") if streak_count == 3 else Color("#F97316"))
		var aura_a: float = 0.24 + 0.26 * gold_wave
		draw_rect(frame_rect.grow(5.0), Color(aura_col.r, aura_col.g, aura_col.b, aura_a * 0.45), false, 8.0)
		draw_rect(frame_rect.grow(2.5), Color(aura_col.r, aura_col.g, aura_col.b, aura_a), false, 3.0)

	if active_booster != "":
		draw_rect(frame_rect.grow(3.0), Color(0.98, 0.35, 0.25, 0.45 + 0.45 * gold_wave), false, 3.0)
		if _booster_hover_cell.x >= 0:
			var rad: int = 0 if active_booster == "hammer" else 1
			for dr in range(-rad, rad + 1):
				for dc in range(-rad, rad + 1):
					var tr: int = _booster_hover_cell.y + dr
					var tc: int = _booster_hover_cell.x + dc
					if _in_bounds(tr, tc) and bool(cells[tr][tc]["active"]):
						var hrect: Rect2 = get_cell_rect(tr, tc)
						draw_rect(hrect, Color(0.98, 0.35, 0.20, 0.30 + 0.20 * gold_wave), true)
						draw_rect(hrect, COLOR_GOLD_GLOW, false, 2.5)
			# Parmak altındaki hedefi yukarıdan netleştiren parlak nişangah işareti
			var crect: Rect2 = get_cell_rect(_booster_hover_cell.y, _booster_hover_cell.x)
			var tip_y: float = maxf(board_origin.y + 4.0, crect.position.y - 6.0)
			var cx_t: float = crect.get_center().x
			var arrow_pts := PackedVector2Array([
				Vector2(cx_t, tip_y),
				Vector2(cx_t - 10.0, tip_y - 14.0),
				Vector2(cx_t + 10.0, tip_y - 14.0)
			])
			draw_colored_polygon(arrow_pts, Color("#FDE047"))

	# Öğretici: parçanın gideceği boşluk yavaşça parlar
	if not tutorial_cells.is_empty():
		var tw: float = 0.5 + 0.5 * sin(_pulse_time * 3.0)
		for tcell in tutorial_cells:
			if _in_bounds(tcell.y, tcell.x) and not bool(cells[tcell.y][tcell.x]["occupied"]):
				var trect: Rect2 = get_cell_rect(tcell.y, tcell.x)
				draw_rect(trect, Color(0.99, 0.85, 0.30, 0.18 + 0.22 * tw), true)
				draw_rect(trect, Color(0.99, 0.85, 0.30, 0.85), false, 3.0)


func _draw_occupied_cell(rect: Rect2, cell: Dictionary, glow_amt: float, in_preview: bool, preview_pal: String = "") -> void:
	var obs: int = int(cell["obstacle"])
	var pal_id: String = preview_pal if (preview_pal != "" and obs == LevelGenerator.ObstacleType.NONE) else str(cell["palette_id"])
	var rune_id: int = int(cell["rune_id"])
	var is_spec: bool = bool(cell.get("special_rune", false))

	match obs:
		LevelGenerator.ObstacleType.NONE:
			var spec_pulse: float = (0.4 + 0.5 * (0.5 + 0.5 * sin(_pulse_time * 5.0))) if is_spec else glow_amt
			PieceLibrary.draw_relic_tile(_draw_target, rect, pal_id, rune_id, 1.0, maxf(glow_amt, spec_pulse), is_spec)
			if bool(cell.get("boss_tile", false)) and not is_spec:
				_draw_target.draw_rect(rect.grow(-3.0), Color(0.98, 0.80, 0.28, 0.72), false, 2.0)
			if bool(cell.get("gem", false)):
				PieceLibrary.draw_gem(_draw_target, rect.get_center() - Vector2(0, rect.size.y * 0.03), rect.size.x * 0.30, 1.0, glow_amt)
		LevelGenerator.ObstacleType.CRACKED_STONE:
			_draw_cracked_stone(rect, int(cell["hp"]), glow_amt)
		LevelGenerator.ObstacleType.FROZEN_RELIC:
			PieceLibrary.draw_relic_tile(_draw_target, rect, pal_id, rune_id, 1.0, glow_amt)
			_draw_frozen_overlay(rect, int(cell["ice_layers"]), glow_amt, in_preview)
		LevelGenerator.ObstacleType.CURSED_SEAL:
			_draw_cursed_seal(rect, int(cell["curse_timer"]), glow_amt)


func _draw_cracked_stone(rect: Rect2, hp: int, glow_amt: float) -> void:
	var stone_dark := Color("#38332C")
	var stone_mid := Color("#5C5346") if hp >= 2 else Color("#4F463B")
	var stone_hi := Color("#9E907A")
	_draw_target.draw_rect(rect, stone_dark, true)
	_draw_target.draw_rect(Rect2(rect.position + Vector2(2, 2), rect.size - Vector2(4, 6)), stone_mid, true)
	_draw_target.draw_rect(rect.grow(-1.0), stone_hi.lerp(COLOR_GOLD_GLOW, glow_amt), false, 2.0)

	var c: Vector2 = rect.get_center()
	var s: float = rect.size.x * 0.36
	var crack_col: Color = Color("#1B1714") if hp >= 2 else Color("#F59E0B")
	var crack_w: float = 2.0 if hp >= 2 else 2.6

	_draw_target.draw_line(c + Vector2(-s * 0.8, -s * 0.7), c + Vector2(-s * 0.1, -s * 0.05), crack_col, crack_w, true)
	_draw_target.draw_line(c + Vector2(-s * 0.1, -s * 0.05), c + Vector2(s * 0.75, s * 0.65), crack_col, crack_w, true)
	if hp == 1:
		_draw_target.draw_line(c + Vector2(s * 0.65, -s * 0.75), c + Vector2(-s * 0.1, -s * 0.05), Color("#FDE68A"), 2.0, true)
		_draw_target.draw_line(c + Vector2(-s * 0.1, -s * 0.05), c + Vector2(-s * 0.65, s * 0.8), Color("#F59E0B"), 2.0, true)
	else:
		_draw_target.draw_rect(Rect2(c + Vector2(-7, -5), Vector2(4, 10)), COLOR_PARCHMENT, true)
		_draw_target.draw_rect(Rect2(c + Vector2(3, -5), Vector2(4, 10)), COLOR_PARCHMENT, true)


func _draw_frozen_overlay(rect: Rect2, ice_layers: int, glow_amt: float, in_preview: bool) -> void:
	var ice_fill := Color(0.58, 0.88, 1.0, 0.60 if ice_layers >= 2 else 0.44)
	if in_preview and ice_layers > 1:
		ice_fill = Color(0.92, 0.98, 1.0, 0.76)
	var ice_border: Color = COLOR_ICE_PREVIEW if (in_preview and ice_layers > 1) else Color(0.86, 0.96, 1.0, 0.95).lerp(COLOR_GOLD_GLOW, glow_amt * 0.5)
	_draw_target.draw_rect(rect.grow(-1.0), ice_fill, true)
	_draw_target.draw_rect(rect.grow(-1.5), ice_border, false, 2.8)

	var p0: Vector2 = rect.position
	var sz: float = rect.size.x
	_draw_target.draw_line(p0 + Vector2(sz * 0.16, sz * 0.34), p0 + Vector2(sz * 0.36, sz * 0.14), Color(1, 1, 1, 0.82), 2.2, true)
	# Çatlamış buz (can 1) iken çatlak çizgisi göster
	if ice_layers == 1:
		var c: Vector2 = rect.get_center()
		_draw_target.draw_line(c + Vector2(-sz * 0.25, -sz * 0.20), c + Vector2(sz * 0.26, sz * 0.22), Color(1, 1, 1, 0.88), 2.0, true)
		_draw_target.draw_line(c + Vector2(sz * 0.15, -sz * 0.25), c + Vector2(-sz * 0.18, sz * 0.24), Color(1, 1, 1, 0.72), 1.6, true)

	# Kalan buz canı (*2 / 1)
	var font: Font = ThemeDB.fallback_font
	if font != null and ice_layers >= 1:
		var lbl_txt: String = "*2" if ice_layers >= 2 else "1"
		var fsize: int = maxi(15, int(sz * 0.34))
		_draw_target.draw_string(
			font,
			Vector2(rect.position.x, rect.get_center().y + float(fsize) * 0.35),
			lbl_txt,
			HORIZONTAL_ALIGNMENT_CENTER,
			sz,
			fsize,
			Color("#FFFFFF")
		)


func _draw_cursed_seal(rect: Rect2, timer_val: int, glow_amt: float) -> void:
	var is_danger: bool = (timer_val <= 3)
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * (9.5 if is_danger else 4.0))
	var draw_r: Rect2 = _scaled_rect(rect, 1.0 + 0.04 * pulse) if is_danger else rect
	var bg := Color("#3B1018") if is_danger else Color("#23112E")
	var rim := Color("#EF4444").lerp(Color("#FCA5A5"), pulse * 0.5) if is_danger else Color("#A855F7")
	rim = rim.lerp(COLOR_GOLD_GLOW, glow_amt * 0.6)

	draw_rect(draw_r, Color("#120818"), true)
	draw_rect(draw_r.grow(-2.0), bg, true)
	draw_rect(draw_r.grow(-1.5), rim, false, 2.6)

	var c: Vector2 = draw_r.get_center()
	var ring_r: float = draw_r.size.x * (0.31 + 0.03 * pulse)
	draw_arc(c, ring_r, 0.0, TAU, 20, rim * Color(1, 1, 1, 0.85), 2.0, true)

	var font: Font = ThemeDB.fallback_font
	if font != null:
		var fsize: int = maxi(16, int(draw_r.size.x * 0.40))
		var num_str: String = str(maxi(0, timer_val))
		var num_col: Color = Color("#FECACA") if is_danger else COLOR_GOLD_GLOW
		draw_string(
			font,
			Vector2(draw_r.position.x, c.y + float(fsize) * 0.34),
			num_str,
			HORIZONTAL_ALIGNMENT_CENTER,
			draw_r.size.x,
			fsize,
			num_col
		)


func _draw_line_preview_row(r: int, wave: float) -> void:
	for c in range(cols):
		var cell: Dictionary = cells[r][c]
		if not bool(cell["active"]):
			continue
		var rect: Rect2 = get_cell_rect(r, c)
		var is_thick_ice: bool = bool(cell["occupied"]) and int(cell["obstacle"]) == LevelGenerator.ObstacleType.FROZEN_RELIC and int(cell["ice_layers"]) > 1
		if is_thick_ice:
			draw_rect(rect, Color(0.88, 0.97, 1.0, 0.30 + 0.18 * wave), true)
			draw_rect(rect.grow(1.0), COLOR_ICE_PREVIEW, false, 2.4)
		else:
			draw_rect(rect, Color(0.96, 0.62, 0.04, 0.20 + 0.14 * wave), true)
			draw_rect(rect.grow(1.0), Color(0.99, 0.90, 0.54, 0.72 + 0.25 * wave), false, 2.2)


func _draw_line_preview_col(c: int, wave: float) -> void:
	for r in range(rows):
		var cell: Dictionary = cells[r][c]
		if not bool(cell["active"]):
			continue
		var rect: Rect2 = get_cell_rect(r, c)
		var is_thick_ice: bool = bool(cell["occupied"]) and int(cell["obstacle"]) == LevelGenerator.ObstacleType.FROZEN_RELIC and int(cell["ice_layers"]) > 1
		if is_thick_ice:
			draw_rect(rect, Color(0.88, 0.97, 1.0, 0.30 + 0.18 * wave), true)
			draw_rect(rect.grow(1.0), COLOR_ICE_PREVIEW, false, 2.4)
		else:
			draw_rect(rect, Color(0.96, 0.62, 0.04, 0.20 + 0.14 * wave), true)
			draw_rect(rect.grow(1.0), Color(0.99, 0.90, 0.54, 0.72 + 0.25 * wave), false, 2.2)


func _scaled_rect(rect: Rect2, scale_f: float) -> Rect2:
	var new_sz: Vector2 = rect.size * scale_f
	return Rect2(rect.get_center() - new_sz * 0.5, new_sz)


func play_game_over_curtain() -> void:
	if DisplayServer.get_name() == "headless" or JuicyEffectsManager.reduced_motion():
		return
	if _curtain_tween != null and _curtain_tween.is_valid():
		_curtain_tween.kill()
	_curtain_row_cutoff = rows
	_curtain_tween = create_tween()
	for step_i in range(rows):
		var target_row: int = rows - 1 - step_i
		_curtain_tween.tween_callback(func() -> void:
			_curtain_row_cutoff = target_row
			_static_dirty = true
			queue_redraw()
		)
		_curtain_tween.tween_interval(0.048)


func reset_game_over_curtain() -> void:
	if _curtain_tween != null and _curtain_tween.is_valid():
		_curtain_tween.kill()
	_curtain_tween = null
	if _curtain_row_cutoff >= 0:
		_curtain_row_cutoff = -1
		_static_dirty = true
		queue_redraw()


## 3'lü tur bitti (tepsi boşaldı). Tur içinde hiç temizleme yoksa kombo duraklar ya da biter.
func end_round() -> void:
	if streak_count > 0 and not round_had_clear:
		if streak_count >= COMBO_PAUSE_MIN and not combo_rescue_used and not combo_paused:
			combo_paused = true
		else:
			streak_count = 0
			combo_paused = false
			combo_rescue_used = false
	round_had_clear = false
	round_moves = 0
	_emit_combo_state()
