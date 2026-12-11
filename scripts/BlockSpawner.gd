class_name BlockSpawner
extends RefCounted
## Block Blast tarzı tahta-farkındalıklı 3'lü parça üreteci (8x8 Normal Sonsuz Mod).
## Özellikler:
##  - 6 permütasyonlu ileri görüş simülasyonu + satır/sütun temizleme (`is_trio_solvable`)
##  - %70+ dolulukta büyük parçaları dinamik filtreleme (anında satır temizleyenler hariç)
##  - %65+ dolulukta kurtarma (rescue) parçası güvenlik ağı
##  - Aynı turda çift büyük parça engelleme ve 25 iterasyonluk ana iş parçacığı bütçesi

const BOARD_SIZE: int = 8
const TRAY_SIZE: int = 3
const MAX_SEARCH_ATTEMPTS: int = 25
const RESCUE_OCCUPANCY_THRESHOLD: float = 0.55
const FILTER_OVERSIZED_THRESHOLD: float = 0.72

## 0..1: 200 hamleden sonra hamle sayısı arttıkça PieceTray ayarlar. Büyük parçaların ağırlığı artar,
## "hemen satır temizleyen" kurtarıcı parçanın verilme olasılığı azalır. Güvenlik ağları (%65 kurtarma, %70 filtre) aynen kalır.
var difficulty: float = 0.0
## 0..1: usta oyun baskısı (400 hamleden sonra yavaşça artar, 2000 hamlede tam; PieceTray.LATE_START_MOVES/LATE_SPAN_MOVES). A/B'den bağımsız.
## Zayıf oyuncu bu hamle sayısına ulaşmaz. Güvenlik ağları kalkmaz, sadece daha geç devreye girer;
## her set yine çözülebilir kalır (is_trio_solvable).
var late_pressure: float = 0.0
## Son üretilen 3'lüde kasıtlı kurtarıcı parça verildi mi (kombo zinciri başına en fazla 1 kurtarıcı için).
var last_trio_used_rescue: bool = false

const PERMUTATIONS: Array[Array] = [
	[0, 1, 2],
	[0, 2, 1],
	[1, 0, 2],
	[1, 2, 0],
	[2, 0, 1],
	[2, 1, 0]
]


class BlockShape extends RefCounted:
	var id: String
	var cells: Array[Vector2i]
	var weight: float
	var is_oversized: bool
	var width: int
	var height: int

	func _init(p_id: String, p_cells: Array[Vector2i], p_weight: float, p_oversized: bool = false) -> void:
		id = p_id
		cells = p_cells
		weight = p_weight
		is_oversized = p_oversized
		var max_x: int = 0
		var max_y: int = 0
		for c: Vector2i in cells:
			max_x = maxi(max_x, c.x)
			max_y = maxi(max_y, c.y)
		width = max_x + 1
		height = max_y + 1


var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _catalog: Array[BlockShape] = []


func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	_build_catalog()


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


func _build_catalog() -> void:
	# RelicGrid PieceLibrary ID'leriyle birebir eşleşen klasik Block Blast şekil havuzu
	_catalog = [
		# Küçük / Kompakt (1x1 ve 1x2 kırıntılar azaltıldı, büyük ve uyumlu bloklar öne çıkarıldı)
		BlockShape.new("mono_1", [Vector2i(0, 0)], 2.5),
		BlockShape.new("duo_h", [Vector2i(0, 0), Vector2i(1, 0)], 3.5),
		BlockShape.new("duo_v", [Vector2i(0, 0), Vector2i(0, 1)], 3.5),
		BlockShape.new("trio_h", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)], 13.0),
		BlockShape.new("trio_v", [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)], 13.0),
		BlockShape.new("corner_tl", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)], 9.5),
		BlockShape.new("corner_tr", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)], 9.5),
		BlockShape.new("corner_bl", [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)], 9.5),
		BlockShape.new("corner_br", [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)], 9.5),
		BlockShape.new("sq_2x2", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)], 16.0),

		# Orta (4 hücreli klasik polyominolar — hızlı puan ve temizleme)
		BlockShape.new("quad_h", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)], 12.0),
		BlockShape.new("quad_v", [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3)], 12.0),
		BlockShape.new("l4_up", [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2)], 10.5),
		BlockShape.new("j4_up", [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 2), Vector2i(1, 2)], 10.5),
		BlockShape.new("l4_right", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1)], 10.5),
		BlockShape.new("j4_left", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1)], 10.5),
		BlockShape.new("t4_up", [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)], 8.0),
		BlockShape.new("t4_down", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1)], 8.0),
		BlockShape.new("z4_h", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1)], 5.0),
		BlockShape.new("s4_h", [Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)], 5.0),

		# Büyük (daha sık ve uyumlu çıkar; %72+ dolulukta anında temizleme yapmıyorsa filtrelenir)
		BlockShape.new("penta_h", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)], 7.5, true),
		BlockShape.new("penta_v", [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3), Vector2i(0, 4)], 7.5, true),
		BlockShape.new("big_l_bl", [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)], 7.5, true),
		BlockShape.new("big_l_br", [Vector2i(2, 0), Vector2i(2, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)], 7.5, true),
		BlockShape.new("big_l_tl", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(0, 2)], 7.5, true),
		BlockShape.new("big_l_tr", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2)], 7.5, true),
		BlockShape.new("rect_2x3", [
			Vector2i(0, 0), Vector2i(1, 0),
			Vector2i(0, 1), Vector2i(1, 1),
			Vector2i(0, 2), Vector2i(1, 2)
		], 8.5, true),
		BlockShape.new("rect_3x2", [
			Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0),
			Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)
		], 8.5, true),
		BlockShape.new("sq_3x3", [
			Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0),
			Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1),
			Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)
		], 7.5, true),
	]


## 8x8 tahta (0=boş, 1=dolu) için 3 çözülebilir BlockShape üretir.
## allow_rescue_boost: false ise kombo zincirinde ikinci kurtarıcı parça enjekte edilmez (%65 doluluk güvenlik ağı hariç).
func generate_trio(board: Array[Array], allow_rescue_boost: bool = true) -> Array[BlockShape]:
	last_trio_used_rescue = false
	var occupancy: float = _get_occupancy(board)
	var dynamic_pool: Array[BlockShape] = _build_dynamic_pool(board, occupancy)
	var rescue_candidates: Array[BlockShape] = []
	## Grup 12b: tek başına 2+ çizgi temizleyen kurtarıcılar öne çıkar (çoklu temizleme daha sık).
	var multi_candidates: Array[BlockShape] = []
	var fittable_candidates: Array[BlockShape] = []

	var min_empty: int = _min_empty_in_any_line(board)
	for shape: BlockShape in dynamic_pool:
		var max_lines: int = _max_lines_if_fits(board, shape, min_empty)
		if max_lines >= 0:
			fittable_candidates.append(shape)
			if max_lines >= 1:
				rescue_candidates.append(shape)
			if max_lines >= 2:
				multi_candidates.append(shape)

	# Tahta dolmaya yakın (%55+) oyuncunun ihtiyacına göre satır temizleyen uyumlu parça verilir;
	# geç oyunda late_pressure arttıkça destek olasılığı kademeli olarak 0'a iner (ani duvar yerine pürüzsüz bitiş).
	var rescue_prob: float = clampf(1.0 - maxf(0.0, (late_pressure - 0.35) / 0.45), 0.0, 1.0)
	var needs_rescue: bool = occupancy > RESCUE_OCCUPANCY_THRESHOLD + 0.15 * late_pressure and not rescue_candidates.is_empty() and _rng.randf() < rescue_prob

	for _attempt: int in range(MAX_SEARCH_ATTEMPTS):
		var candidate: Array[BlockShape] = []
		var used_rescue: bool = false

		if needs_rescue:
			candidate.append(_pick_rescue(rescue_candidates, multi_candidates))
			used_rescue = true
		elif allow_rescue_boost and not rescue_candidates.is_empty() and _rng.randf() < 0.65 - 0.55 * difficulty - 0.30 * late_pressure:
			candidate.append(_pick_rescue(rescue_candidates, multi_candidates))
			used_rescue = true

		var guard: int = 0
		while candidate.size() < TRAY_SIZE and guard < 24:
			guard += 1
			var next_piece: BlockShape = _pick_weighted(dynamic_pool)
			if _violates_duplicate_rule(candidate, next_piece):
				continue
			candidate.append(next_piece)
		while candidate.size() < TRAY_SIZE:
			candidate.append(_pick_weighted(dynamic_pool))

		if is_trio_solvable(board, candidate):
			last_trio_used_rescue = used_rescue
			return candidate

	# Fallback (Game Over yakını): birkaç son çare set dene; is_trio_solvable olanı seç,
	# hiçbiri değilse en az iki parçası sığanı (en çok sığanı) seç.
	var best_fallback: Array[BlockShape] = []
	var best_fit_count: int = -1
	var best_used_rescue: bool = false
	var fit_pool: Array[BlockShape] = fittable_candidates if not fittable_candidates.is_empty() else dynamic_pool

	for _fb_try: int in range(8):
		var fb: Array[BlockShape] = []
		var fb_rescue: bool = false
		if not rescue_candidates.is_empty() and (needs_rescue or allow_rescue_boost):
			fb.append(_pick_weighted(rescue_candidates))
			fb_rescue = true
		else:
			fb.append(_pick_weighted(fit_pool))

		var fb_guard: int = 0
		while fb.size() < TRAY_SIZE and fb_guard < 16:
			fb_guard += 1
			var cand_p: BlockShape = _pick_weighted(fit_pool)
			if _violates_duplicate_rule(fb, cand_p):
				continue
			fb.append(cand_p)
		while fb.size() < TRAY_SIZE:
			fb.append(_pick_weighted(fit_pool))

		if is_trio_solvable(board, fb):
			last_trio_used_rescue = fb_rescue
			return fb

		var fit_cnt: int = _count_fittable_in_trio(board, fb)
		if fit_cnt > best_fit_count:
			best_fit_count = fit_cnt
			best_fallback = fb
			best_used_rescue = fb_rescue

	# Son güvenlik ağı (adil dağıtım kuralı): erken/orta oyunda çözülebilir set varken çözülemeyen set verilmez;
	# geç oyunda (late_pressure > 0.55) kademeli olarak azalıp 0.85'te kapanır.
	var tiny_prob: float = clampf(1.0 - maxf(0.0, (late_pressure - 0.55) / 0.30), 0.0, 1.0)
	if _rng.randf() < tiny_prob:
		var tiny_sets: Array = [["mono_1", "mono_1", "duo_h"], ["mono_1", "mono_1", "duo_v"], ["mono_1", "mono_1", "mono_1"]]
		for ids: Array in tiny_sets:
			var tiny: Array[BlockShape] = []
			for sid in ids:
				var sh: BlockShape = _shape_by_id(str(sid))
				if sh != null:
					tiny.append(sh)
			if tiny.size() == TRAY_SIZE and is_trio_solvable(board, tiny):
				last_trio_used_rescue = false
				return tiny

	last_trio_used_rescue = best_used_rescue
	return best_fallback


func _shape_by_id(shape_id: String) -> BlockShape:
	for sh: BlockShape in _catalog:
		if sh.id == shape_id:
			return sh
	return null


## Kurtarıcı parça: varsa çoğunlukla 2+ çizgi temizleyeninden seçilir.
func _pick_rescue(rescue: Array[BlockShape], multi: Array[BlockShape]) -> BlockShape:
	if not multi.is_empty() and _rng.randf() < 0.6:
		return _pick_weighted(multi)
	return _pick_weighted(rescue)


func _count_fittable_in_trio(board: Array[Array], trio: Array[BlockShape]) -> int:
	var count: int = 0
	for p: BlockShape in trio:
		if p != null and _can_piece_fit_anywhere(board, p):
			count += 1
	return count


func can_any_piece_fit(board: Array[Array], remaining_pieces: Array[BlockShape]) -> bool:
	for piece: BlockShape in remaining_pieces:
		if piece != null and _can_piece_fit_anywhere(board, piece):
			return true
	return false


func is_trio_solvable(board: Array[Array], trio: Array[BlockShape]) -> bool:
	if trio.size() != TRAY_SIZE:
		return false

	for order: Array in PERMUTATIONS:
		var sim_board: Array[Array] = _clone_board(board)
		var all_placed: bool = true

		for idx_var: Variant in order:
			var piece: BlockShape = trio[int(idx_var)]
			var best_move: Dictionary = _find_best_placement(sim_board, piece)
			if best_move.is_empty():
				all_placed = false
				break
			_apply_placement_and_clear(sim_board, piece, best_move["pos"] as Vector2i)

		if all_placed:
			return true

	return false


func _build_dynamic_pool(board: Array[Array], occupancy: float) -> Array[BlockShape]:
	var pool: Array[BlockShape] = []
	var min_empty: int = _min_empty_in_any_line(board)
	for shape: BlockShape in _catalog:
		if occupancy > FILTER_OVERSIZED_THRESHOLD + 0.15 * late_pressure and shape.is_oversized:
			if _max_lines_if_fits(board, shape, min_empty) <= 0:
				continue
		pool.append(shape)
	return pool if not pool.is_empty() else _catalog.duplicate()


func _violates_duplicate_rule(current: Array[BlockShape], candidate: BlockShape) -> bool:
	var same_count: int = 0
	var oversized_same: int = 0
	for p: BlockShape in current:
		if p.id == candidate.id:
			same_count += 1
			if p.is_oversized:
				oversized_same += 1
	return (candidate.is_oversized and oversized_same >= 1) or same_count >= 2


func _pick_weighted(pool: Array[BlockShape]) -> BlockShape:
	var total_weight: float = 0.0
	for s: BlockShape in pool:
		total_weight += _weight_of(s)
	var roll: float = _rng.randf() * total_weight
	for s: BlockShape in pool:
		roll -= _weight_of(s)
		if roll <= 0.0:
			return s
	return pool[pool.size() - 1]


func _weight_of(s: BlockShape) -> float:
	return s.weight * (1.0 + 2.0 * difficulty) * (1.0 + 1.5 * late_pressure) if s.is_oversized else s.weight


func _get_occupancy(board: Array[Array]) -> float:
	var filled: int = 0
	for r: int in range(BOARD_SIZE):
		var row: Array = board[r]
		for c: int in range(BOARD_SIZE):
			if int(row[c]) != 0:
				filled += 1
	return float(filled) / float(BOARD_SIZE * BOARD_SIZE)


func _clone_board(board: Array[Array]) -> Array[Array]:
	var copy: Array[Array] = []
	copy.resize(BOARD_SIZE)
	for r: int in range(BOARD_SIZE):
		copy[r] = board[r].duplicate()
	return copy


func _can_place_at(board: Array[Array], piece: BlockShape, anchor: Vector2i) -> bool:
	for offset: Vector2i in piece.cells:
		var x: int = anchor.x + offset.x
		var y: int = anchor.y + offset.y
		if x < 0 or x >= BOARD_SIZE or y < 0 or y >= BOARD_SIZE:
			return false
		if int(board[y][x]) != 0:
			return false
	return true


func _can_piece_fit_anywhere(board: Array[Array], piece: BlockShape) -> bool:
	for y: int in range(BOARD_SIZE - piece.height + 1):
		for x: int in range(BOARD_SIZE - piece.width + 1):
			if _can_place_at(board, piece, Vector2i(x, y)):
				return true
	return false


## Hız (Grup 5. tur, sonuç birebir aynı): bir satır/sütunu bitirmek için o çizgideki boş hücre sayısı kadar
## parça hücresi gerekir. En boş olmayan çizgide bile boşluk parçadan fazlaysa hiçbir yerleşim çizgi temizleyemez:
## pahalı çizgi sayımı atlanır (lines = 0), komşuluk puanı yine hesaplanır.
func _min_empty_in_any_line(board: Array[Array]) -> int:
	var min_empty: int = BOARD_SIZE
	var col_empty: Array[int] = []
	col_empty.resize(BOARD_SIZE)
	col_empty.fill(0)
	for r: int in range(BOARD_SIZE):
		var row: Array = board[r]
		var row_empty: int = 0
		for c: int in range(BOARD_SIZE):
			if int(row[c]) == 0:
				row_empty += 1
				col_empty[c] += 1
		min_empty = mini(min_empty, row_empty)
	for c: int in range(BOARD_SIZE):
		min_empty = mini(min_empty, col_empty[c])
	return min_empty


## -1: parça hiçbir yere sığmaz. Aksi halde tek yerleşimle temizlenebilecek en çok çizgi (2'de durur;
## çağıranlar yalnızca >=1 ve >=2 eşiklerine bakar). _find_best_placement'ın "lines" değeriyle aynı eşik sonucunu verir.
func _max_lines_if_fits(board: Array[Array], piece: BlockShape, min_empty: int) -> int:
	var can_clear: bool = min_empty <= piece.cells.size()
	var best: int = -1
	for y: int in range(BOARD_SIZE - piece.height + 1):
		for x: int in range(BOARD_SIZE - piece.width + 1):
			var anchor := Vector2i(x, y)
			if not _can_place_at(board, piece, anchor):
				continue
			if not can_clear:
				return 0
			best = maxi(best, _count_cleared_lines_if_placed(board, piece, anchor))
			if best >= 2:
				return best
	return best


func _find_best_placement(board: Array[Array], piece: BlockShape) -> Dictionary:
	var best_score: int = -1
	var best_result: Dictionary = {}
	var can_clear: bool = _min_empty_in_any_line(board) <= piece.cells.size()

	for y: int in range(BOARD_SIZE - piece.height + 1):
		for x: int in range(BOARD_SIZE - piece.width + 1):
			var anchor := Vector2i(x, y)
			if not _can_place_at(board, piece, anchor):
				continue

			var lines: int = _count_cleared_lines_if_placed(board, piece, anchor) if can_clear else 0
			var contacts: int = _count_neighbor_contacts(board, piece, anchor)
			var score: int = lines * 1000 + contacts

			if score > best_score:
				best_score = score
				best_result = {"pos": anchor, "lines": lines}

	return best_result


func _count_cleared_lines_if_placed(board: Array[Array], piece: BlockShape, anchor: Vector2i) -> int:
	var placed_map: Dictionary = {}
	var rows_touched: Dictionary = {}
	var cols_touched: Dictionary = {}
	for offset: Vector2i in piece.cells:
		var p := Vector2i(anchor.x + offset.x, anchor.y + offset.y)
		placed_map[p] = true
		rows_touched[p.y] = true
		cols_touched[p.x] = true

	var cleared: int = 0
	for r_var: Variant in rows_touched.keys():
		var r: int = int(r_var)
		var full_row: bool = true
		for c: int in range(BOARD_SIZE):
			if int(board[r][c]) == 0 and not placed_map.has(Vector2i(c, r)):
				full_row = false
				break
		if full_row:
			cleared += 1

	for c_var: Variant in cols_touched.keys():
		var c: int = int(c_var)
		var full_col: bool = true
		for r: int in range(BOARD_SIZE):
			if int(board[r][c]) == 0 and not placed_map.has(Vector2i(c, r)):
				full_col = false
				break
		if full_col:
			cleared += 1

	return cleared


func _count_neighbor_contacts(board: Array[Array], piece: BlockShape, anchor: Vector2i) -> int:
	var contacts: int = 0
	for offset: Vector2i in piece.cells:
		var x: int = anchor.x + offset.x
		var y: int = anchor.y + offset.y
		if x == 0 or int(board[y][x - 1]) != 0:
			contacts += 1
		if x == BOARD_SIZE - 1 or int(board[y][x + 1]) != 0:
			contacts += 1
		if y == 0 or int(board[y - 1][x]) != 0:
			contacts += 1
		if y == BOARD_SIZE - 1 or int(board[y + 1][x]) != 0:
			contacts += 1
	return contacts


func _apply_placement_and_clear(sim_board: Array[Array], piece: BlockShape, anchor: Vector2i) -> int:
	for offset: Vector2i in piece.cells:
		sim_board[anchor.y + offset.y][anchor.x + offset.x] = 1

	var full_rows: Array[int] = []
	var full_cols: Array[int] = []

	for r: int in range(BOARD_SIZE):
		var row_ok: bool = true
		for c: int in range(BOARD_SIZE):
			if int(sim_board[r][c]) == 0:
				row_ok = false
				break
		if row_ok:
			full_rows.append(r)

	for c: int in range(BOARD_SIZE):
		var col_ok: bool = true
		for r: int in range(BOARD_SIZE):
			if int(sim_board[r][c]) == 0:
				col_ok = false
				break
		if col_ok:
			full_cols.append(c)

	for r: int in full_rows:
		for c: int in range(BOARD_SIZE):
			sim_board[r][c] = 0
	for c: int in full_cols:
		for r: int in range(BOARD_SIZE):
			sim_board[r][c] = 0

	return full_rows.size() + full_cols.size()
