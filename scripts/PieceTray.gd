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
## Tahta temizleme anı (Block Blast'ın en büyük ödül anı): tahta azken bazen tahtayı tamamen
## temizleyebilecek bir parça verilir. Parça tahtayı boşaltacağı için set her zaman çözülebilir kalır.
const ALL_CLEAR_OFFER_OCCUPANCY: float = 0.25
const ALL_CLEAR_OFFER_CHANCE: float = 0.6
const AC_MAX_SECOND: int = 12
const GEM_PITY: int = 5
var _pieces_since_gem: int = 0
const AC_SYNC_BUDGET_USEC: int = 60000  # bot/test: aynı karede, geniş sınır
const AC_THREAD_BUDGET_USEC: int = 40000  # oyunda arka planda: işlemciyi boşuna meşgul etmesin
## Block Blast gibi: parça parmakla birebir (1:1) hareket eder, parmağın biraz üstünde durur.
const DRAG_SENSITIVITY: float = 1.0
## Parçanın alt kenarı ile parmak arasındaki boşluk (hücre cinsinden) ve en az 70 px dokunma ofseti.
const LIFT_GAP_CELLS: float = 0.9
const MIN_TOUCH_LIFT_PX: float = 70.0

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
var last_plan_lines := 0
var last_plan_solvable: bool = true
var last_plan_moves: Array = []

var _rng := RandomNumberGenerator.new()
var _block_spawner: BlockSpawner = null
## Son tepsi doğrulamasının arama sonucu (analitik ve testler için).
var last_search: String = ""
var _max_shape_tier: int = 2
var _interaction_locked: bool = false

var _dragging_slot: int = -1
var _hint_delay := 0.0
var _hint_move: Dictionary = {}
var _is_touch_drag: bool = false
var _drag_touch_index: int = -1
var _drag_pointer_global: Vector2 = Vector2.ZERO
var _grab_pointer_start: Vector2 = Vector2.ZERO
var _drag_scale: float = 1.0
var _drag_lift_t: float = 0.0
var _slot_spawn_scales: Array[float] = [1.0, 1.0, 1.0]
var _slot_spawn_delays: Array[float] = [0.0, 0.0, 0.0]
var _last_snap_anchor: Vector2i = Vector2i(-99, -99)
var _last_snap_will_clear: bool = false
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
	ThemeManager.register_hit_blocker(self)  # düğme dokunma halkaları buraya taşmaz
	resized.connect(queue_redraw)
	ThemeManager.theme_changed.connect(_on_theme_changed)


func _on_theme_changed(_tid: String) -> void:
	queue_redraw()


func _process(delta: float) -> void:
	_pulse_acc += delta
	_ac_poll()
	_update_clear_hint(delta)
	var reduced: bool = ThemeManager.reduced_motion
	var dirty: bool = (_dragging_slot >= 0) or rotate_mode_active
	for i in range(SLOT_COUNT):
		if _slot_spawn_delays[i] > 0.0:
			_slot_spawn_delays[i] = 0.0 if reduced else maxf(0.0, _slot_spawn_delays[i] - delta)
			dirty = true
		elif _slot_spawn_scales[i] < 1.0:
			_slot_spawn_scales[i] = 1.0 if reduced else minf(1.0, _slot_spawn_scales[i] + delta * 6.0)
			dirty = true

	if _dragging_slot >= 0:
		if _drag_scale < 1.0:
			_drag_scale = 1.0 if reduced else minf(1.0, _drag_scale + delta * 14.0)
			dirty = true
		if _drag_lift_t < 1.0:
			_drag_lift_t = 1.0 if reduced else minf(1.0, _drag_lift_t + delta * 16.0)
			dirty = true

	if _return_anim_slot >= 0:
		_return_anim_t = 1.0 if reduced else minf(1.0, _return_anim_t + delta * 7.5)
		dirty = true
		if _return_anim_t >= 1.0:
			_return_anim_slot = -1

	if dirty:
		queue_redraw()


func setup_tray(board: GridBoard, seed_val: int, max_tier: int, is_special: bool = false, skip_refill: bool = false) -> void:
	grid_board = board
	_chain_moves.clear()
	_reset_clear_hint()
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
	_drag_touch_index = -1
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
		_drag_touch_index = -1
		if grid_board != null:
			grid_board.clear_ghost_preview()
	queue_redraw()


func set_interaction_locked(locked: bool) -> void:
	_interaction_locked = locked
	if locked and _dragging_slot >= 0:
		_dragging_slot = -1
		_drag_touch_index = -1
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
	# Tur ortasında Yenile kullanılınca yeni 3'lü set için round_moves sıfırlanır (Kombo Grace 0'a düşmez)
	if grid_board != null:
		grid_board.round_moves = 0
		grid_board._emit_combo_state()
	refill_tray()


## DDA (300 -> 6000) + Adil Parça Üreteci
## guarantee_fit: true ise (ör. Revive sonrası) tahta ne kadar dolu olursa olsun
## en az bir parçanın sığması garanti edilir.
## Tahta azken (doluluk < %25), %60 ihtimalle tahtayı tamamen temizleyen 1 ya da 2 parça aranır;
## bulunursa tepsideki slotlara konur. Bu parçalar sırayla konunca tahta boşalır, kalan parça boş
## tahtaya her zaman sığar: set çözülebilir kalır.
## Oyunda arama arka plan iş parçacığında yapılır (6. tur: ana iş parçacığında 100 ms'ye kadar sürüyordu):
## tepsi hemen verilir, sonuç birkaç kare sonra gelirse ve oyuncu henüz parça almadıysa slotlar değişir.
## Bot simülasyonu ve testler sync_all_clear_search = true ile aynı karede arar.
var sync_all_clear_search: bool = false
var _ac_task: int = -1
var _ac_result: Array = []
var _ac_serial: int = 0
var _deal_serial: int = 0
var _deal_msec: int = 0


func _maybe_offer_all_clear(planned: Array, pool: Array[Dictionary], occupancy: float) -> void:
	if grid_board == null or planned.size() < SLOT_COUNT or occupancy <= 0.0 or occupancy >= ALL_CLEAR_OFFER_OCCUPANCY:
		return
	if _rng.randf() >= ALL_CLEAR_OFFER_CHANCE:
		return
	var snap: Dictionary = _ac_snapshot(pool)
	if snap.is_empty():
		return
	if not sync_all_clear_search:
		_ac_start_async(snap)
		return
	var t0: int = Time.get_ticks_usec()
	var found: Array = _ac_shapes_from_ids(_ac_search(snap, AC_SYNC_BUDGET_USEC))
	last_all_clear_search_usec = Time.get_ticks_usec() - t0
	if found.is_empty():
		return
	var free_slots: Array = range(SLOT_COUNT)
	for sh in found:
		var k: int = _rng.randi_range(0, free_slots.size() - 1)
		planned[int(free_slots[k])] = sh
		free_slots.remove_at(k)
	last_all_clear_offer = true


func _ac_start_async(snap: Dictionary) -> void:
	# Önceki arama hâlâ sürüyorsa beklenmez (ana iş parçacığı durmasın): bu tepside arama yok.
	if _ac_task >= 0 and not WorkerThreadPool.is_task_completed(_ac_task):
		return
	_ac_wait()
	var res: Array = []
	_ac_result = res
	_ac_serial = _deal_serial
	_ac_task = WorkerThreadPool.add_task(func() -> void:
		res.append_array(_ac_search(snap, AC_THREAD_BUDGET_USEC))
	, false, "all_clear_search")


func _ac_wait() -> void:
	if _ac_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_ac_task)
		_ac_task = -1


## _process'ten: arka plan araması bittiyse ve tepsi hâlâ el değmemişse parçaları yerleştirir.
func _ac_poll() -> void:
	if _ac_task < 0 or not WorkerThreadPool.is_task_completed(_ac_task):
		return
	_ac_wait()
	var ids: Array = _ac_result
	_ac_result = []
	if ids.is_empty() or _ac_serial != _deal_serial or _dragging_slot >= 0:
		return
	# Tepsi oyuncunun gözü önünde 120 ms'den uzun süredir duruyorsa slotları sessizce değiştirme
	if (Time.get_ticks_msec() - _deal_msec) > 120:
		return
	for i in range(SLOT_COUNT):
		if slots[i].is_empty():
			return  # oyuncu bu tepsiden parça koydu: artık değiştirme
	var shapes: Array = _ac_shapes_from_ids(ids)
	if shapes.size() != ids.size():
		return
	var free_slots: Array = range(SLOT_COUNT)
	for sh in shapes:
		var k: int = _rng.randi_range(0, free_slots.size() - 1)
		var i2: int = int(free_slots[k])
		free_slots.remove_at(k)
		var prev_slot: Dictionary = slots[i2]
		var had_gem: bool = int(prev_slot.get("gem", -1)) >= 0
		var prev_special: bool = bool(prev_slot.get("special_rune", false))
		var prev_specs: Dictionary = prev_slot.get("specs", {}) if typeof(prev_slot.get("specs", {})) == TYPE_DICTIONARY else {}
		slots[i2] = PieceLibrary.create_piece_instance(sh, _rng, prev_special, prev_specs)
		if had_gem:
			slots[i2]["gem"] = _rng.randi_range(0, (slots[i2]["cells"] as Array).size() - 1)
		_slot_spawn_scales[i2] = 0.90
	last_all_clear_offer = true
	_chain_moves.clear()
	_refresh_slot_fits()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_EXIT_TREE:
		_ac_wait()


func _ac_shapes_from_ids(ids: Array) -> Array:
	var out: Array = []
	for sid in ids:
		var sh: Dictionary = PieceLibrary.get_shape_by_id(str(sid))
		if not sh.is_empty():
			out.append(sh)
	return out


## Tahtayı tamamen temizleyen en kısa parça dizisi (1 ya da 2 parça; yoksa boş). Testler ve araçlar için (aynı karede).
func find_all_clear_pieces(pool: Array[Dictionary]) -> Array:
	var snap: Dictionary = _ac_snapshot(pool)
	if snap.is_empty():
		return []
	return _ac_shapes_from_ids(_ac_search(snap, AC_SYNC_BUDGET_USEC))


## Tahtanın ve parçaların bit maskeli kopyası (ana iş parçacığında). Her satır bir maske (sütun c = bit c).
func _ac_snapshot(pool: Array[Dictionary]) -> Dictionary:
	var rows: int = grid_board.rows
	var cols: int = grid_board.cols
	var occ_rows := PackedInt64Array()
	var act_rows := PackedInt64Array()
	occ_rows.resize(rows)
	act_rows.resize(rows)
	var occ: int = 0
	var act_cols: int = 0
	for r in range(rows):
		for c in range(cols):
			var cell: Dictionary = grid_board.cells[r][c]
			if bool(cell["active"]):
				act_rows[r] |= 1 << c
				if bool(cell["occupied"]):
					occ_rows[r] |= 1 << c
					occ += 1
		act_cols |= act_rows[r]
	if occ == 0:
		return {}
	var shapes: Array = []
	var seen_ids: Dictionary = {}
	for sh in pool:
		var sid: String = str(sh["id"])
		if seen_ids.has(sid):
			continue
		seen_ids[sid] = true
		var rm := PackedInt64Array()
		rm.resize(int(sh["height"]))
		for v in sh["cells"]:
			var p: Vector2i = v
			rm[p.y] |= 1 << p.x
		shapes.append([sid, rm, int(sh["width"]), (sh["cells"] as Array).size()])
	return {"rows": rows, "cols": cols, "occ_rows": occ_rows, "act_rows": act_rows, "act_cols": act_cols,
		"occ": occ, "shapes": shapes, "min_cells": GridBoard.ALL_CLEAR_MIN_CELLS}


## Arama (iş parçacığında da çalışır: yalnızca kopyaya bakar). Parça kimlikleri döner.
static func _ac_search(snap: Dictionary, budget_usec: int) -> Array:
	var rows: int = int(snap["rows"])
	var cols: int = int(snap["cols"])
	var occ_rows: PackedInt64Array = snap["occ_rows"]
	var act_rows: PackedInt64Array = snap["act_rows"]
	var act_cols: int = int(snap["act_cols"])
	var occ: int = int(snap["occ"])
	var shapes: Array = snap["shapes"]
	var min_cells: int = int(snap["min_cells"])
	var occ_cols0: int = 0
	for x in occ_rows:
		occ_cols0 |= x
	var t0: int = Time.get_ticks_usec()
	var second: Array = []  # [kimlik, satırlar, kalan taş, yayılım]
	var seen: Dictionary = {}
	for e in shapes:
		if Time.get_ticks_usec() - t0 > budget_usec:
			return []
		var rm1: PackedInt64Array = e[1]
		for r in range(rows - rm1.size() + 1):
			for c in range(cols - int(e[2]) + 1):
				var sc: int = _ac_score(occ_rows, act_rows, act_cols, rm1, c, r, occ_cols0)
				if sc < 0:
					continue
				var left: int = sc >> 6
				if (sc & 63) > 0 and left == 0 and occ + int(e[3]) >= min_cells:
					return [e[0]]
				# İkinci parça için aday: kalan dolu hücre az (temizleme olmasa da: ilk parça boşlukları doldurur).
				if left <= 8:
					var key: PackedInt64Array = _ac_place(occ_rows, act_rows, act_cols, rm1, c, r)[0]
					if not seen.has(key):
						seen[key] = true
						second.append([e[0], key, left, _ac_spread(key)])
	# En toplu kalan tahtalar önce (taşlar az satıra/sütuna yayılmışsa tek parça bitirebilir).
	second.sort_custom(func(a: Array, b: Array) -> bool: return int(a[3]) < int(b[3]) or (int(a[3]) == int(b[3]) and int(a[2]) < int(b[2])))
	if second.size() > AC_MAX_SECOND:
		second.resize(AC_MAX_SECOND)
	for cand in second:
		var g2: PackedInt64Array = cand[1]
		var g2_cols: int = 0
		for x in g2:
			g2_cols |= x
		for e2 in shapes:
			if Time.get_ticks_usec() - t0 > budget_usec:
				return []
			# Bonus için son hamlede en az min_cells taş patlamalı: kalan taşlar + ikinci parça.
			if int(cand[2]) + int(e2[3]) < min_cells:
				continue
			var rm2: PackedInt64Array = e2[1]
			for r in range(rows - rm2.size() + 1):
				for c in range(cols - int(e2[2]) + 1):
					var sc2: int = _ac_score(g2, act_rows, act_cols, rm2, c, r, g2_cols)
					if sc2 > 0 and (sc2 >> 6) == 0:
						return [cand[0], e2[0]]
	return []


## _ac_place'ın bellek ayırmayan hızlı hali: sığmazsa -1, yoksa kalan_taş * 64 + temizlenen_çizgi.
## occ_cols: taş olan sütunların maskesi. Parçanın her hücresi taş olan bir satırda ya da sütunda olmalı:
## yoksa o hücre ancak boş bir çizgiyi baştan doldurarak temizlenebilir (seyrek tahtada umutsuz, aranmaz).
static func _ac_score(occ_rows: PackedInt64Array, act_rows: PackedInt64Array, act_cols: int, rm: PackedInt64Array, c: int, r: int, occ_cols: int = -1) -> int:
	var h: int = rm.size()
	for i in range(h):
		var m: int = rm[i] << c
		if (occ_rows[r + i] & m) != 0 or (act_rows[r + i] & m) != m:
			return -1
		if occ_rows[r + i] == 0 and (m & ~occ_cols) != 0:
			return -1
	var n: int = occ_rows.size()
	var col_full: int = act_cols
	var full_rows: int = 0  # bit y = satır y doldu
	var lines: int = 0
	for y in range(n):
		var x: int = occ_rows[y]
		if y >= r and y < r + h:
			x |= rm[y - r] << c
		col_full &= x | ~act_rows[y]
		if act_rows[y] != 0 and x == act_rows[y]:
			full_rows |= 1 << y
			lines += 1
	var cf: int = col_full
	while cf != 0:
		cf &= cf - 1
		lines += 1
	var left: int = 0
	for y in range(n):
		if (full_rows >> y) & 1:
			continue
		var x2: int = occ_rows[y]
		if y >= r and y < r + h:
			x2 |= rm[y - r] << c
		x2 &= ~col_full
		while x2 != 0:
			x2 &= x2 - 1
			left += 1
	return left * 64 + lines


## Kalan taşların yayılımı: taş olan satır sayısı ile sütun sayısının küçüğü.
static func _ac_spread(g: PackedInt64Array) -> int:
	var nr: int = 0
	var cols_or: int = 0
	for x in g:
		if x != 0:
			nr += 1
			cols_or |= x
	var nc: int = 0
	while cols_or != 0:
		cols_or &= cols_or - 1
		nc += 1
	return mini(nr, nc)


## Parçayı (c, r) noktasına koyar, dolan satır/sütunları siler.
## [yeni satırlar, kalan dolu hücre, temizlenen çizgi] ya da sığmazsa [].
static func _ac_place(occ_rows: PackedInt64Array, act_rows: PackedInt64Array, act_cols: int, rm: PackedInt64Array, c: int, r: int) -> Array:
	for i in range(rm.size()):
		var m: int = rm[i] << c
		if (occ_rows[r + i] & m) != 0 or (act_rows[r + i] & m) != m:
			return []
	var out: PackedInt64Array = occ_rows.duplicate()
	for i in range(rm.size()):
		out[r + i] |= rm[i] << c
	var col_full: int = act_cols
	var lines: int = 0
	for y in range(out.size()):
		col_full &= out[y] | ~act_rows[y]
	for y in range(out.size()):
		if act_rows[y] != 0 and out[y] == act_rows[y]:
			lines += 1
			out[y] = 0
	var cf: int = col_full
	while cf != 0:
		cf &= cf - 1
		lines += 1
	var left: int = 0
	for y in range(out.size()):
		var x: int = out[y] & ~col_full
		out[y] = x
		while x != 0:
			x &= x - 1
			left += 1
	return [out, left, lines]


var last_all_clear_offer: bool = false
var last_all_clear_search_usec: int = 0


func refill_tray(guarantee_fit: bool = false) -> void:
	_deal_serial += 1
	_chain_moves.clear()
	_deal_msec = Time.get_ticks_msec()
	last_all_clear_offer = false
	last_all_clear_search_usec = 0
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

	var occupancy: float = 0.0
	var planned: Array = []
	if grid_board != null:
		occupancy = grid_board.get_occupancy_ratio()
		# Kombo kurtarıcı sınırı sadece usta oyunda (200 hamleden sonra): zayıf oyuncu etkilenmesin.
		var in_combo_chain: bool = (grid_board.streak_count >= 1 or grid_board.combo_paused) and current_moves_hint >= int(RAMP_START_MOVES)
		if not in_combo_chain:
			_combo_rescue_piece_given = false
		# 8x8 Normal Sonsuz modda özel BlockSpawner (6-permütasyon lookahead + >65% kurtarma + >70% filtre)
		if is_block_blast and grid_board.rows == 8 and grid_board.cols == 8:
			if current_moves_hint < int(RAMP_START_MOVES):
				planned = _chain_trio(tier_filtered)
			if planned.is_empty():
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
				if occupancy > 0.0 and current_moves_hint < int(RAMP_START_MOVES):
					planned = _flexible_trio(planned, tier_filtered)
		else:
			planned = _plan_tray(tier_filtered, guarantee_fit or not record_zone)
		_maybe_offer_all_clear(planned, tier_filtered, occupancy)

	for i in range(SLOT_COUNT):
		var chosen_shape: Dictionary
		if i < planned.size():
			chosen_shape = planned[i]
		else:
			chosen_shape = _pick_weighted_shape(tier_filtered, occupancy, dda_t)

		# Grup 12b: tepsiden buzlu/bombalı parça gelmez (engeller kaldırıldı).
		# Sürpriz YILDIRIM Süper Bloğu: Her ~3 tepside bir 1 parçaya düşer (+ çapraz patlatma!)
		var specs: Dictionary = {}
		if i == 1 and _rng.randf() < 0.15:
			specs = {"type": "lightning"}

		var make_special: bool = special_mode and specs.is_empty() and (_rng.randf() < 0.28)
		slots[i] = PieceLibrary.create_piece_instance(chosen_shape, _rng, make_special, specs)
		# Mücevher hedefli bölümlerde bazı parçalar mücevher taşır (rastgele bir hücresinde).
		# Kötü şans koruması (6. tur: hamle sınırlı bölümlerde kayıpların çoğu mücevher şansındandı):
		# art arda GEM_PITY parça mücevhersiz gelirse sıradaki mücevherli olur.
		if grid_board != null and grid_board.gem_rate > 0.0:
			if _pieces_since_gem >= GEM_PITY or _rng.randf() < grid_board.gem_rate:
				slots[i]["gem"] = _rng.randi_range(0, (slots[i]["cells"] as Array).size() - 1)
				_pieces_since_gem = 0
			else:
				_pieces_since_gem += 1
		if ThemeManager.reduced_motion:
			_slot_spawn_scales[i] = 1.0
			_slot_spawn_delays[i] = 0.0
		else:
			_slot_spawn_scales[i] = 0.25
			_slot_spawn_delays[i] = float(i) * 0.055

	if DisplayServer.get_name() != "headless" and not slots[0].is_empty():
		AudioManager.play_tray_deal()

	if grid_board != null:
		var snap_final: Dictionary = _board_snapshot()
		var ev_final := _verify_chain(snap_final)
		if ev_final.is_empty():
			_chain_moves.clear()
			ev_final = _sim_eval_tray_deep(snap_final, slots)
		last_plan_solvable = bool(ev_final["solvable"])
		last_plan_lines = int(ev_final["lines"])
		last_plan_moves = ev_final["moves"]
		last_search = str(ev_final.get("search", "greedy"))
		if is_block_blast and grid_board.rows == 8 and grid_board.cols == 8 and not last_plan_solvable:
			AnalyticsManager.log_event("unsolvable_tray", {
				"mode": str(grid_board.scoring_mode),
				"placed": int(ev_final["placed"]),
				"occupancy": snappedf(occupancy, 0.01),
				"search": last_search,
			})

	queue_redraw()
	check_moves_still_possible()


# Normal 8×8 için her şeklin olası konumlarını bir kez üret. Tek bit tek hücre.
# Havuz sabit şekillerle sınırlı, oynanan tahtalar önbellekte tutulmaz.
var _placement_masks: Dictionary = {}
var _chain_moves: Array = []


func _masks_for(shape: Dictionary) -> PackedInt64Array:
	if _placement_masks.has(shape.id):
		return _placement_masks[shape.id]
	var base := 0
	for cell: Vector2i in shape.cells:
		base |= 1 << (8 * cell.y + cell.x)
	var masks := PackedInt64Array()
	for y in range(9 - shape.height):
		for x in range(9 - shape.width):
			masks.append(base << (8 * y + x))
	_placement_masks[shape.id] = masks
	return masks


# Satırların en düşük bitini ve sütunların ilk baytını sınayarak
# taşma olmadan 16 çizgiyi birlikte denetle (işaret biti dahil).
static func _full_axes(bits: int) -> int:
	var rows := bits & (bits >> 1)
	rows &= rows >> 2
	rows &= rows >> 4
	var cols := bits & (bits >> 8)
	cols &= cols >> 16
	cols &= cols >> 32
	return (rows & 0x0101010101010101) | (cols & 255)


# Yıldırım ve Fever dahil gerçek parçalarla aynı yolu doğrula.
# Sıra geçerliyse tekrar altı farklı sıra taramak gerekmez.
func _verify_chain(snapshot: Dictionary) -> Dictionary:
	if _chain_moves.size() != SLOT_COUNT:
		return {}
	var state := BoardSim.clone_state(snapshot)
	var lines := 0
	for mv in _chain_moves:
		var piece: Dictionary = slots[mv.slot]
		if piece.id != mv.id or not _sim_fits(state, piece.cells, mv.x, mv.y):
			return {}
		lines += _sim_apply(state, piece.cells, mv.x, mv.y, piece.get("specs", {}))
	return {"solvable": true, "moves": _chain_moves.duplicate(), "lines": lines, "placed": SLOT_COUNT}


func _chain_trio(pool: Array[Dictionary]) -> Array:
	var state := _board_snapshot()
	var moves := []
	if state.act.has(0):
		return []
	var result := []
	var initial_count: int = state.occ.count(1)
	var min_fits := clampi(6 - int(maxi(0, current_moves_hint - 56) / 25.0), 1, 6)
	var candidates: Array[Dictionary] = []
	for slot in SLOT_COUNT:
		var bits := 0
		var count := 0
		for i in 64:
			if state.occ[i]:
				bits |= 1 << i
				count += 1
		var best_score := -1
		var chosen: Dictionary = {}
		var pos := Vector2i.ZERO
		var max_cells := 5
		if initial_count < 24:
			max_cells = 9 if current_moves_hint % 6 == 0 and slot == 0 else 6
		elif initial_count >= 36:
			max_cells = 3
		for sh in (pool if slot == 0 else candidates):
			var size_cells: int = sh.cells.size()
			if size_cells > max_cells or (slot == 2 and result[0].id == sh.id and result[1].id == sh.id):
				continue
			var masks := _masks_for(sh)
			var fits := 0
			var clears := 0
			var first := -1
			var win := -1
			for k in masks.size():
				var mask := masks[k]
				if bits & mask:
					continue
				fits += 1
				if first < 0:
					first = k
				if _full_axes(bits | mask):
					clears += 1
					win = k
			if fits == 0 or (size_cells >= 6 and fits < 10):
				continue
			if slot == 0:
				if fits < min_fits and size_cells > 1:
					continue
				candidates.append(sh)
			var straight: bool = sh.width == 1 or sh.height == 1
			var value := _rng.randi_range(0, 20) + mini(fits, 6) * 5
			if clears > 0:
				value += 140 + mini(clears, 12) * 18 + roundi(95.0 * clears / fits) + size_cells * 3
			if count < 31 and initial_count < 32:
				value += size_cells * 14 + (8 if straight else 0)
			else:
				value += 18 - 7 * absi(size_cells - 3)
			if value > best_score:
				best_score = value
				chosen = sh
				var index := win if win >= 0 else first
				var width_cells: int = 9 - sh.width
				pos = Vector2i(index % width_cells, floori(float(index) / width_cells))
		if chosen.is_empty():
			return []
		result.append(chosen)
		moves.append({"slot": slot, "x": pos.x, "y": pos.y, "id": chosen.id})
		_sim_apply(state, chosen.cells, pos.x, pos.y)
	_chain_moves = moves
	return result


## Normal Sonsuz'da yalnızca tek bir sırayla oynanabilen tepsileri azalt.
## Önce temizleme fırsatını koru, kalan parçalar için birden fazla boşluk ara.
func _flexible_trio(planned: Array, pool: Array[Dictionary]) -> Array:
	if planned.size() != SLOT_COUNT:
		return planned
	# İlerledikçe fazladan aranan boşluk sayısı kademeli azalır.
	var min_fits := clampi(5 - int(maxi(0, current_moves_hint - 63) / 25.0), 1, 5)
	var snap := _board_snapshot()
	var result := planned.duplicate()
	var options: Array[Dictionary] = []
	var changed := false
	for i in SLOT_COUNT:
		var best := _sim_best_move(snap, planned[i])
		if int(best.get("fits", 0)) >= min_fits:
			continue
		if options.is_empty():
			for sh in pool:
				if sh.cells.size() > 3:
					continue
				var move := _sim_best_move(snap, sh)
				if int(move.get("fits", 0)) >= 2:
					options.append({"shape": sh, "lines": int(move.lines), "fits": int(move.fits)})
		var highest := -1
		var replacement: Dictionary = {}
		for option in options:
			var shape: Dictionary = option.shape
			var repeated := 0
			for j in SLOT_COUNT:
				if j != i and result[j].id == shape.id:
					repeated += 1
			if repeated >= 2:
				continue
			var priority: int = (100 if option.fits >= min_fits else 0) + int(option.lines) * 10 + shape.cells.size()
			if priority > highest:
				highest = priority
				replacement = shape
		if not replacement.is_empty() and replacement.id != planned[i].id:
			result[i] = replacement
			changed = true
	if changed:
		var plan := _sim_eval_tray(snap, result)
		if plan.solvable:
			return result
	return planned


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
			"specs": s.get("specs", {}),
			"gem": int(s.get("gem", -1))
		})
	return out


const _SS := preload("res://scripts/SafeSave.gd")

func import_tray_slots(saved_slots: Array) -> void:
	slots = [{}, {}, {}]
	for item_var in saved_slots:
		if typeof(item_var) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = item_var
		var idx: int = _SS.as_int(item, "slot_index", -1)
		if idx < 0 or idx >= SLOT_COUNT:
			continue
		var cells_arr: Array[Vector2i] = []
		var raw_cells: Variant = item.get("cells", [])
		if typeof(raw_cells) == TYPE_ARRAY:
			for pair in raw_cells:
				if typeof(pair) == TYPE_ARRAY and pair.size() >= 2 and typeof(pair[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(pair[1]) in [TYPE_INT, TYPE_FLOAT]:
					cells_arr.append(Vector2i(clampi(int(pair[0]), 0, 4), clampi(int(pair[1]), 0, 4)))
		if cells_arr.is_empty():
			cells_arr.append(Vector2i(0, 0))
		var norm: Array[Vector2i] = PieceLibrary.normalize_cells(cells_arr)
		var b: Vector2i = PieceLibrary.compute_bounds(norm)
		slots[idx] = {
			"id": _SS.as_str(item, "shape_id", "mono_1"),
			"tier": 0,
			"cells": norm,
			"width": b.x,
			"height": b.y,
			"palette_id": _SS.as_str(item, "color", "jade"),
			"rune_id": _SS.as_int(item, "rune_id", 0),
			"special_rune": _SS.as_bool(item, "special_rune", false),
			"specs": item.get("specs", {}) if typeof(item.get("specs", {})) == TYPE_DICTIONARY else {},
			"gem": clampi(_SS.as_int(item, "gem", -1), -1, norm.size() - 1)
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
		var r: Rect2 = _get_slot_rect(i).grow(18.0)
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
	var lift_px: float = maxf(MIN_TOUCH_LIFT_PX + piece_h * 0.5, piece_h * 0.5 + cell_sz * lift_gap)
	return Vector2(0.0, -lift_px) * _drag_lift_t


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
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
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
				_try_begin_drag(st.position, get_global_transform() * st.position, true, st.index)
			accept_event()


func _try_rotate_at(local_pos: Vector2) -> void:
	if not rotate_mode_active or _dragging_slot >= 0 or GameState.get_booster_count("rotate") <= 0:
		return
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

	_chain_moves.clear()
	_reset_clear_hint()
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
		if _is_touch_drag and _drag_touch_index >= 0:
			return
		var mm: InputEventMouseMotion = event
		_update_drag(to_canvas * mm.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _is_touch_drag and _drag_touch_index >= 0 and sd.index != _drag_touch_index:
			# İkinci parmağın sürüklemesi aktif parçayı zıplatmasın
			get_viewport().set_input_as_handled()
			return
		_is_touch_drag = true
		if _drag_touch_index < 0:
			_drag_touch_index = sd.index
		_update_drag(to_canvas * sd.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if _is_touch_drag and _drag_touch_index >= 0:
			return
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_finish_drag(to_canvas * mb.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			# Sürükleme boyunca diğer parmaklar güçlendirici harcayamaz.
			if _is_touch_drag and st.index != _drag_touch_index:
				get_viewport().set_input_as_handled()
		else:
			# Yalnızca sürüklemeyi başlatan parmak kalkınca bırak; ikinci parmak kalkışı sürüklemeyi kesmesin
			if _drag_touch_index >= 0 and st.index != _drag_touch_index:
				get_viewport().set_input_as_handled()
				return
			_finish_drag(to_canvas * st.position)
			get_viewport().set_input_as_handled()


func _try_begin_drag(local_pos: Vector2, global_pos: Vector2, is_touch: bool, touch_index: int = -1) -> void:
	var idx: int = _find_closest_hit_slot(local_pos)
	if idx < 0:
		return
	_dragging_slot = idx
	_is_touch_drag = is_touch
	_drag_touch_index = touch_index if is_touch else -1
	_return_anim_slot = -1
	_last_snap_anchor = Vector2i(-99, -99)
	_last_snap_will_clear = false
	_drag_pointer_global = global_pos
	_grab_pointer_start = global_pos
	# Sıfır gecikmeli anlık kavrama + kısa elastik kalkış
	var reduced: bool = ThemeManager.reduced_motion
	_drag_scale = 1.0 if reduced else 0.80
	_drag_lift_t = 1.0 if reduced else 0.65
	AudioManager.play_pickup()
	_update_drag(global_pos)
	queue_redraw()


func _update_drag(global_pointer: Vector2) -> void:
	_drag_pointer_global = global_pointer
	if grid_board != null and _dragging_slot >= 0:
		var piece: Dictionary = slots[_dragging_slot]
		var hover: Dictionary = grid_board.update_hover_preview(piece, _get_drag_visual_global())
		var is_valid: bool = bool(hover.get("valid", false))
		if is_valid:
			var anc: Vector2i = hover["anchor"]
			var will_clr: bool = (not grid_board.ghost_clear_rows.is_empty()) or (not grid_board.ghost_clear_cols.is_empty())
			if anc != _last_snap_anchor or will_clr != _last_snap_will_clear:
				_last_snap_anchor = anc
				_last_snap_will_clear = will_clr
				AudioManager.play_snap_tick(will_clr)
		else:
			_last_snap_anchor = Vector2i(-99, -99)
			_last_snap_will_clear = false
	queue_redraw()


## Sürükle-bırak olmadan yerleştirme (bot, test ve erişilebilirlik için). Sürükle-bırakla aynı akış.
func place_slot_at(slot_idx: int, anchor: Vector2i) -> Dictionary:
	if grid_board == null or slot_idx < 0 or slot_idx >= SLOT_COUNT or slots[slot_idx].is_empty():
		return {"placed": false}
	var summary: Dictionary = grid_board.place_piece(slots[slot_idx], anchor)
	if bool(summary.get("placed", false)):
		_after_place(slot_idx, summary)
	return summary


func _after_place(slot_idx: int, summary: Dictionary) -> void:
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


func _finish_drag(global_pointer: Vector2) -> void:
	if _dragging_slot < 0:
		return
	_drag_pointer_global = global_pointer
	var slot_idx: int = _dragging_slot
	var piece: Dictionary = slots[slot_idx]
	var visual: Vector2 = _get_drag_visual_global()
	_dragging_slot = -1
	_drag_touch_index = -1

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
		_after_place(slot_idx, summary)
	else:
		# Tepsiye geri bırakıp vazgeçince hata sesi çalmaz; yalnızca tahtada dolu bir yere bırakınca çalar
		var returned_to_tray: bool = get_global_rect().has_point(global_pointer)
		var over_board: bool = grid_board != null and grid_board.get_board_global_rect().grow(16.0).has_point(visual)
		if over_board and not returned_to_tray:
			AudioManager.play_invalid()
		_return_anim_slot = slot_idx
		_return_anim_pos = get_global_transform().affine_inverse() * visual
		_return_anim_t = 0.0
		queue_redraw()


func _refresh_slot_fits() -> void:
	_reset_clear_hint()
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
	var occupied := false
	for i in SLOT_COUNT:
		if not slots[i].is_empty():
			occupied = true
			if _slot_fits[i]:
				return
	if occupied:
		no_moves_remaining.emit()


# Bekleyen oyuncuya çizgi kapatan hamleyi veya ona hazırlık adımını göster.
# Tek sefer hesaplanır. Dokunma, duraklama veya yeni tepsi öneriyi kaldırır.
func _reset_clear_hint() -> void:
	_hint_delay = 0.0
	if not _hint_move.is_empty():
		_hint_move = {}
		queue_redraw()


func _update_clear_hint(delta: float) -> void:
	if grid_board == null or grid_board.scoring_mode != LevelGenerator.MODE_NORMAL_ENDLESS:
		return
	if _dragging_slot >= 0 or _interaction_locked or rotate_mode_active or grid_board.active_booster != "" or not grid_board.tutorial_cells.is_empty():
		_reset_clear_hint()
		return
	if _hint_delay >= 1.25:
		return
	_hint_delay += delta
	if _hint_delay >= 1.25:
		_hint_move = _clear_hint()
		if not _hint_move.is_empty():
			queue_redraw()


func _clear_hint() -> Dictionary:
	var state := _board_snapshot()
	# Oyuncu farklı bir yer seçmiş olabilir. Kalan yolu canlı tahtada doğrula.
	var sim := BoardSim.clone_state(state)
	var setup := {}
	var cleared := 0
	for mv in _chain_moves:
		var piece: Dictionary = slots[mv.slot]
		if piece.is_empty():
			continue
		if piece.id != mv.id or not _sim_fits(sim, piece.cells, mv.x, mv.y):
			setup = {}
			break
		if setup.is_empty():
			setup = {"slot": mv.slot, "anchor": Vector2i(mv.x, mv.y)}
		var gained := _sim_apply(sim, piece.cells, mv.x, mv.y, piece.get("specs", {}))
		if gained > 0 and mv.slot == setup.slot:
			return setup
		cleared += gained
	var best := {}
	var lines := 0
	for i in SLOT_COUNT:
		if slots[i].is_empty():
			continue
		var mv := _sim_best_move(state, slots[i])
		if int(mv.get("lines", 0)) > lines:
			lines = mv.lines
			best = {"slot": i, "anchor": Vector2i(mv.x, mv.y)}
	return setup if best.is_empty() and cleared > 0 else best


func _draw_clear_hint() -> void:
	if _hint_move.is_empty() or _dragging_slot >= 0:
		return
	var i: int = _hint_move.slot
	var anchor: Vector2i = _hint_move.anchor
	if not grid_board.can_place_piece(slots[i], anchor):
		return
	var gold := Color("#FFDF87")
	var slot := _get_slot_rect(i)
	var mark := Vector2(slot.get_center().x, slot.position.y + 7.0)
	draw_polyline(PackedVector2Array([mark + Vector2(-9, 6), mark + Vector2(0, -3), mark + Vector2(9, 6)]), gold, 4.0, true)
	var board_to_local := get_global_transform().affine_inverse() * grid_board.get_global_transform()
	for offset: Vector2i in slots[i].cells:
		var cell := anchor + offset
		var rect := board_to_local * grid_board.get_cell_rect(cell.y, cell.x).grow(-5.0)
		draw_rect(rect, Color(gold, 0.13))
		draw_rect(rect, Color(gold, 0.8), false, 2.5)


func _draw() -> void:
	_draw_clear_hint()
	var td: Dictionary = ThemeManager.get_theme_data()
	var slot_bg: Color = td["card_bg"]
	var slot_border: Color = td["border_gold"] if rotate_mode_active else td["border_stone"]
	var pulse: float = 0.5 + 0.5 * sin(_pulse_acc * 6.0)

	var is_light: bool = ThemeManager.is_light_theme()
	var slot_rim: Color = td["border_gold"] if rotate_mode_active else (Color("#C2B197") if is_light else Color(slot_border.r, slot_border.g, slot_border.b, 0.42))
	var well_fill: Color = Color("#E7DEC9") if is_light else (td["bg_deep"] as Color).lerp(Color("#1A2E4A"), 0.58)
	var well_shadow: Color = Color("#C9BBA3") if is_light else well_fill.darkened(0.32)

	for i in range(SLOT_COUNT):
		var srect: Rect2 = _get_slot_rect(i)
		var rad := 18.0
		# Belirgin, oymalı 3 parça yuvası (tahta dokusuyla uyumlu)
		PieceLibrary._round_rect(self, srect, well_shadow, rad)
		PieceLibrary._round_rect(self, Rect2(srect.position + Vector2(1.5, 3.0), srect.size - Vector2(3.0, 4.5)), well_fill, rad - 1.5)
		var rim_sb := StyleBoxFlat.new()
		rim_sb.draw_center = false
		rim_sb.border_color = Color(slot_rim.r, slot_rim.g, slot_rim.b, 0.85 if rotate_mode_active else 0.55)
		rim_sb.set_border_width_all(2)
		rim_sb.set_corner_radius_all(int(rad))
		rim_sb.anti_aliasing = true
		rim_sb.draw(get_canvas_item(), srect.grow(-0.5))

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
		var s_t: float = _slot_spawn_scales[i]
		if _slot_spawn_delays[i] > 0.0:
			continue
		# Kademeli elastik giriş + hafif aşağıdan yukarı kayma (reduced_motion'da s_t == 1.0)
		var ease_pop: float = 1.0 if s_t >= 1.0 else (1.0 - pow(1.0 - s_t, 3.0))
		var spawn_mult: float = 1.0 if s_t >= 1.0 else (ease_pop + sin(s_t * PI) * 0.08)
		var fit_cell: float = clampf(minf(tray_target_cell, slot_fit_cell), 18.0, tray_target_cell) * spawn_mult

		var draw_center: Vector2 = srect.get_center() + Vector2(0.0, (1.0 - ease_pop) * 24.0)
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
			if idx == int(piece.get("gem", -1)):
				PieceLibrary.draw_gem(self, r.get_center(), tile_sz * 0.32, alpha, pulse)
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
const AWKWARD_ENDLESS_SHAPES: Array = ["plus_5", "u_up", "u_down", "big_t"]


## Grup 13: _plan_tray boyunca aynı tahtadan başlayan yerleştirmelerin önbelleği (bkz. _sim_eval_tray).
var _plan_board: Dictionary = {}
## Testler önbelleği kapatıp aynı sonucu verdiğini doğrular.
var plan_memo_enabled: bool = true
## Ölçüm için: kaç kez tek parça taraması yapıldı (tools/perf_refill.gd okur).
var sim_scan_count: int = 0
var _prefix_memo: Dictionary = {}


func _board_snapshot() -> Dictionary:
	return BoardSim.snapshot_from_board(grid_board)


func _sim_fits(b: Dictionary, sh_cells: Array, ax: int, ay: int) -> bool:
	return BoardSim.can_fit(b, sh_cells, ax, ay)


## Parçayı koyar, ortak BoardSim kurallarıyla temizler; temizlenen çizgi sayısını döndürür.
func _sim_apply(b: Dictionary, sh_cells: Array, ax: int, ay: int, specs: Dictionary = {}) -> int:
	var res: Dictionary = BoardSim.apply_move(b, sh_cells, ax, ay, specs)
	return int(res["lines_count"])


## Parça için en iyi yer: sıfır dizi tahsisiyle (önbellekli PackedInt32Array) çalışır.
## out_list verilirse tüm geçerli konumlar {x, y, lines, score} olarak eklenir (derin arama için).
func _sim_best_move(b: Dictionary, sh: Dictionary, out_list: Variant = null) -> Dictionary:
	sim_scan_count += 1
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
	var fits := 0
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
			fits += 1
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
			if out_list != null:
				(out_list as Array).append({"x": ax, "y": ay, "lines": lines, "score": score})
			if score > best_score:
				best_score = score
				best = {"x": ax, "y": ay, "lines": lines}
	if not best.is_empty():
		best["fits"] = fits
	return best


## Bir 3'lü set: 6 permütasyonla ortak BoardSim üzerinden yerleşebilirliği ve temizleme potansiyelini ölçer.
## Grup 13 (hız): aynı plan içinde aynı tahtadan başlayan ilk 1-2 yerleştirmenin sonucu (_prefix_memo)
## saklanır. Adaylar ve permütasyonlar aynı ön ekleri çok tekrar ettiği için boş tahtada tarama sayısı
## büyük ölçüde düşer. Sonuç birebir aynıdır: aynı durumdan aynı hamle hesaplanır (BoardSim belirlenimci).
func _sim_eval_tray(b: Dictionary, shapes: Array) -> Dictionary:
	var orders: Array = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
	var best: Dictionary = {"solvable": false, "lines": 0, "placed": 0, "moves": []}
	var use_memo: bool = plan_memo_enabled and is_same(b, _plan_board) and shapes.size() == 3
	var keys: Array = []
	if use_memo:
		for sh in shapes:
			if (sh as Dictionary).is_empty():
				use_memo = false
				break
			keys.append(_memo_key(sh))
	for order in orders:
		var sim: Dictionary = {}
		var placed: int = 0
		var lines: int = 0
		var moves: Array = []
		var start_pos: int = 0
		var broken: bool = false
		if use_memo:
			for k in [2, 1]:
				var pk: String = keys[order[0]] if k == 1 else (keys[order[0]] + "|" + keys[order[1]])
				if _prefix_memo.has(pk):
					var m: Dictionary = _prefix_memo[pk]
					sim = BoardSim.clone_state(m["state"])
					placed = int(m["placed"])
					lines = int(m["lines"])
					for j in range((m["moves"] as Array).size()):
						var mv0: Dictionary = (m["moves"] as Array)[j]
						moves.append({"slot": order[j], "x": int(mv0["x"]), "y": int(mv0["y"])})
					broken = bool(m["broken"])
					start_pos = k
					break
		if sim.is_empty():
			sim = BoardSim.clone_state(b)
		if not broken:
			for pos in range(start_pos, order.size()):
				var idx: int = order[pos]
				var sh: Dictionary = shapes[idx]
				if sh.is_empty():
					continue
				var mv: Dictionary = _sim_best_move(sim, sh)
				if mv.is_empty():
					broken = true
				else:
					var specs: Dictionary = sh.get("specs", {}) if typeof(sh.get("specs", {})) == TYPE_DICTIONARY else {}
					lines += _sim_apply(sim, sh["cells"], int(mv["x"]), int(mv["y"]), specs)
					moves.append({"slot": idx, "x": int(mv["x"]), "y": int(mv["y"])})
					placed += 1
				if use_memo and pos < 2:
					var key: String = keys[order[0]] if pos == 0 else (keys[order[0]] + "|" + keys[order[1]])
					if not _prefix_memo.has(key):
						var plain: Array = []
						for mm in moves:
							plain.append({"x": int(mm["x"]), "y": int(mm["y"])})
						_prefix_memo[key] = {"state": BoardSim.clone_state(sim), "placed": placed, "lines": lines, "moves": plain, "broken": broken}
				if broken:
					break
		var solvable: bool = placed == 3
		if (solvable and not bool(best["solvable"])) or (solvable == bool(best["solvable"]) and (placed > int(best["placed"]) or (placed == int(best["placed"]) and lines > int(best["lines"])))):
			best = {"solvable": solvable, "lines": lines, "placed": placed, "moves": moves}
		if solvable and lines >= 1:
			break
	return best


func _memo_key(sh: Dictionary) -> String:
	var specs: Variant = sh.get("specs", {})
	if typeof(specs) == TYPE_DICTIONARY and not (specs as Dictionary).is_empty():
		return str(sh["id"]) + str(specs)
	return str(sh["id"])


## Hızlı arama (her parça için tek en iyi konum) çözüm bulamazsa sınırlı derin arama:
## her parça için en iyi DEEP_TOP_K konum, toplam en fazla DEEP_BUDGET hamle simülasyonu.
## Hızlı arama asla yanlışlıkla "çözülebilir" demez; derin arama sadece kaçırdığı çözümleri bulur.
## Sonuç "search": "greedy" | "deep" (derin aramayla bulundu) | "exhausted" (aday konumlar
## kesilmeden tümü denendi: gerçekten çözümsüz) | "topk" (kesilmiş adaylar denendi) | "budget".
const DEEP_TOP_K: int = 6
const DEEP_BUDGET: int = 260


func _sim_eval_tray_deep(b: Dictionary, shapes: Array, budget: Array = []) -> Dictionary:
	var ev: Dictionary = _sim_eval_tray(b, shapes)
	if bool(ev["solvable"]):
		ev["search"] = "greedy"
		return ev
	if budget.is_empty():
		budget.append(DEEP_BUDGET)
	var truncated: Array = [false]
	var idxs: Array = []
	for i in range(shapes.size()):
		if not (shapes[i] as Dictionary).is_empty():
			idxs.append(i)
	var found: Variant = _deep_search(BoardSim.clone_state(b), shapes, idxs, budget, truncated)
	if found != null:
		var moves: Array = []
		var lines: int = 0
		for m in found:
			lines += int(m["lines"])
			moves.append({"slot": int(m["slot"]), "x": int(m["x"]), "y": int(m["y"])})
		return {"solvable": true, "lines": lines, "placed": moves.size(), "moves": moves, "search": "deep"}
	ev["search"] = "budget" if int(budget[0]) <= 0 else ("topk" if bool(truncated[0]) else "exhausted")
	return ev


func _deep_search(st: Dictionary, shapes: Array, remaining: Array, budget: Array, truncated: Array) -> Variant:
	if remaining.is_empty():
		return []
	var tried_ids: Dictionary = {}
	for k in range(remaining.size()):
		var idx: int = remaining[k]
		var sh: Dictionary = shapes[idx]
		var specs: Dictionary = sh.get("specs", {}) if typeof(sh.get("specs", {})) == TYPE_DICTIONARY else {}
		# Aynı şekil (özelliksiz) bu seviyede bir kez denenir
		var sig: String = str(sh.get("id", "")) + str(specs)
		if tried_ids.has(sig):
			continue
		tried_ids[sig] = true
		var cands: Array = []
		_sim_best_move(st, sh, cands)
		if cands.is_empty():
			continue
		if remaining.size() == 1:
			var c1: Dictionary = cands[0]
			return [{"slot": idx, "x": int(c1["x"]), "y": int(c1["y"]), "lines": int(c1["lines"])}]
		cands.sort_custom(func(a: Dictionary, b2: Dictionary) -> bool: return int(a["score"]) > int(b2["score"]))
		var lim: int = mini(DEEP_TOP_K, cands.size())
		if lim < cands.size():
			truncated[0] = true
		var rest: Array = remaining.duplicate()
		rest.remove_at(k)
		for ci in range(lim):
			if int(budget[0]) <= 0:
				return null
			budget[0] = int(budget[0]) - 1
			var c: Dictionary = cands[ci]
			var st2: Dictionary = BoardSim.clone_state(st)
			var res: Dictionary = BoardSim.apply_move(st2, sh["cells"], int(c["x"]), int(c["y"]), specs)
			var sub: Variant = _deep_search(st2, shapes, rest, budget, truncated)
			if sub != null:
				return [{"slot": idx, "x": int(c["x"]), "y": int(c["y"]), "lines": int(res["lines_count"])}] + (sub as Array)
	return null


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
	var is_special_endless: bool = (grid_board != null and grid_board.scoring_mode == LevelGenerator.MODE_SPECIAL_ENDLESS)
	var ramp: float = clampf(float(current_score_hint) / 8000.0, 0.0, 1.0)
	# Özel Sonsuz geç-oyun baskısı: 8.000 puanda tavana vurmak yerine 32.000 puana / hamleye dek artar
	var late_sp: float = 0.0
	if is_special_endless:
		var score_late: float = clampf((float(current_score_hint) - 8000.0) / 24000.0, 0.0, 1.0)
		var move_late: float = clampf((float(current_moves_hint) - 180.0) / 600.0, 0.0, 1.0)
		late_sp = maxf(score_late, move_late)
	if BIG_SHAPES.has(sid):
		if early_game:
			w *= 0.14 if occupancy < 0.45 else 0.05
		else:
			w *= (lerpf(0.50, 1.45, ramp) + late_sp * 0.45) if occupancy < 0.45 else (lerpf(0.22, 0.55, ramp) + late_sp * 0.20)
	elif n <= 2:
		w *= (1.25 if early_game else (0.55 if occupancy < 0.4 else lerpf(1.6, 0.9, ramp))) * (1.0 - late_sp * 0.30)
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
	_plan_board = b
	_prefix_memo = {}
	var occupancy: float = grid_board.get_occupancy_ratio()
	var is_block_blast: bool = (grid_board.scoring_mode == LevelGenerator.MODE_NORMAL_ENDLESS)
	var in_combo_chain: bool = (grid_board.streak_count >= 1 or grid_board.combo_paused) and current_moves_hint >= int(RAMP_START_MOVES)
	var allow_combo_clearer: bool = (not in_combo_chain) or (not _combo_rescue_piece_given)
	var combo_on: bool = ((grid_board.streak_count >= 1 or grid_board.combo_paused) and allow_combo_clearer) or is_block_blast
	var casual_guard: bool = is_block_blast or (current_score_hint < 2500) or (occupancy > 0.45)

	# Şu an tek başına yerleşebilen ve temizleme yapabilen şekilleri tek geçişte bul
	var clearers: Array = []
	## Grup 12b: tek başına 2+ çizgi temizleyebilen parçalar (çoklu temizleme anı daha sık gelsin)
	var multi_clearers: Array = []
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
		if int(mv["lines"]) >= 2:
			multi_clearers.append(sh)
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
			var c0: Dictionary = _weighted_pick(multi_clearers if (not multi_clearers.is_empty() and t % 3 != 2) else clearers, occupancy, used)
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

	# Hızlı arama hiçbir seti çözemediyse: en çok parçası sığan adayları sınırlı derin aramayla yeniden dene
	# (hızlı arama çözülebilir bir seti kaçırabiliyordu). Ortak bütçe: takılma olmasın.
	var plan_budget: Array = [DEEP_BUDGET]
	if not bool(best_ev["solvable"]) and not best_partial_set.is_empty():
		var deep_ev: Dictionary = _sim_eval_tray_deep(b, best_partial_set, plan_budget)
		if bool(deep_ev["solvable"]):
			best_set = best_partial_set
			best_ev = deep_ev
		elif not best_set.is_empty() and best_set != best_partial_set:
			deep_ev = _sim_eval_tray_deep(b, best_set, plan_budget)
			if bool(deep_ev["solvable"]):
				best_ev = deep_ev
		last_search = str(best_ev.get("search", deep_ev.get("search", "")))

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
			var fev: Dictionary = _sim_eval_tray_deep(b, cand, plan_budget)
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
			"search": str(best_ev.get("search", "greedy")),
		})

	_plan_board = {}
	_prefix_memo = {}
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
