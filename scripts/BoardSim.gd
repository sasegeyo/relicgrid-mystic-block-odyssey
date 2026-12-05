extends RefCounted
## Saf (görsel efekt içermeyen) tahta temizleme ve yerleştirme simülatörü.
## Kullanım: const BoardSim := preload("res://scripts/BoardSim.gd")
## Hem GridBoard (gerçek oyun) hem PieceTray (tepsi planlayıcı) aynı kuralları kullanır:
## - Satır + sütun kesişimleri tek bir kümede birleştirilir (kesişimdeki engel 1 kez hasar alır).
## - Yıldırım (+) bloğu bulunduğu tüm satır ve sütunu tek geçişte temizler.
## - Buzlu blok (FROZEN_RELIC) ice_layers > 1 iken 1 katman kaybeder, <= 1 iken kırılır.
## - Çatlak taş (CRACKED_STONE) doğrudan veya komşu temizlemeyle hamlede en fazla 1 hasar alır.
## - Fever aktifken satır temizlendiğinde en fazla 2 normal blok deterministik sırayla ek temizlenir.


static func snapshot_from_board(board) -> Dictionary:
	var R: int = board.rows
	var C: int = board.cols
	var n: int = R * C
	var act := PackedByteArray()
	var occ := PackedByteArray()
	var obs := PackedByteArray()
	var hp := PackedByteArray()
	var ice := PackedByteArray()
	var lightning := PackedByteArray()
	act.resize(n)
	occ.resize(n)
	obs.resize(n)
	hp.resize(n)
	ice.resize(n)
	lightning.resize(n)
	for r in range(R):
		var row_off: int = r * C
		for c in range(C):
			var idx: int = row_off + c
			var cell: Dictionary = board.cells[r][c]
			act[idx] = 1 if bool(cell["active"]) else 0
			var is_occ: bool = bool(cell["occupied"])
			occ[idx] = 1 if is_occ else 0
			if is_occ:
				obs[idx] = int(cell.get("obstacle", 0))
				hp[idx] = maxi(1, int(cell.get("hp", 1)))
				ice[idx] = maxi(0, int(cell.get("ice_layers", 0)))
				lightning[idx] = 1 if bool(cell.get("lightning", false)) else 0
	return {
		"R": R,
		"C": C,
		"act": act,
		"occ": occ,
		"obs": obs,
		"hp": hp,
		"ice": ice,
		"lightning": lightning,
		"fever_moves_left": board.fever_moves_left,
	}


static func clone_state(b: Dictionary) -> Dictionary:
	return {
		"R": b["R"],
		"C": b["C"],
		"act": b["act"], # değişmez maske
		"occ": (b["occ"] as PackedByteArray).duplicate(),
		"obs": (b["obs"] as PackedByteArray).duplicate(),
		"hp": (b["hp"] as PackedByteArray).duplicate(),
		"ice": (b["ice"] as PackedByteArray).duplicate(),
		"lightning": (b["lightning"] as PackedByteArray).duplicate(),
		"fever_moves_left": int(b.get("fever_moves_left", 0)),
	}


static func can_fit(b: Dictionary, sh_cells: Array, ax: int, ay: int) -> bool:
	var R: int = b["R"]
	var C: int = b["C"]
	var act: PackedByteArray = b["act"]
	var occ: PackedByteArray = b["occ"]
	for off in sh_cells:
		var v: Vector2i = off
		var cx: int = ax + v.x
		var cy: int = ay + v.y
		if cx < 0 or cx >= C or cy < 0 or cy >= R:
			return false
		var idx: int = cy * C + cx
		if act[idx] == 0 or occ[idx] == 1:
			return false
	return true


## Parçayı state içine yerleştirir ve resolve_clears() ile temizleme kurallarını uygular.
static func apply_move(
	state: Dictionary,
	sh_cells: Array,
	ax: int,
	ay: int,
	specs: Dictionary = {}
) -> Dictionary:
	var C: int = state["C"]
	var occ: PackedByteArray = state["occ"]
	var obs: PackedByteArray = state["obs"]
	var hp: PackedByteArray = state["hp"]
	var ice: PackedByteArray = state["ice"]
	var lightning: PackedByteArray = state["lightning"]

	var idx_in_piece: int = 0
	for off in sh_cells:
		var v: Vector2i = off
		var p_idx: int = (ay + v.y) * C + (ax + v.x)
		var obs_t: int = LevelGenerator.ObstacleType.NONE
		var ice_val: int = 0
		var is_lightning: bool = false
		if idx_in_piece == 0 and not specs.is_empty():
			var spec_type: String = str(specs.get("type", ""))
			if spec_type == "ice":
				obs_t = LevelGenerator.ObstacleType.FROZEN_RELIC
				ice_val = maxi(1, int(specs.get("value", 2)))
			elif spec_type == "bomb":
				obs_t = LevelGenerator.ObstacleType.CURSED_SEAL
			elif spec_type == "lightning":
				is_lightning = true
		occ[p_idx] = 1
		obs[p_idx] = obs_t
		hp[p_idx] = 1
		ice[p_idx] = ice_val
		lightning[p_idx] = 1 if is_lightning else 0
		idx_in_piece += 1

	state["occ"] = occ
	state["obs"] = obs
	state["hp"] = hp
	state["ice"] = ice
	state["lightning"] = lightning
	return resolve_clears(state)


## Tahta üzerindeki tamamlanmış satır/sütun temizlemelerini, yıldırım (+) patlamalarını,
## engel hasarlarını, çatlak taş komşu hasarını ve Fever ek temizlemelerini uygular.
## Hem GridBoard.place_piece hem PieceTray simülatörü doğrudan bu fonksiyonu çağırır.
static func resolve_clears(state: Dictionary) -> Dictionary:
	var R: int = state["R"]
	var C: int = state["C"]
	var act: PackedByteArray = state["act"]
	var occ: PackedByteArray = state["occ"]
	var obs: PackedByteArray = state["obs"]
	var hp: PackedByteArray = state["hp"]
	var ice: PackedByteArray = state["ice"]
	var lightning: PackedByteArray = state["lightning"]

	var full_rows: Array[int] = []
	for r in range(R):
		var row_off: int = r * C
		var active_cnt: int = 0
		var all_occ: bool = true
		for c in range(C):
			var idx: int = row_off + c
			if act[idx] == 0:
				continue
			active_cnt += 1
			if occ[idx] == 0:
				all_occ = false
				break
		if active_cnt > 0 and all_occ:
			full_rows.append(r)

	var full_cols: Array[int] = []
	for c in range(C):
		var active_cnt: int = 0
		var all_occ: bool = true
		for r in range(R):
			var idx: int = r * C + c
			if act[idx] == 0:
				continue
			active_cnt += 1
			if occ[idx] == 0:
				all_occ = false
				break
		if active_cnt > 0 and all_occ:
			full_cols.append(c)

	var lines_count: int = full_rows.size() + full_cols.size()
	var lightning_hits: Array[Vector2i] = []
	var cleared_cells: Array[Vector2i] = []
	var damaged_cells: Array[Vector2i] = []
	var neighbor_cleared: Array[Vector2i] = []
	var neighbor_damaged: Array[Vector2i] = []
	var fever_extras: Array[Vector2i] = []
	var obstacles_broken: int = 0
	var obstacles_damaged: int = 0
	var ice_cracked_any: bool = false

	if lines_count > 0:
		# Satır ve sütun hücrelerini tek kümede birleştir (kesişimler 1 kez işlenir)
		var line_cells_map: Dictionary = {}
		for r in full_rows:
			var row_off: int = r * C
			for c in range(C):
				var idx: int = row_off + c
				if act[idx] == 1 and occ[idx] == 1:
					line_cells_map[Vector2i(c, r)] = true
		for c in full_cols:
			for r in range(R):
				var idx: int = r * C + c
				if act[idx] == 1 and occ[idx] == 1:
					line_cells_map[Vector2i(c, r)] = true

		# Sürpriz YILDIRIM bloğu patlarsa bulunduğu hem satırı hem sütunu (+) kapsar
		for coord_v in line_cells_map.keys():
			var lc: Vector2i = coord_v
			if lightning[lc.y * C + lc.x] == 1:
				lightning_hits.append(lc)
		for lc in lightning_hits:
			var lrow_off: int = lc.y * C
			for cc in range(C):
				var idx: int = lrow_off + cc
				if act[idx] == 1 and occ[idx] == 1:
					line_cells_map[Vector2i(cc, lc.y)] = true
			for rr in range(R):
				var idx: int = rr * C + lc.x
				if act[idx] == 1 and occ[idx] == 1:
					line_cells_map[Vector2i(lc.x, rr)] = true

		var cleared_normal_positions: Array[Vector2i] = []
		var handled_cracked: Dictionary = {}

		for coord_var in line_cells_map.keys():
			var coord: Vector2i = coord_var
			var idx: int = coord.y * C + coord.x
			if occ[idx] == 0:
				continue
			var o: int = obs[idx]
			if o == LevelGenerator.ObstacleType.NONE:
				occ[idx] = 0
				obs[idx] = 0
				hp[idx] = 0
				ice[idx] = 0
				lightning[idx] = 0
				cleared_normal_positions.append(coord)
				cleared_cells.append(coord)
			elif o == LevelGenerator.ObstacleType.FROZEN_RELIC:
				var layers: int = ice[idx]
				if layers > 1:
					ice[idx] = layers - 1
					obstacles_damaged += 1
					ice_cracked_any = true
					damaged_cells.append(coord)
				else:
					occ[idx] = 0
					obs[idx] = 0
					hp[idx] = 0
					ice[idx] = 0
					lightning[idx] = 0
					obstacles_broken += 1
					obstacles_damaged += 1
					ice_cracked_any = true
					cleared_normal_positions.append(coord)
					cleared_cells.append(coord)
			elif o == LevelGenerator.ObstacleType.CRACKED_STONE:
				handled_cracked[coord] = true
				var new_hp: int = int(hp[idx]) - 1
				obstacles_damaged += 1
				if new_hp <= 0:
					occ[idx] = 0
					obs[idx] = 0
					hp[idx] = 0
					ice[idx] = 0
					lightning[idx] = 0
					obstacles_broken += 1
					cleared_normal_positions.append(coord)
					cleared_cells.append(coord)
				else:
					hp[idx] = new_hp
					damaged_cells.append(coord)
			elif o == LevelGenerator.ObstacleType.CURSED_SEAL:
				occ[idx] = 0
				obs[idx] = 0
				hp[idx] = 0
				ice[idx] = 0
				lightning[idx] = 0
				obstacles_broken += 1
				cleared_normal_positions.append(coord)
				cleared_cells.append(coord)

		# Komşu çatlak taş hasarı (her çatlak taş hamlede en fazla 1 kez hasar alır)
		var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		for clr_pos in cleared_normal_positions:
			for d in dirs:
				var nb: Vector2i = clr_pos + d
				if nb.x < 0 or nb.x >= C or nb.y < 0 or nb.y >= R or handled_cracked.has(nb):
					continue
				var nidx: int = nb.y * C + nb.x
				if occ[nidx] == 1 and obs[nidx] == LevelGenerator.ObstacleType.CRACKED_STONE:
					handled_cracked[nb] = true
					var nb_hp: int = int(hp[nidx]) - 1
					obstacles_damaged += 1
					if nb_hp <= 0:
						occ[nidx] = 0
						obs[nidx] = 0
						hp[nidx] = 0
						ice[nidx] = 0
						lightning[nidx] = 0
						obstacles_broken += 1
						neighbor_cleared.append(nb)
					else:
						hp[nidx] = nb_hp
						neighbor_damaged.append(nb)

	# Fever aktifken satır temizlendiğinde en fazla 2 normal blok ek temizlenir (deterministik seçim)
	var prev_fever: int = int(state.get("fever_moves_left", 0))
	var was_fever: bool = prev_fever > 0
	if was_fever:
		if lines_count > 0:
			var extras: Array[Vector2i] = []
			for rr in range(R):
				var r_off: int = rr * C
				for cc in range(C):
					var eidx: int = r_off + cc
					if occ[eidx] == 1 and obs[eidx] == LevelGenerator.ObstacleType.NONE:
						extras.append(Vector2i(cc, rr))
			if not extras.is_empty():
				var h: int = 1469598103934665603
				for rr in full_rows:
					h = (h ^ (rr + 17)) * 1099511628211
				for cc in full_cols:
					h = (h ^ (cc + 53)) * 1099511628211
				for ep in extras:
					h = (h ^ (ep.y * C + ep.x + 1)) * 1099511628211
				var frng := RandomNumberGenerator.new()
				frng.seed = h
				var n_pick: int = mini(2, extras.size())
				for k in range(n_pick):
					var pick_i: int = frng.randi_range(k, extras.size() - 1)
					var tmp: Vector2i = extras[k]
					extras[k] = extras[pick_i]
					extras[pick_i] = tmp
					var ep: Vector2i = extras[k]
					var eidx: int = ep.y * C + ep.x
					occ[eidx] = 0
					obs[eidx] = 0
					hp[eidx] = 0
					ice[eidx] = 0
					lightning[eidx] = 0
					fever_extras.append(ep)
		state["fever_moves_left"] = maxi(0, prev_fever - 1)

	state["occ"] = occ
	state["obs"] = obs
	state["hp"] = hp
	state["ice"] = ice
	state["lightning"] = lightning

	return {
		"full_rows": full_rows,
		"full_cols": full_cols,
		"lines_count": lines_count,
		"lightning_hits": lightning_hits,
		"cleared_cells": cleared_cells,
		"damaged_cells": damaged_cells,
		"neighbor_cleared": neighbor_cleared,
		"neighbor_damaged": neighbor_damaged,
		"fever_extras": fever_extras,
		"obstacles_broken": obstacles_broken,
		"obstacles_damaged": obstacles_damaged,
		"ice_cracked_any": ice_cracked_any,
		"was_fever": was_fever,
	}
