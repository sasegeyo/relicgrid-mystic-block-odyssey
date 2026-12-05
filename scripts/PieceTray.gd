class_name PieceTray
extends Control
const BoardSim := preload("res://scripts/BoardSim.gd")
## 3 parçalı alt tepsi: Dinamik Zorluk Eğrisi (300 -> 6000),
## dokunmatiğe özel lift ofseti, en yakın yuva seçimi, %40 sığmayan parça opaklığı,
## Döndür güçlendiricisi simetri koruması ve Kayıt/Yükleme.

signal piece_placed_from_tray(summary: Dictionary)
signal turn_finished(summary: Dictionary, tray_emptied: bool)
signal no_moves_remaining
signal piece_rotated
signal symmetric_rotate_rejected

const SLOT_COUNT: int = 3
## Block Blast gibi: parça parmakla birebir (1:1) hareket eder, parmağın biraz üstünde durur.
const DRAG_SENSITIVITY: float = 1.0
## Parçanın alt kenarı ile parmak arasındaki boşluk (hücre cinsinden).
const LIFT_GAP_CELLS: float = 0.9

@export var lift_only_on_touch: bool = true

var grid_board: GridBoard = null
var slots: Array = [{}, {}, {}]
var special_mode: bool = false
var current_score_hint: int = 0
var current_moves_hint: int = 0
var rotate_mode_active: bool = false
## Rekor Bölgesi: oyuncuya ekranda duyurulur; büyük parçalar açılır ve sığma yardımı kalkar.
var record_zone: bool = false
## Aktif kombo zinciri boyunca kurtarıcı (satır temizleyen) parça en fazla 1 kez verilir.
var _combo_rescue_piece_given: bool = false
## Son tepsi planlamasının çözülebilirlik sonucu ve yerleştirme sırası (ortak BoardSim ile hesaplanır).
var last_plan_solvable: bool = true
var last_plan_moves: Array = []

var _rng := RandomNumberGenerator.new()
var _block_spawner: BlockSpawner = null
var _max_shape_tier: int = 2
var _interaction_locked: bool = false

var _dragging_slot: int = -1
var _is_touch_drag: bool = false
var _drag_pointer_global: Vector2 = Vector2.ZERO
var _grab_pointer_start: Vector2 = Vector2.ZERO
var _drag_scale: float = 1.0
var _drag_lift_t: float = 0.0
var _drag_tween: Tween = null
var _slot_spawn_scales: Array[float] = [1.0, 1.0, 1.0]
var _return_anim_slot: int = -1
var _return_anim_pos: Vector2 = Vector2.ZERO
var _return_anim_t: float = 1.0
var _pulse_acc: float = 0.0
var _slot_fits: Array[bool] = [true, true, true]
var _sim_row_empty := PackedInt32Array()
var _sim_col_empty := PackedInt32Array()
var _sim_pr := PackedInt32Array()
var _sim_pc := PackedInt32Array()


func _ready() -> void:
	resized.connect(queue_redraw)
	ThemeManager.theme_changed.connect(_on_theme_changed)


func _on_theme_changed(_tid: String) -> void:
	queue_redraw()


func _process(delta: float) -> void:
	_pulse_acc += delta
	var dirty: bool = (_dragging_slot >= 0) or rotate_mode_active
	for i in range(SLOT_COUNT):
		if _slot_spawn_scales[i] < 1.0:
			_slot_spawn_scales[i] = minf(1.0, _slot_spawn_scales[i] + delta * 45.0)
			dirty = true

	if _dragging_slot >= 0 and _drag_scale < 1.0:
		_drag_scale = 1.0
		dirty = true

	if _return_anim_slot >= 0:
		_return_anim_t = minf(1.0, _return_anim_t + delta * 38.0)
		dirty = true
		if _return_anim_t >= 1.0:
			_return_anim_slot = -1

	if dirty:
		queue_redraw()


func setup_tray(board: GridBoard, seed_val: int, max_tier: int, is_special: bool = false, skip_refill: bool = false) -> void:
	grid_board = board
	_rng.seed = seed_val
	_block_spawner = BlockSpawner.new(seed_val)
	_max_shape_tier = clampi(max_tier, 0, 2)
	special_mode = is_special
	current_score_hint = 0
	current_moves_hint = 0
	rotate_mode_active = false
	record_zone = false
	_combo_rescue_piece_given = false
	_dragging_slot = -1
	_return_anim_slot = -1
	_interaction_locked = false
	slots = [{}, {}, {}]
	if not skip_refill:
		refill_tray()


func export_rng_state() -> Dictionary:
	var sp: Dictionary = _block_spawner.export_rng_state() if _block_spawner != null else {}
	return {
		"tray_seed": str(_rng.seed),
		"tray_state": str(_rng.state),
		"spawner_seed": str(sp.get("seed", "")),
		"spawner_state": str(sp.get("state", ""))
	}


func import_rng_state(d: Dictionary) -> void:
	if d.has("tray_seed") and str(d["tray_seed"]) != "":
		_rng.seed = str(d["tray_seed"]).to_int()
	if d.has("tray_state") and str(d["tray_state"]) != "":
		_rng.state = str(d["tray_state"]).to_int()
	if _block_spawner == null:
		_block_spawner = BlockSpawner.new()
	if d.has("spawner_seed") or d.has("spawner_state"):
		_block_spawner.import_rng_state({
			"seed": str(d.get("spawner_seed", "")),
			"state": str(d.get("spawner_state", ""))
		})


func set_rotate_targeting(active: bool) -> void:
	rotate_mode_active = active
	if active and _dragging_slot >= 0:
		_dragging_slot = -1
		if grid_board != null:
			grid_board.clear_ghost_preview()
	queue_redraw()


func set_interaction_locked(locked: bool) -> void:
	_interaction_locked = locked
	if locked and _dragging_slot >= 0:
		_dragging_slot = -1
		if grid_board != null:
			grid_board.clear_ghost_preview()
		queue_redraw()


func get_active_pieces() -> Array:
	var list: Array = []
	for s in slots:
		if typeof(s) == TYPE_DICTIONARY and not s.is_empty():
			list.append(s)
	return list


func is_tray_empty() -> bool:
	return get_active_pieces().is_empty()


func use_refresh_booster() -> void:
	AudioManager.play_booster()
	refill_tray()


## DDA (300 -> 6000) + Adil Parça Üreteci
## guarantee_fit: true ise (ör. Revive sonrası) tahta ne kadar dolu olursa olsun
## en az bir parçanın sığması garanti edilir.
func refill_tray(guarantee_fit: bool = false) -> void:
	var all_shapes: Array[Dictionary] = PieceLibrary.get_all_shapes()
	var is_block_blast: bool = (grid_board != null and grid_board.scoring_mode == LevelGenerator.MODE_NORMAL_ENDLESS)
	var tier_filtered: Array[Dictionary] = []
	var tier_cap: int = 2 if record_zone else _max_shape_tier
	for sh in all_shapes:
		if int(sh["tier"]) <= tier_cap:
			if is_block_blast and AWKWARD_ENDLESS_SHAPES.has(str(sh["id"])):
				continue
			tier_filtered.append(sh)
	if tier_filtered.is_empty():
		tier_filtered = all_shapes

	var dda_t: float = clampf((float(current_score_hint) - 300.0) / 5700.0, 0.0, 1.0)
	var ice_chance: float = lerpf(0.12, 0.26, dda_t)
	var bomb_chance: float = lerpf(0.05, 0.13, dda_t)
	var bomb_counter: int = int(round(lerpf(9.0, 7.0, dda_t)))
	var max_bombs: int = 1 if dda_t < 0.55 else 2

	var occupancy: float = 0.0
	var current_bombs: int = 0
	var planned: Array = []
	if grid_board != null:
		occupancy = grid_board.get_occupancy_ratio()
		current_bombs = grid_board.get_bomb_count()
		# Kombo kurtarıcı sınırı sadece usta oyunda (200 hamleden sonra): zayıf oyuncu etkilenmesin.
		var in_combo_chain: bool = (grid_board.streak_count >= 1 or grid_board.combo_paused) and current_moves_hint >= int(RAMP_START_MOVES)
		if not in_combo_chain:
			_combo_rescue_piece_given = false
		# 8x8 Normal Sonsuz modda özel BlockSpawner (6-permütasyon lookahead + >65% kurtarma + >70% filtre)
		if is_block_blast and grid_board.rows == 8 and grid_board.cols == 8:
			if _block_spawner == null:
				_block_spawner = BlockSpawner.new(_rng.randi())
			var b8: Array[Array] = []
			b8.resize(8)
			for rr in range(8):
				var row_a: Array = []
				row_a.resize(8)
				for cc in range(8):
					row_a[cc] = 1 if bool(grid_board.cells[rr][cc]["occupied"]) else 0
				b8[rr] = row_a
			_block_spawner.difficulty = difficulty_for_moves(current_moves_hint)
			_block_spawner.late_pressure = late_pressure_for_moves(current_moves_hint)
			var allow_rescue_boost: bool = (not in_combo_chain) or (not _combo_rescue_piece_given)
			var trio: Array[BlockSpawner.BlockShape] = _block_spawner.generate_trio(b8, allow_rescue_boost)
			if in_combo_chain and _block_spawner.last_trio_used_rescue:
				_combo_rescue_piece_given = true
			for bs: BlockSpawner.BlockShape in trio:
				var sh_dict: Dictionary = PieceLibrary.get_shape_by_id(bs.id)
				if not sh_dict.is_empty():
					planned.append(sh_dict)
		else:
			planned = _plan_tray(tier_filtered, guarantee_fit or not record_zone)

	for i in range(SLOT_COUNT):
		var chosen_shape: Dictionary
		if i < planned.size():
			chosen_shape = planned[i]
		else:
			chosen_shape = _pick_weighted_shape(tier_filtered, occupancy, dda_t)

		var specs: Dictionary = {}
		if special_mode:
			var roll_spec: float = _rng.randf()
			if current_bombs < max_bombs and roll_spec < bomb_chance:
				specs = {"type": "bomb", "value": bomb_counter}
				current_bombs += 1
			elif roll_spec < bomb_chance + ice_chance:
				specs = {"type": "ice", "value": 2}
		# Sürpriz YILDIRIM Süper Bloğu: Her ~3 tepside bir 1 parçaya düşer (+ çapraz patlatma!)
		if specs.is_empty() and i == 1 and _rng.randf() < 0.15:
			specs = {"type": "lightning"}

		var make_special: bool = special_mode and specs.is_empty() and (_rng.randf() < 0.28)
		slots[i] = PieceLibrary.create_piece_instance(chosen_shape, _rng, make_special, specs)
		_slot_spawn_scales[i] = 0.90

	if grid_board != null:
		var snap_final: Dictionary = _board_snapshot()
		var ev_final: Dictionary = _sim_eval_tray(snap_final, slots)
		if last_plan_solvable and not bool(ev_final["solvable"]):
			# Sonradan eklenen buz/özel özellik çözülebilirliği bozduysa temizle
			for i in range(SLOT_COUNT):
				var sp: Dictionary = slots[i].get("specs", {})
				if str(sp.get("type", "")) == "ice":
					slots[i]["specs"] = {}
			ev_final = _sim_eval_tray(snap_final, slots)
		last_plan_solvable = bool(ev_final["solvable"])
		last_plan_moves = ev_final["moves"]
		if is_block_blast and grid_board.rows == 8 and grid_board.cols == 8 and not last_plan_solvable:
			AnalyticsManager.log_event("unsolvable_tray", {
				"mode": str(grid_board.scoring_mode),
				"placed": int(ev_final["placed"]),
				"occupancy": snappedf(occupancy, 0.01),
			})

	queue_redraw()
	check_moves_still_possible()


func _pick_weighted_shape(pool: Array[Dictionary], occupancy: float, _dda_t: float) -> Dictionary:
	var total_weight: int = 0
	var weights: Array[int] = []
	for sh in pool:
		var sid: String = str(sh.get("id", ""))
		var cells_n: int = (sh.get("cells", []) as Array).size()
		var w: float = float(maxi(1, int(sh.get("weight", 5))))
		# Büyük, tok, tek hamlede çok satır/alan patlatan bloklara dev öncelik (3x3, 2x3, 3x2, 1x5, 1x4, Büyük-L)
		if sid == "sq_3x3":
			w *= 5.5
		elif sid in ["rect_2x3", "rect_3x2", "penta_h", "penta_v", "quad_h", "quad_v", "big_l_bl", "big_l_br", "big_l_tl", "big_l_tr"]:
			w *= 3.8
		elif sid in ["trio_h", "trio_v", "sq_2x2"]:
			w *= 1.8
		elif cells_n <= 2 and occupancy < 0.72:
			# 1x1 / 1x2 kırıntıları azalt ki tahta büyük tok bloklarla şov yaparak temizlensin
			w *= 0.22
		var wi: int = maxi(1, int(round(w)))
		weights.append(wi)
		total_weight += wi

	var roll: int = _rng.randi_range(1, maxi(1, total_weight))
	var acc: int = 0
	for idx in range(pool.size()):
		acc += weights[idx]
		if roll <= acc:
			return pool[idx]
	return pool[0]


# --- KAYIT / YÜKLEME ---

func export_tray_slots() -> Array:
	var out: Array = []
	for i in range(SLOT_COUNT):
		var s: Dictionary = slots[i]
		if s.is_empty():
			continue
		var cell_pairs: Array = []
		for p in s["cells"]:
			var vp: Vector2i = p
			cell_pairs.append([vp.x, vp.y])
		out.append({
			"slot_index": i,
			"shape_id": str(s.get("id", "mono_1")),
			"cells": cell_pairs,
			"color": str(s.get("palette_id", "jade")),
			"rune_id": int(s.get("rune_id", 0)),
			"special_rune": bool(s.get("special_rune", false)),
			"specs": s.get("specs", {})
		})
	return out


func import_tray_slots(saved_slots: Array) -> void:
	slots = [{}, {}, {}]
	for item_var in saved_slots:
		if typeof(item_var) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = item_var
		var idx: int = int(item.get("slot_index", -1))
		if idx < 0 or idx >= SLOT_COUNT:
			continue
		var cells_arr: Array[Vector2i] = []
		var raw_cells: Variant = item.get("cells", [])
		if typeof(raw_cells) == TYPE_ARRAY:
			for pair in raw_cells:
				if typeof(pair) == TYPE_ARRAY and pair.size() >= 2:
					cells_arr.append(Vector2i(int(pair[0]), int(pair[1])))
		if cells_arr.is_empty():
			cells_arr.append(Vector2i(0, 0))
		var norm: Array[Vector2i] = PieceLibrary.normalize_cells(cells_arr)
		var b: Vector2i = PieceLibrary.compute_bounds(norm)
		slots[idx] = {
			"id": str(item.get("shape_id", "mono_1")),
			"tier": 0,
			"cells": norm,
			"width": b.x,
			"height": b.y,
			"palette_id": str(item.get("color", "jade")),
			"rune_id": int(item.get("rune_id", 0)),
			"special_rune": bool(item.get("special_rune", false)),
			"specs": item.get("specs", {}) if typeof(item.get("specs", {})) == TYPE_DICTIONARY else {}
		}
		_slot_spawn_scales[idx] = 1.0
	queue_redraw()


# --- SÜRÜKLE-BIRAK & EN YAKIN YUVA SEÇİMİ ---

func _get_slot_rect(slot_idx: int) -> Rect2:
	var pad_x: float = 12.0
	var gap_x: float = 12.0
	var slot_w: float = (size.x - pad_x * 2.0 - gap_x * float(SLOT_COUNT - 1)) / float(SLOT_COUNT)
	var slot_h: float = maxf(72.0, size.y - 12.0)
	var x: float = pad_x + float(slot_idx) * (slot_w + gap_x)
	return Rect2(Vector2(x, 6.0), Vector2(slot_w, slot_h))


func _find_closest_hit_slot(local_pos: Vector2) -> int:
	var best_idx: int = -1
	var best_dist: float = INF
	for i in range(SLOT_COUNT):
		if slots[i].is_empty():
			continue
		var r: Rect2 = _get_slot_rect(i).grow(10.0)
		if r.has_point(local_pos):
			var d: float = local_pos.distance_squared_to(r.get_center())
			if d < best_dist:
				best_dist = d
				best_idx = i
	return best_idx


func _get_active_lift_offset() -> Vector2:
	var cell_sz: float = grid_board.cell_size if (grid_board != null and grid_board.cell_size > 10.0) else 64.0
	var gap: float = grid_board.cell_gap if grid_board != null else 2.0
	if lift_only_on_touch and not _is_touch_drag and not OS.has_feature("mobile"):
		return Vector2.ZERO
	# Parça parmağın üstünde durur: alt kenarı parmaktan LIFT_GAP_CELLS hücre yukarıda,
	# böylece parmak parçayı ve altındaki boşluğu kapatmaz. Uzun parça daha yukarı kalkar.
	var piece_h: float = cell_sz
	if _dragging_slot >= 0 and not slots[_dragging_slot].is_empty():
		piece_h = float(slots[_dragging_slot]["height"]) * (cell_sz + gap) - gap
	var lift_gap: float = float(AnalyticsManager.ab_value("lift_gap", LIFT_GAP_CELLS))  # A/B testi
	return Vector2(0.0, -(piece_h * 0.5 + cell_sz * lift_gap)) * _drag_lift_t


## Sürüklenen parçanın ekrandaki merkezi: parmak hareketi DRAG_SENSITIVITY ile büyütülür.
func _get_drag_visual_global() -> Vector2:
	return _grab_pointer_start + (_drag_pointer_global - _grab_pointer_start) * DRAG_SENSITIVITY + _get_active_lift_offset()


## Öğretici: tepsiye ortaya tek, belirli bir parça koyar.
func set_scripted_piece(shape_id: String) -> void:
	slots = [{}, {}, {}]
	var shape: Dictionary = PieceLibrary.get_shape_by_id(shape_id)
	if not shape.is_empty():
		slots[1] = PieceLibrary.create_piece_instance(shape, _rng)
		_slot_spawn_scales[1] = 0.15
	queue_redraw()


func get_slot_center_global(slot_idx: int) -> Vector2:
	return get_global_transform() * _get_slot_rect(slot_idx).get_center()


func _gui_input(event: InputEvent) -> void:
	if _interaction_locked or _dragging_slot >= 0:
		return
	if grid_board != null and grid_board.active_booster != "":
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if rotate_mode_active:
				_try_rotate_at(mb.position)
			else:
				_try_begin_drag(mb.position, get_global_transform() * mb.position, false)
			accept_event()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			if rotate_mode_active:
				_try_rotate_at(st.position)
			else:
				_try_begin_drag(st.position, get_global_transform() * st.position, true)
			accept_event()


func _try_rotate_at(local_pos: Vector2) -> void:
	var idx: int = _find_closest_hit_slot(local_pos)
	if idx < 0:
		return
	var piece: Dictionary = slots[idx]
	var cells_arr: Array[Vector2i] = []
	for p in piece["cells"]:
		cells_arr.append(p as Vector2i)

	if PieceLibrary.is_rotationally_symmetric(cells_arr):
		AudioManager.play_invalid()
		symmetric_rotate_rejected.emit()
		return

	var rot: Array[Vector2i] = PieceLibrary.rotate_cells_90(cells_arr)
	var b: Vector2i = PieceLibrary.compute_bounds(rot)
	piece["cells"] = rot
	piece["width"] = b.x
	piece["height"] = b.y
	rotate_mode_active = false
	_slot_spawn_scales[idx] = 0.72
	AudioManager.play_booster()
	queue_redraw()
	piece_rotated.emit()


func _input(event: InputEvent) -> void:
	if _dragging_slot < 0:
		return

	# _input olayları ekran (viewport) koordinatındadır; kamera/sarsıntı dönüşümünü
	# geri alarak _gui_input ve get_global_transform ile aynı uzaya çeviriyoruz.
	var to_canvas: Transform2D = get_viewport().get_canvas_transform().affine_inverse()

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		_update_drag(to_canvas * mm.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		_is_touch_drag = true
		_update_drag(to_canvas * sd.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_finish_drag(to_canvas * mb.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if not st.pressed:
			_finish_drag(to_canvas * st.position)
			get_viewport().set_input_as_handled()


func _try_begin_drag(local_pos: Vector2, global_pos: Vector2, is_touch: bool) -> void:
	var idx: int = _find_closest_hit_slot(local_pos)
	if idx < 0:
		return
	_dragging_slot = idx
	_is_touch_drag = is_touch
	_return_anim_slot = -1
	_drag_pointer_global = global_pos
	_grab_pointer_start = global_pos
	# Sıfır gecikmeli anlık kavrama
	_drag_scale = 1.0
	_drag_lift_t = 1.0
	if _drag_tween != null and _drag_tween.is_valid():
		_drag_tween.kill()
	AudioManager.play_pickup()
	_update_drag(global_pos)
	queue_redraw()


func _update_drag(global_pointer: Vector2) -> void:
	_drag_pointer_global = global_pointer
	if grid_board != null and _dragging_slot >= 0:
		var piece: Dictionary = slots[_dragging_slot]
		grid_board.update_hover_preview(piece, _get_drag_visual_global())
	queue_redraw()


func _finish_drag(global_pointer: Vector2) -> void:
	if _dragging_slot < 0:
		return
	_drag_pointer_global = global_pointer
	var slot_idx: int = _dragging_slot
	var piece: Dictionary = slots[slot_idx]
	var visual: Vector2 = _get_drag_visual_global()
	_dragging_slot = -1

	var placed_ok: bool = false
	var summary: Dictionary = {}

	if grid_board != null and not piece.is_empty():
		var hover: Dictionary = grid_board.update_hover_preview(piece, visual)
		grid_board.clear_ghost_preview()
		if bool(hover.get("valid", false)):
			var anchor: Vector2i = hover["anchor"]
			summary = grid_board.place_piece(piece, anchor)
			placed_ok = bool(summary.get("placed", false))

	if placed_ok:
		slots[slot_idx] = {}
		queue_redraw()
		var tray_emptied: bool = is_tray_empty()
		piece_placed_from_tray.emit(summary)

		if not _interaction_locked:
			if tray_emptied:
				# 3'lü tur bitti: kombo kuralı (tur içinde temizleme yoksa duraklat / kopar)
				if grid_board != null:
					grid_board.end_round()
				refill_tray()
			else:
				check_moves_still_possible()
		turn_finished.emit(summary, tray_emptied)
	else:
		AudioManager.play_invalid()
		_return_anim_slot = slot_idx
		_return_anim_pos = get_global_transform().affine_inverse() * visual
		_return_anim_t = 0.0
		queue_redraw()


func _refresh_slot_fits() -> void:
	for i in range(SLOT_COUNT):
		var p: Dictionary = slots[i]
		if grid_board == null or p.is_empty():
			_slot_fits[i] = true
		else:
			_slot_fits[i] = grid_board.can_piece_fit_anywhere(p)


func check_moves_still_possible() -> void:
	_refresh_slot_fits()
	if _interaction_locked or grid_board == null:
		return
	var active: Array = get_active_pieces()
	if not active.is_empty() and not grid_board.has_any_valid_move(active):
		no_moves_remaining.emit()


func _draw() -> void:
	var td: Dictionary = ThemeManager.get_theme_data()
	var slot_bg: Color = td["card_bg"]
	var slot_border: Color = td["border_gold"] if rotate_mode_active else td["border_stone"]
	var pulse: float = 0.5 + 0.5 * sin(_pulse_acc * 6.0)

	for i in range(SLOT_COUNT):
		var srect: Rect2 = _get_slot_rect(i)
		if bool(td.get("clay", false)):
			PieceLibrary._round_rect(self, srect, Color(slot_bg.r, slot_bg.g, slot_bg.b, 0.7), 18.0)
			if rotate_mode_active:
				draw_rect(srect.grow(-4.0), Color(slot_border.r, slot_border.g, slot_border.b, 0.75), false, 2.4)
		else:
			draw_rect(srect, Color(slot_bg.r, slot_bg.g, slot_bg.b, 0.55), true)
			draw_rect(srect, Color(slot_border.r, slot_border.g, slot_border.b, 0.75 if rotate_mode_active else 0.35), false, 2.4 if rotate_mode_active else 1.4)

		var piece: Dictionary = slots[i]
		if piece.is_empty() or i == _dragging_slot:
			continue

		var fits: bool = _slot_fits[i] if i < _slot_fits.size() else true
		var piece_alpha: float = 1.0 if fits else 0.40

		var board_cell: float = grid_board.cell_size if (grid_board != null and grid_board.cell_size > 10.0) else 64.0
		var tray_target_cell: float = board_cell * 0.52
		var max_dim: int = maxi(int(piece["width"]), int(piece["height"]))
		var slot_fit_cell: float = minf(
			(srect.size.x - 16.0) / float(maxi(1, max_dim)),
			(srect.size.y - 16.0) / float(maxi(1, max_dim))
		)
		var fit_cell: float = clampf(minf(tray_target_cell, slot_fit_cell), 18.0, tray_target_cell) * _slot_spawn_scales[i]

		var draw_center: Vector2 = srect.get_center()
		if i == _return_anim_slot and _return_anim_t < 1.0:
			var ease_t: float = 1.0 - pow(1.0 - _return_anim_t, 3.0)
			draw_center = _return_anim_pos.lerp(srect.get_center(), ease_t)

		_draw_piece_centered(piece, draw_center, fit_cell, 1.5, piece_alpha, false, pulse)

	if _dragging_slot >= 0 and not slots[_dragging_slot].is_empty():
		var dpiece: Dictionary = slots[_dragging_slot]
		var target_cell: float = grid_board.cell_size if (grid_board != null and grid_board.cell_size > 10.0) else 64.0
		var target_gap: float = grid_board.cell_gap if grid_board != null else 2.0
		var start_cell: float = target_cell * 0.52
		var cur_cell: float = lerpf(start_cell, target_cell, _drag_scale)
		var local_visual_center: Vector2 = get_global_transform().affine_inverse() * _get_drag_visual_global()

		_draw_piece_centered(dpiece, local_visual_center + Vector2(0, 10), cur_cell, target_gap, 0.25, true, pulse)
		_draw_piece_centered(dpiece, local_visual_center, cur_cell, target_gap, 0.96, false, pulse)


func _draw_piece_centered(
	piece: Dictionary,
	center: Vector2,
	tile_sz: float,
	gap: float,
	alpha: float,
	shadow_only: bool = false,
	pulse: float = 0.0
) -> void:
	var step: float = tile_sz + gap
	var total_w: float = float(piece["width"]) * step - gap
	var total_h: float = float(piece["height"]) * step - gap
	var top_left: Vector2 = center - Vector2(total_w, total_h) * 0.5
	var pal_id: String = str(piece.get("palette_id", "jade"))
	var rune_id: int = int(piece.get("rune_id", 0))
	var is_spec: bool = bool(piece.get("special_rune", false))
	var specs: Dictionary = piece.get("specs", {}) if typeof(piece.get("specs", {})) == TYPE_DICTIONARY else {}
	var spec_type: String = str(specs.get("type", ""))

	var idx: int = 0
	for offset in piece["cells"]:
		var vp: Vector2i = offset
		var r := Rect2(top_left + Vector2(float(vp.x) * step, float(vp.y) * step), Vector2(tile_sz, tile_sz))
		if shadow_only:
			draw_rect(r, Color(0, 0, 0, alpha), true)
		else:
			PieceLibrary.draw_relic_tile(self, r, pal_id, rune_id, alpha, 0.15, is_spec and idx == 0)
			if idx == 0 and spec_type != "":
				var c: Vector2 = r.get_center()
				if spec_type == "lightning":
					var lr: float = tile_sz * 0.30
					var bolt := PackedVector2Array([
						c + Vector2(lr * 0.15, -lr),
						c + Vector2(-lr * 0.55, lr * 0.05),
						c + Vector2(lr * 0.05, lr * 0.05),
						c + Vector2(-lr * 0.15, lr),
						c + Vector2(lr * 0.55, -lr * 0.05),
						c + Vector2(-lr * 0.05, -lr * 0.05)
					])
					draw_circle(c, lr * (1.15 + 0.15 * pulse), Color(0.22, 0.74, 0.97, 0.38 * alpha))
					draw_colored_polygon(bolt, Color(1.0, 0.96, 0.55, alpha))
				elif spec_type == "ice":
					draw_rect(r.grow(-2.0), Color(0.73, 0.90, 0.99, 0.85 * alpha), false, 2.5)
				elif spec_type == "bomb":
					draw_circle(c, tile_sz * 0.28, Color(0.75, 0.12, 0.22, 0.92 * alpha))
					draw_arc(c, tile_sz * 0.30, 0.0, TAU, 16, Color(0.99, 0.85, 0.35, alpha), 1.8)
		idx += 1


# =============================================================================
# ADİL VE KOMBO DOSTU TEPSİ PLANLAYICI
# Her yeni 3'lü seti vermeden önce tahtanın kopyasında dener:
#  1) Üç parçanın da (bir sırayla) yerleşebileceği bir set arar (kolay, adil oyun).
#  2) En az bir parçanın satır/sütun temizleyebildiği setleri öne alır (kombo sürsün).
#  3) Kombo aktifken birden çok temizleme fırsatı olan setleri daha çok sever.
#  4) Büyük parçalar seyrek, tahta doldukça küçük parçalar sıklaşır.
# =============================================================================

const PLAN_CANDIDATES: int = 10
const BIG_SHAPES: Array = ["sq_3x3", "penta_h", "penta_v", "big_l_bl", "big_l_br", "big_l_tl", "big_l_tr", "rect_2x3", "rect_3x2", "plus_5", "big_t", "u_up", "u_down"]
## Orijinal Block Blast klasik havuzunda olmayan hantal tuzak şekiller (Normal Sonsuzda hariç tutulur)
const AWKWARD_ENDLESS_SHAPES: Array = ["plus_5", "u_up", "u_down", "big_t", "steps_5", "diag_3_a", "diag_3_b"]


func _board_snapshot() -> Dictionary:
	return BoardSim.snapshot_from_board(grid_board)


func _sim_fits(b: Dictionary, sh_cells: Array, ax: int, ay: int) -> bool:
	return BoardSim.can_fit(b, sh_cells, ax, ay)


## Parçayı koyar, ortak BoardSim kurallarıyla temizler; temizlenen çizgi sayısını döndürür.
func _sim_apply(b: Dictionary, sh_cells: Array, ax: int, ay: int, specs: Dictionary = {}) -> int:
	var res: Dictionary = BoardSim.apply_move(b, sh_cells, ax, ay, specs)
	return int(res["lines_count"])


## Parça için en iyi yer: sıfır dizi tahsisiyle (önbellekli PackedInt32Array) çalışır.
func _sim_best_move(b: Dictionary, sh: Dictionary) -> Dictionary:
	var R: int = b["R"]
	var C: int = b["C"]
	var sh_cells: Array = sh["cells"]
	var w: int = int(sh["width"])
	var h: int = int(sh["height"])
	var occ: PackedByteArray = b["occ"]
	var act: PackedByteArray = b["act"]
	if _sim_row_empty.size() != R:
		_sim_row_empty.resize(R)
		_sim_pr.resize(R)
	if _sim_col_empty.size() != C:
		_sim_col_empty.resize(C)
		_sim_pc.resize(C)
	_sim_row_empty.fill(0)
	_sim_col_empty.fill(0)
	for r in range(R):
		var row_off: int = r * C
		for c in range(C):
			if act[row_off + c] == 1 and occ[row_off + c] == 0:
				_sim_row_empty[r] += 1
				_sim_col_empty[c] += 1
	var best: Dictionary = {}
	var best_score: int = -1
	for ay in range(R - h + 1):
		for ax in range(C - w + 1):
			var ok: bool = true
			for off in sh_cells:
				var v: Vector2i = off
				var i2: int = (ay + v.y) * C + (ax + v.x)
				if act[i2] == 0 or occ[i2] == 1:
					ok = false
					break
			if not ok:
				continue
			_sim_pr.fill(0)
			_sim_pc.fill(0)
			var contacts: int = 0
			for off in sh_cells:
				var v: Vector2i = off
				var yy: int = ay + v.y
				var xx: int = ax + v.x
				_sim_pr[yy] += 1
				_sim_pc[xx] += 1
				if xx == 0 or occ[yy * C + xx - 1] == 1 or act[yy * C + xx - 1] == 0:
					contacts += 1
				if xx == C - 1 or occ[yy * C + xx + 1] == 1 or act[yy * C + xx + 1] == 0:
					contacts += 1
				if yy == 0 or occ[(yy - 1) * C + xx] == 1 or act[(yy - 1) * C + xx] == 0:
					contacts += 1
				if yy == R - 1 or occ[(yy + 1) * C + xx] == 1 or act[(yy + 1) * C + xx] == 0:
					contacts += 1
			var lines: int = 0
			for r in range(R):
				if _sim_pr[r] > 0 and _sim_pr[r] == _sim_row_empty[r]:
					lines += 1
			for c in range(C):
				if _sim_pc[c] > 0 and _sim_pc[c] == _sim_col_empty[c]:
					lines += 1
			var score: int = lines * 1000 + contacts
			if score > best_score:
				best_score = score
				best = {"x": ax, "y": ay, "lines": lines}
	return best


## Bir 3'lü set: 6 permütasyonla ortak BoardSim üzerinden yerleşebilirliği ve temizleme potansiyelini ölçer.
func _sim_eval_tray(b: Dictionary, shapes: Array) -> Dictionary:
	var orders: Array = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
	var best: Dictionary = {"solvable": false, "lines": 0, "placed": 0, "moves": []}
	for order in orders:
		var sim: Dictionary = BoardSim.clone_state(b)
		var placed: int = 0
		var lines: int = 0
		var moves: Array = []
		for idx in order:
			var sh: Dictionary = shapes[idx]
			if sh.is_empty():
				continue
			var mv: Dictionary = _sim_best_move(sim, sh)
			if mv.is_empty():
				break
			var specs: Dictionary = sh.get("specs", {}) if typeof(sh.get("specs", {})) == TYPE_DICTIONARY else {}
			lines += _sim_apply(sim, sh["cells"], int(mv["x"]), int(mv["y"]), specs)
			moves.append({"slot": idx, "x": int(mv["x"]), "y": int(mv["y"])})
			placed += 1
		var solvable: bool = placed == 3
		if (solvable and not bool(best["solvable"])) or (solvable == bool(best["solvable"]) and (placed > int(best["placed"]) or (placed == int(best["placed"]) and lines > int(best["lines"])))):
			best = {"solvable": solvable, "lines": lines, "placed": placed, "moves": moves}
		if solvable and lines >= 1:
			break
	return best


func _shape_weight(sh: Dictionary, occupancy: float) -> float:
	var sid: String = str(sh.get("id", ""))
	var n: int = (sh.get("cells", []) as Array).size()
	var w: float = float(maxi(1, int(sh.get("weight", 5))))
	var is_block_blast: bool = (grid_board != null and grid_board.scoring_mode == LevelGenerator.MODE_NORMAL_ENDLESS)
	# Block Blast Sonsuz Mod: akıcı, zahmetsiz, her elde kombo & clutch kurtarma hissi!
	if is_block_blast:
		if BIG_SHAPES.has(sid):
			if occupancy >= 0.44 or current_score_hint < 2500:
				w *= 0.08
			else:
				w *= 0.35
		elif n <= 2:
			w *= (1.65 if occupancy >= 0.44 else 1.25)
		elif n == 3 or n == 4:
			w *= 1.45
		return maxf(0.05, w)

	# Diğer modlar (Macera / Günlük / Özel Sonsuz)
	var early_game: bool = current_score_hint < 1800
	var ramp: float = clampf(float(current_score_hint) / 8000.0, 0.0, 1.0)
	if BIG_SHAPES.has(sid):
		if early_game:
			w *= 0.14 if occupancy < 0.45 else 0.05
		else:
			w *= lerpf(0.50, 1.45, ramp) if occupancy < 0.45 else lerpf(0.22, 0.55, ramp)
	elif n <= 2:
		w *= (1.25 if early_game else (0.55 if occupancy < 0.4 else lerpf(1.6, 0.9, ramp)))
	elif n == 3 or n == 4:
		w *= 1.30
	return maxf(0.05, w)


func _weighted_pick(pool: Array, occupancy: float, exclude: Dictionary) -> Dictionary:
	var total: float = 0.0
	var ws: Array = []
	for sh in pool:
		var w: float = 0.0 if exclude.has(str(sh["id"])) else _shape_weight(sh, occupancy)
		ws.append(w)
		total += w
	if total <= 0.0:
		return pool[_rng.randi_range(0, pool.size() - 1)]
	var roll: float = _rng.randf() * total
	for i in range(pool.size()):
		roll -= float(ws[i])
		if roll <= 0.0:
			return pool[i]
	return pool[pool.size() - 1]


## 3 parçalık seti planlar (<4ms bütçesi, Casual erken oyun korumalı ve engel-farkındalıklı).
func _plan_tray(pool: Array[Dictionary], guarantee_fit: bool) -> Array:
	var b: Dictionary = _board_snapshot()
	var occupancy: float = grid_board.get_occupancy_ratio()
	var is_block_blast: bool = (grid_board.scoring_mode == LevelGenerator.MODE_NORMAL_ENDLESS)
	var in_combo_chain: bool = (grid_board.streak_count >= 1 or grid_board.combo_paused) and current_moves_hint >= int(RAMP_START_MOVES)
	var allow_combo_clearer: bool = (not in_combo_chain) or (not _combo_rescue_piece_given)
	var combo_on: bool = ((grid_board.streak_count >= 1 or grid_board.combo_paused) and allow_combo_clearer) or is_block_blast
	var casual_guard: bool = is_block_blast or (current_score_hint < 2500) or (occupancy > 0.45)

	# Şu an tek başına yerleşebilen ve temizleme yapabilen şekilleri tek geçişte bul
	var clearers: Array = []
	var fitting: Array = []
	var fitting_ids: Dictionary = {}
	for sh in pool:
		var mv: Dictionary = _sim_best_move(b, sh)
		if mv.is_empty():
			continue
		fitting.append(sh)
		fitting_ids[str(sh["id"])] = true
		if int(mv["lines"]) >= 1:
			clearers.append(sh)
	if fitting.is_empty():
		fitting = pool.duplicate()

	var best_set: Array = []
	var best_ev: Dictionary = {"solvable": false, "lines": 0, "placed": -1, "moves": []}
	var best_partial_set: Array = []
	var best_partial_ev: Dictionary = {"solvable": false, "lines": 0, "placed": -1, "moves": []}
	var best_used_rescue: bool = false
	var best_val: float = -1e9
	var tries: int = PLAN_CANDIDATES + (4 if occupancy > 0.50 else 0)
	for t in range(tries):
		var chosen: Array = []
		var used: Dictionary = {}
		var injected_clearer: bool = false
		if not clearers.is_empty() and allow_combo_clearer and (is_block_blast or t % 2 == 0 or combo_on):
			var c0: Dictionary = _weighted_pick(clearers, occupancy, used)
			chosen.append(c0)
			used[str(c0["id"])] = true
			injected_clearer = true
		# Block Blast Sonsuz / erken oyun / dolu tahta: doğrudan sığan havuzdan seç!
		var src: Array = fitting if (casual_guard or t >= tries / 2) else pool
		while chosen.size() < 3:
			var p: Dictionary = _weighted_pick(src, occupancy, used)
			chosen.append(p)
			used[str(p["id"])] = true
		var ev: Dictionary = _sim_eval_tray(b, chosen)
		var lines: int = int(ev["lines"])
		var placed_n: int = int(ev["placed"])
		if placed_n > int(best_partial_ev["placed"]) or (placed_n == int(best_partial_ev["placed"]) and lines > int(best_partial_ev["lines"])):
			best_partial_set = chosen
			best_partial_ev = ev
		var val: float = 0.0
		val += 10000.0 if bool(ev["solvable"]) else float(placed_n) * 1500.0
		val += float(mini(lines, 5)) * (650.0 if is_block_blast else 450.0)
		if lines >= 1:
			val += 900.0 if is_block_blast else 700.0
		if lines >= 2:
			val += 1200.0 if is_block_blast else (600.0 if combo_on else 250.0)
		# Casual & Block Blast koruması: tüm 3 parça (veya en az 2'si) anında sığsın!
		if casual_guard:
			var fit_now: int = 0
			for sh in chosen:
				if fitting_ids.has(str(sh["id"])):
					fit_now += 1
			if fit_now == 3:
				val += 1600.0
			elif fit_now == 2:
				val += 1100.0
		var cells_total: int = 0
		for sh in chosen:
			cells_total += (sh["cells"] as Array).size()
		if occupancy < 0.35 and not casual_guard and cells_total < 7:
			val -= 400.0
		val += _rng.randf() * 140.0
		if val > best_val:
			best_val = val
			best_set = chosen
			best_ev = ev
			best_used_rescue = injected_clearer
		if bool(ev["solvable"]) and lines >= (2 if is_block_blast and occupancy > 0.32 else (2 if combo_on else 1)) and t >= 3:
			break

	if in_combo_chain and best_used_rescue:
		_combo_rescue_piece_given = true

	if guarantee_fit and not bool(best_ev["solvable"]):
		var small: Array = []
		for sh in fitting:
			if (sh["cells"] as Array).size() <= 3:
				small.append(sh)
		if small.is_empty():
			for sh in pool:
				if (sh["cells"] as Array).size() <= 3:
					small.append(sh)
		var mono: Dictionary = PieceLibrary.get_shape_by_id("mono_1")
		if small.is_empty():
			small = [mono]
		# Küçük parçalarla çözülebilir set ara; yoksa en çok parçası sığanı tut
		var fallback_candidates: Array = []
		for _f in range(5):
			fallback_candidates.append([_weighted_pick(small, 1.0, {}), _weighted_pick(small, 1.0, {}), mono])
		fallback_candidates.append([mono, mono, mono])
		for cand in fallback_candidates:
			var fev: Dictionary = _sim_eval_tray(b, cand)
			if bool(fev["solvable"]):
				best_set = cand
				best_ev = fev
				break
			var fp: int = int(fev["placed"])
			if fp > int(best_partial_ev["placed"]) or (fp == int(best_partial_ev["placed"]) and int(fev["lines"]) > int(best_partial_ev["lines"])):
				best_partial_set = cand
				best_partial_ev = fev

	if not bool(best_ev["solvable"]):
		if not best_partial_set.is_empty():
			best_set = best_partial_set
			best_ev = best_partial_ev
		AnalyticsManager.log_event("unsolvable_tray", {
			"mode": str(grid_board.scoring_mode),
			"placed": int(best_ev["placed"]),
			"occupancy": snappedf(occupancy, 0.01),
		})

	last_plan_solvable = bool(best_ev["solvable"])
	last_plan_moves = best_ev["moves"]
	return best_set


## Normal Sonsuz zorluk artışı (A/B: difficulty_ramp). İlk 200 hamlede 0 (yeni oyuncu etkilenmez), 1000 hamlede tam.
const RAMP_START_MOVES: float = 200.0
const RAMP_SPAN_MOVES: float = 800.0
## Usta oyun baskısı: 1000 hamleye kadar 0, 3000 hamlede tam. Uzun oyunlar sonsuza gitmesin, ama ani duvar da olmasın.
const LATE_START_MOVES: float = 400.0
const LATE_SPAN_MOVES: float = 1600.0
static func late_pressure_for_moves(moves: int) -> float:
	return clampf((float(moves) - LATE_START_MOVES) / LATE_SPAN_MOVES, 0.0, 1.0)


static func difficulty_for_moves(moves: int) -> float:
	var strength: float = float(AnalyticsManager.ab_value("difficulty_ramp", 0.5))
	return clampf((float(moves) - RAMP_START_MOVES) / RAMP_SPAN_MOVES, 0.0, 1.0) * strength
