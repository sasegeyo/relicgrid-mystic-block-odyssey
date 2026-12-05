extends SceneTree
## Grup 6 (Adil oynanış ve doğru simülasyon) doğrulama testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/test_group6.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _make_cell(active: bool, occupied: bool = false, obs: int = 0, hp: int = 1, ice: int = 0, lightning: bool = false) -> Dictionary:
	return {
		"active": active,
		"occupied": occupied,
		"obstacle": obs,
		"hp": hp if occupied else 0,
		"max_hp": maxi(1, hp) if occupied else 1,
		"ice_layers": ice if occupied else 0,
		"curse_timer": 8 if (occupied and obs == 3) else 0,
		"curse_max": 8,
		"skip_next_tick": true if (occupied and obs == 3) else false,
		"palette_id": "relic_stone" if obs == 1 else "jade",
		"rune_id": 0,
		"special_rune": false,
		"lightning": lightning if occupied else false,
		"pop_t": 1.0,
		"flash_t": 0.0,
	}


func _compare_sim_and_board(sim: Dictionary, board) -> String:
	var R: int = board.rows
	var C: int = board.cols
	var occ: PackedByteArray = sim["occ"]
	var obs: PackedByteArray = sim["obs"]
	var hp: PackedByteArray = sim["hp"]
	var ice: PackedByteArray = sim["ice"]
	var light: PackedByteArray = sim["lightning"]
	for r in range(R):
		for c in range(C):
			var idx: int = r * C + c
			var cell: Dictionary = board.cells[r][c]
			var b_occ: bool = bool(cell["occupied"])
			var s_occ: bool = occ[idx] == 1
			if b_occ != s_occ:
				return "occ mismatch at (%d,%d): sim=%s board=%s" % [c, r, str(s_occ), str(b_occ)]
			if b_occ:
				var b_obs: int = int(cell["obstacle"])
				if b_obs != int(obs[idx]):
					return "obs mismatch at (%d,%d): sim=%d board=%d" % [c, r, int(obs[idx]), b_obs]
				if b_obs == 1 and int(cell["hp"]) != int(hp[idx]):
					return "hp mismatch at (%d,%d): sim=%d board=%d" % [c, r, int(hp[idx]), int(cell["hp"])]
				if b_obs == 2 and int(cell["ice_layers"]) != int(ice[idx]):
					return "ice mismatch at (%d,%d): sim=%d board=%d" % [c, r, int(ice[idx]), int(cell["ice_layers"])]
				var b_lt: bool = bool(cell.get("lightning", false))
				if b_lt != (light[idx] == 1):
					return "lightning mismatch at (%d,%d)" % [c, r]
	return ""


func _run() -> void:
	var gs = root.get_node("GameState")
	var bsm = root.get_node("BoardSaveManager")
	var dq = root.get_node("DailyQuests")
	var an = root.get_node("AnalyticsManager")
	var tm = root.get_node("ThemeManager")
	var BoardSim := load("res://scripts/BoardSim.gd")
	var GridBoardCls := load("res://scripts/GridBoard.gd")
	var PieceTrayCls := load("res://scripts/PieceTray.gd")
	var LevelGeneratorCls := load("res://scripts/LevelGenerator.gd")
	var PieceLibraryCls := load("res://scripts/PieceLibrary.gd")
	var SafeSaveCls := load("res://scripts/SafeSave.gd")
	var LocaleDataCls := load("res://scripts/LocaleData.gd")
	var GameScenePacked: PackedScene = load("res://scenes/GameScene.tscn")

	tm.lang = "tr"
	an.consent_granted = true
	an.has_consent_decision = true

	var board = GridBoardCls.new()
	root.add_child(board)
	var tray = PieceTrayCls.new()
	root.add_child(tray)

	var all_shapes: Array = PieceLibraryCls.get_all_shapes()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260606

	# =========================================================================
	# 1) Simülatör == gerçek GridBoard: 520 rastgele durum + hamle
	# =========================================================================
	var sim_mismatches: int = 0
	var first_mismatch: String = ""
	var total_cases: int = 520
	var tested_cases: int = 0
	var arch_list: Array[int] = [
		LevelGeneratorCls.ArchType.CLASSIC_8X8,
		LevelGeneratorCls.ArchType.OCTAGON_SANCTUM,
		LevelGeneratorCls.ArchType.GRAND_9X9,
		LevelGeneratorCls.ArchType.COURTYARD_RING,
	]

	for case_i in range(total_cases):
		var arch: int = arch_list[case_i % arch_list.size()]
		var arch_data: Dictionary = LevelGeneratorCls.build_architecture_mask(arch)
		var cfg: Dictionary = {
			"rows": arch_data["rows"],
			"cols": arch_data["cols"],
			"active_mask": arch_data["mask"],
			"initial_cells": [],
			"scoring_mode": "standard",
			"spawn_dynamic": false,
		}
		board.setup_from_level(cfg)
		# Rastgele doluluk + engeller + yıldırım + Fever
		var fill_prob: float = rng.randf_range(0.35, 0.80)
		for r in range(board.rows):
			for c in range(board.cols):
				if not bool(board.cells[r][c]["active"]):
					continue
				if rng.randf() < fill_prob:
					var roll: float = rng.randf()
					var obs_t: int = LevelGeneratorCls.ObstacleType.NONE
					var hp_v: int = 1
					var ice_v: int = 0
					var lt_v: bool = false
					if roll < 0.14:
						obs_t = LevelGeneratorCls.ObstacleType.CRACKED_STONE
						hp_v = rng.randi_range(1, 2)
					elif roll < 0.26:
						obs_t = LevelGeneratorCls.ObstacleType.FROZEN_RELIC
						ice_v = rng.randi_range(1, 2)
					elif roll < 0.32:
						obs_t = LevelGeneratorCls.ObstacleType.CURSED_SEAL
					elif roll < 0.42:
						lt_v = true
					board.cells[r][c] = _make_cell(true, true, obs_t, hp_v, ice_v, lt_v)
		# Her 3 vakada bir satır veya sütunu temizlemeye 1 boşluk kala hazırla (bol temizleme testi!)
		if case_i % 3 == 0:
			var target_r: int = rng.randi_range(0, board.rows - 1)
			var empty_c: int = -1
			for c in range(board.cols):
				if bool(board.cells[target_r][c]["active"]):
					if empty_c < 0:
						empty_c = c
						board.cells[target_r][c] = _make_cell(true, false)
					elif not bool(board.cells[target_r][c]["occupied"]):
						board.cells[target_r][c] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.NONE, 1, 0, rng.randf() < 0.2)
		if case_i % 4 == 0:
			board.fever_moves_left = rng.randi_range(1, 3)
			board.fever_charge = float(board.fever_moves_left) / 5.0
		else:
			board.fever_moves_left = 0
			board.fever_charge = 0.0

		# Geçerli bir parça ve yerleştirme bul
		var chosen_piece: Dictionary = {}
		var chosen_anchor := Vector2i(-1, -1)
		for _attempt in range(12):
			var sh: Dictionary = all_shapes[rng.randi_range(0, all_shapes.size() - 1)]
			var specs: Dictionary = {}
			var sr: float = rng.randf()
			if sr < 0.15:
				specs = {"type": "lightning"}
			elif sr < 0.25:
				specs = {"type": "ice", "value": 2}
			elif sr < 0.32:
				specs = {"type": "bomb", "value": 8}
			var p: Dictionary = PieceLibraryCls.create_piece_instance(sh, rng, false, specs)
			var w: int = int(p["width"])
			var h: int = int(p["height"])
			var valid_anchors: Array[Vector2i] = []
			for rr in range(board.rows - h + 1):
				for cc in range(board.cols - w + 1):
					var anc := Vector2i(cc, rr)
					if board.can_place_piece(p, anc):
						valid_anchors.append(anc)
			if not valid_anchors.is_empty():
				chosen_piece = p
				chosen_anchor = valid_anchors[rng.randi_range(0, valid_anchors.size() - 1)]
				break
		if chosen_piece.is_empty():
			continue

		tested_cases += 1
		var was_fever_before: bool = board.fever_moves_left > 0
		var snap: Dictionary = BoardSim.snapshot_from_board(board)
		var sim_res: Dictionary = BoardSim.apply_move(
			snap,
			chosen_piece["cells"],
			chosen_anchor.x,
			chosen_anchor.y,
			chosen_piece.get("specs", {})
		)
		var board_res: Dictionary = board.place_piece(chosen_piece, chosen_anchor)

		var err: String = ""
		if int(sim_res["lines_count"]) != int(board_res["lines_cleared"]):
			err = "lines_cleared mismatch: sim=%d board=%d" % [int(sim_res["lines_count"]), int(board_res["lines_cleared"])]
		elif was_fever_before and int(snap["fever_moves_left"]) != board.fever_moves_left:
			err = "fever_moves_left mismatch: sim=%d board=%d" % [int(snap["fever_moves_left"]), board.fever_moves_left]
		else:
			err = _compare_sim_and_board(snap, board)
		if err != "":
			sim_mismatches += 1
			if first_mismatch == "":
				first_mismatch = "case #%d: %s" % [case_i, err]

	_assert(tested_cases >= 500, "Simülatör parity testi en az 500 durumda çalıştı (%d)" % tested_cases)
	_assert(sim_mismatches == 0, "Simülatör == GridBoard tüm rastgele durumlarda birebir aynı (%d uyumsuzluk%s)" % [sim_mismatches, ": " + first_mismatch if first_mismatch != "" else ""])

	# =========================================================================
	# 2) Satır + sütun kesişiminde engel yalnızca BİR kez hasar alır
	# =========================================================================
	var mask8: Dictionary = LevelGeneratorCls.build_architecture_mask(LevelGeneratorCls.ArchType.CLASSIC_8X8)
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	# Satır 2 ve Sütun 3'ü doldur, (3,2) kesişimine 2-HP çatlak taş koy, (0,2) ve (3,0) boş bırak -> ama (3,2) dolu, (2,2) boş değil:
	# Daha temiz: (3,2) = 2-HP CRACKED_STONE; satır 2'nin geri kalanı (c!=0) dolu, sütun 3'ün geri kalanı (r!=0) dolu;
	# (0,2) boş ve (3,0) boş değil -> tek parça ile hem satır 2 hem sütun 3'ü tamamlamak için (3,3) boş bırakıp 1x1 koyalım!
	for c in range(8):
		board.cells[2][c] = _make_cell(true, true)
	for r in range(8):
		board.cells[r][3] = _make_cell(true, true)
	board.cells[2][3] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.CRACKED_STONE, 2, 0, false)
	# (2,2) ve (3,3) yerine: satır 2'de (2,2) boş, sütun 3'te (3,3) boş -> L/diag yerine (4,2) boş, (3,3) boş değil;
	# Satır 2 ve Sütun 3'ün ikisini birden tamamlamak için kesişim (3,2) dışında (4,2) ve (3,4) değil,
	# kesişim hücresi (3,2) zaten 2-HP taş, o yüzden 2x2'lik bir parçanın 2 hücresiyle (4,2) ve (3,1)'i doldurabiliriz:
	# Daha basiti: 3x2 parça veya satır 2'de (2,2) boş, sütun 3'te (3,1) boş -> l2_tr / diag yerine sq_2x2 ile (2,1),(3,1),(2,2),(3,2) olmaz çünkü (3,2) dolu.
	# En temiz: satır 2'de (4,2) boş, sütun 3'te (3,3) boş -> (4,2) ve (3,3) iki hücreli diag_2_b ile dolar!
	board.cells[2][4] = _make_cell(true, false)
	board.cells[3][3] = _make_cell(true, false)
	# (4,2) ve (3,3) -> offset (1,0) ve (0,1) at anchor (3,2):
	var cross_piece: Dictionary = {
		"id": "test_cross", "tier": 0,
		"cells": [Vector2i(1, 0), Vector2i(0, 1)],
		"width": 2, "height": 2, "palette_id": "jade", "rune_id": 0, "special_rune": false, "specs": {}
	}
	var snap_cross: Dictionary = BoardSim.snapshot_from_board(board)
	var sim_cross: Dictionary = BoardSim.apply_move(snap_cross, cross_piece["cells"], 3, 2)
	var res_cross: Dictionary = board.place_piece(cross_piece, Vector2i(3, 2))
	_assert(int(res_cross["lines_cleared"]) == 2 and int(sim_cross["lines_count"]) == 2, "Kesişim testi: 2 çizgi (1 satır + 1 sütun) temizlendi")
	_assert(bool(board.cells[2][3]["occupied"]) and int(board.cells[2][3]["hp"]) == 1, "Kesişimdeki 2-HP çatlak taş yalnızca 1 hasar aldı (hp=1)")
	_assert(snap_cross["occ"][2 * 8 + 3] == 1 and int(snap_cross["hp"][2 * 8 + 3]) == 1, "Simülatörde kesişimdeki 2-HP çatlak taş yalnızca 1 hasar aldı (hp=1)")

	# Kesişimdeki 2 katmanlı buzlu blok da yalnızca 1 katman kaybeder
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	for c in range(8):
		board.cells[2][c] = _make_cell(true, true)
	for r in range(8):
		board.cells[r][3] = _make_cell(true, true)
	board.cells[2][3] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.FROZEN_RELIC, 1, 2, false)
	board.cells[2][4] = _make_cell(true, false)
	board.cells[3][3] = _make_cell(true, false)
	var snap_ice: Dictionary = BoardSim.snapshot_from_board(board)
	BoardSim.apply_move(snap_ice, cross_piece["cells"], 3, 2)
	board.place_piece(cross_piece, Vector2i(3, 2))
	_assert(bool(board.cells[2][3]["occupied"]) and int(board.cells[2][3]["ice_layers"]) == 1, "Kesişimdeki 2-katman buzlu blok yalnızca 1 katman kaybetti (ice=1)")
	_assert(snap_ice["occ"][2 * 8 + 3] == 1 and int(snap_ice["ice"][2 * 8 + 3]) == 1, "Simülatörde kesişimdeki buzlu blok yalnızca 1 katman kaybetti (ice=1)")

	# =========================================================================
	# 3) "Çözülebilir" diye işaretlenen her set gerçek GridBoard'da oynanabiliyor
	#    + Çözülemez tahtada en çok sığan seçilir ve unsolvable_tray loglanır
	# =========================================================================
	var solvable_checked: int = 0
	var solvable_failed: int = 0
	var modes_to_test: Array = [
		{"scoring_mode": "standard", "special": false, "arch": LevelGeneratorCls.ArchType.OCTAGON_SANCTUM},
		{"scoring_mode": LevelGeneratorCls.MODE_SPECIAL_ENDLESS, "special": true, "arch": LevelGeneratorCls.ArchType.CLASSIC_8X8},
		{"scoring_mode": LevelGeneratorCls.MODE_NORMAL_ENDLESS, "special": false, "arch": LevelGeneratorCls.ArchType.CLASSIC_8X8},
	]
	for m_cfg in modes_to_test:
		var a_data: Dictionary = LevelGeneratorCls.build_architecture_mask(int(m_cfg["arch"]))
		for trial in range(15):
			board.setup_from_level({
				"rows": a_data["rows"], "cols": a_data["cols"],
				"active_mask": a_data["mask"], "initial_cells": [],
				"scoring_mode": str(m_cfg["scoring_mode"]),
				"spawn_dynamic": false,
			})
			var occ_rate: float = rng.randf_range(0.25, 0.72)
			for r in range(board.rows):
				for c in range(board.cols):
					if bool(board.cells[r][c]["active"]) and rng.randf() < occ_rate:
						var obs_t: int = LevelGeneratorCls.ObstacleType.NONE
						var hp_v: int = 1
						var ice_v: int = 0
						if str(m_cfg["scoring_mode"]) != LevelGeneratorCls.MODE_NORMAL_ENDLESS:
							var ro: float = rng.randf()
							if ro < 0.15:
								obs_t = LevelGeneratorCls.ObstacleType.CRACKED_STONE
								hp_v = rng.randi_range(1, 2)
							elif ro < 0.25:
								obs_t = LevelGeneratorCls.ObstacleType.FROZEN_RELIC
								ice_v = rng.randi_range(1, 2)
						board.cells[r][c] = _make_cell(true, true, obs_t, hp_v, ice_v, false)
			tray.setup_tray(board, 7000 + trial * 31, 2, bool(m_cfg["special"]), true)
			tray.refill_tray(true)
			if tray.last_plan_solvable:
				solvable_checked += 1
				var moves: Array = tray.last_plan_moves
				if moves.size() != 3:
					solvable_failed += 1
					continue
				var ok_seq: bool = true
				for mv in moves:
					var slot_i: int = int(mv["slot"])
					var res_p: Dictionary = board.place_piece(tray.slots[slot_i], Vector2i(int(mv["x"]), int(mv["y"])))
					if not bool(res_p.get("placed", false)):
						ok_seq = false
						break
				if not ok_seq:
					solvable_failed += 1

	_assert(solvable_checked >= 25, "Çözülebilir tepsi doğrulaması en az 25 sette çalıştı (%d)" % solvable_checked)
	_assert(solvable_failed == 0, "Çözülebilir işaretlenen tüm setler gerçek GridBoard'da oynanabildi (%d hata)" % solvable_failed)

	# Çözülemez tahta testi: yalnızca 1 adet 2'lik yatay yuva ((0,0)-(1,0)) açık, geri kalan tüm hücreler 2-HP taş;
	# havuzda yalnızca >=2 hücreli parçalar varken en fazla 1 parça sığar -> solvable=false, en çok sığan seçilir, unsolvable_tray loglanır.
	an.milestones.erase("unsolvable_tray")
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	for r in range(8):
		for c in range(8):
			board.cells[r][c] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.CRACKED_STONE, 2, 0, false)
	board.cells[0][0] = _make_cell(true, false)
	board.cells[0][1] = _make_cell(true, false)
	board.cells[0][5] = _make_cell(true, false) # satır 0 tamamlanamasın diye 1 ekstra tekil boşluk
	board.cells[5][0] = _make_cell(true, false) # sütun 0 tamamlanamasın diye
	board.cells[7][1] = _make_cell(true, false) # sütun 1 tamamlanamasın diye (diyagonal de oluşmasın)
	tray.setup_tray(board, 9999, 2, false, true)
	var no_mono_pool: Array[Dictionary] = []
	for sh in all_shapes:
		if (sh["cells"] as Array).size() >= 2:
			no_mono_pool.append(sh)
	var unsolvable_set: Array = tray._plan_tray(no_mono_pool, false)
	_assert(tray.last_plan_solvable == false, "Çözülemez tahta solvable=false olarak işaretlendi")
	var fit_in_unsolvable: int = 0
	for sh in unsolvable_set:
		if board.can_piece_fit_anywhere(sh):
			fit_in_unsolvable += 1
	_assert(fit_in_unsolvable >= 1, "Çözülemez tahtada yine de en çok parçası sığan set seçildi (sığan=%d)" % fit_in_unsolvable)
	_assert(an.milestones.has("unsolvable_tray"), "Çözülemez tepsi analitiğe unsolvable_tray olayı olarak yazıldı")

	# =========================================================================
	# 4) Kombo duraklama/kopma, kombo kurtarma kuralı, Fever, yıldırım, çatlak taş
	# =========================================================================
	var mono_piece: Dictionary = PieceLibraryCls.create_piece_instance(PieceLibraryCls.get_shape_by_id("mono_1"), rng)

	# 4a) Kombo duraklama -> ilk taş temizlerse kurtulur -> ikinci kez duraklayamaz, kopar
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	board.streak_count = 3 # COMBO_PAUSE_MIN
	board.round_had_clear = false
	board.round_moves = 3
	board.combo_paused = false
	board.combo_rescue_used = false
	board.end_round()
	_assert(board.combo_paused == true and board.streak_count == 3, "Kombo: temizlemesiz tur sonunda duraklar (streak=3 korundu)")

	# Sonraki turun ilk taşı satır 0'ı temizlesin -> kombo kurtulur!
	for c in range(1, 8):
		board.cells[0][c] = _make_cell(true, true)
	var rescue_res: Dictionary = board.place_piece(mono_piece, Vector2i(0, 0))
	_assert(bool(rescue_res["combo_rescued"]) == true and board.combo_paused == false and board.combo_rescue_used == true and board.streak_count == 4, "Kombo: sonraki turun ilk taşı temizleyince kurtuldu (streak=4, rescue_used=true)")

	# Aynı zincirde bir daha temizlemesiz tur olursa bu kez duraklamadan kopar
	board.round_had_clear = false
	board.round_moves = 3
	board.end_round()
	_assert(board.streak_count == 0 and board.combo_paused == false and board.combo_rescue_used == false, "Kombo: kurtarma hakkı kullanıldıktan sonra ikinci boş turda koptu")

	# Duraklamış kombo: yeni turun ilk taşı temizlemezse hemen kopar
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	board.streak_count = 4
	board.round_had_clear = false
	board.end_round()
	_assert(board.combo_paused == true, "Kombo: duraklama aktif")
	var miss_res: Dictionary = board.place_piece(mono_piece, Vector2i(0, 0))
	_assert(bool(miss_res["combo_lost"]) == true and board.streak_count == 0 and board.combo_paused == false, "Kombo: duraklamışken ilk taş temizlemezse hemen koptu")

	# 4b) Kombo kurtarıcı parça kuralı (200 hamleden sonra zincir başına en fazla 1)
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	for c in range(1, 8):
		board.cells[0][c] = _make_cell(true, true)
	tray.setup_tray(board, 1234, 2, false, true)
	board.streak_count = 2
	tray.current_moves_hint = 250 # > RAMP_START_MOVES (200)
	tray._combo_rescue_piece_given = false
	tray.refill_tray()
	_assert(tray._combo_rescue_piece_given == true, "Kombo kurtarıcı kuralı: 200+ hamlede ilk kurtarıcı verildi")
	board.streak_count = 0
	board.combo_paused = false
	tray.refill_tray()
	_assert(tray._combo_rescue_piece_given == false, "Kombo kurtarıcı kuralı: kombo kopunca hak sıfırlandı")

	# 4c) Fever sırasında ek blok temizleme + sayaç azalması (engellere dokunmaz)
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	for c in range(1, 8):
		board.cells[0][c] = _make_cell(true, true)
	board.cells[4][4] = _make_cell(true, true)
	board.cells[5][5] = _make_cell(true, true)
	board.cells[6][6] = _make_cell(true, true)
	board.cells[7][7] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.CRACKED_STONE, 2, 0, false)
	board.fever_moves_left = 3
	board.fever_charge = 0.6
	board.place_piece(mono_piece, Vector2i(0, 0))
	var normal_left: int = 0
	for p in [Vector2i(4, 4), Vector2i(5, 5), Vector2i(6, 6)]:
		if bool(board.cells[p.y][p.x]["occupied"]):
			normal_left += 1
	_assert(normal_left == 1, "Fever: satır temizlemede tam 2 normal ek blok temizlendi (kalan normal=1)")
	_assert(bool(board.cells[7][7]["occupied"]) and int(board.cells[7][7]["hp"]) == 2, "Fever: ek temizleme engellere dokunmadı")
	_assert(board.fever_moves_left == 2, "Fever: sayaç 3 -> 2 azaldı")

	# 4d) Yıldırım (+) çapraz temizleme
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	for c in range(1, 8):
		board.cells[0][c] = _make_cell(true, true)
	board.cells[0][4] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.NONE, 1, 0, true) # yıldırım
	board.cells[5][4] = _make_cell(true, true) # aynı sütunda normal blok
	board.cells[6][4] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.CRACKED_STONE, 2, 0, false) # aynı sütunda 2-HP taş
	board.place_piece(mono_piece, Vector2i(0, 0))
	_assert(not bool(board.cells[5][4]["occupied"]), "Yıldırım: aynı sütundaki normal blok temizlendi")
	_assert(bool(board.cells[6][4]["occupied"]) and int(board.cells[6][4]["hp"]) == 1, "Yıldırım: aynı sütundaki 2-HP taş 1 hasar aldı (hp=1)")

	# 4e) Çatlak taş komşu hasarı
	board.setup_from_level({"rows": 8, "cols": 8, "active_mask": mask8["mask"], "initial_cells": [], "scoring_mode": "standard"})
	for c in range(1, 8):
		board.cells[0][c] = _make_cell(true, true)
	board.cells[1][2] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.CRACKED_STONE, 1, 0, false) # 1-HP komşu
	board.cells[1][5] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.CRACKED_STONE, 2, 0, false) # 2-HP komşu
	board.cells[3][5] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.CRACKED_STONE, 2, 0, false) # uzak
	board.place_piece(mono_piece, Vector2i(0, 0))
	_assert(not bool(board.cells[1][2]["occupied"]), "Çatlak taş komşu hasarı: 1-HP komşu kırıldı")
	_assert(bool(board.cells[1][5]["occupied"]) and int(board.cells[1][5]["hp"]) == 1, "Çatlak taş komşu hasarı: 2-HP komşu 1 hasar aldı")
	_assert(bool(board.cells[3][5]["occupied"]) and int(board.cells[3][5]["hp"]) == 2, "Çatlak taş komşu hasarı: uzak taş etkilenmedi")

	# 4f) Kaydet/yükle sonrası Fever, kombo ve engel/yıldırım durumu aynen devam eder
	bsm.clear_saved_run(int(gs.PlayMode.MODE_SPECIAL_ENDLESS), 0)
	gs.active_mode = gs.PlayMode.MODE_SPECIAL_ENDLESS
	gs.selected_stage = 0
	var g1: Control = GameScenePacked.instantiate()
	root.add_child(g1)
	g1.grid_board.streak_count = 3
	g1.grid_board.combo_paused = true
	g1.grid_board.combo_rescue_used = false
	g1.grid_board.fever_moves_left = 4
	g1.grid_board.fever_charge = 0.8
	g1.grid_board.cells[2][2] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.CRACKED_STONE, 1, 0, false)
	g1.grid_board.cells[2][3] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.FROZEN_RELIC, 1, 2, false)
	g1.grid_board.cells[2][4] = _make_cell(true, true, LevelGeneratorCls.ObstacleType.NONE, 1, 0, true)
	g1.save_current_progress()
	bsm._save_now()
	g1.queue_free()

	var g2: Control = GameScenePacked.instantiate()
	root.add_child(g2)
	_assert(g2.grid_board.streak_count == 3 and g2.grid_board.combo_paused == true, "Kaydet/yükle: duraklamış kombo korundu")
	_assert(g2.grid_board.fever_moves_left == 4 and is_equal_approx(g2.grid_board.fever_charge, 0.8), "Kaydet/yükle: Fever durumu korundu")
	_assert(int(g2.grid_board.cells[2][2]["obstacle"]) == LevelGeneratorCls.ObstacleType.CRACKED_STONE and int(g2.grid_board.cells[2][2]["hp"]) == 1, "Kaydet/yükle: çatlak taş HP korundu")
	_assert(int(g2.grid_board.cells[2][3]["obstacle"]) == LevelGeneratorCls.ObstacleType.FROZEN_RELIC and int(g2.grid_board.cells[2][3]["ice_layers"]) == 2, "Kaydet/yükle: buzlu blok katmanı korundu")
	_assert(bool(g2.grid_board.cells[2][4].get("lightning", false)) == true, "Kaydet/yükle: yıldırım hücresi korundu")
	g2.queue_free()
	bsm.clear_saved_run(int(gs.PlayMode.MODE_SPECIAL_ENDLESS), 0)

	# =========================================================================
	# 5) Günlük bulmaca yıldız hedefi hedef puana göre değişiyor
	# =========================================================================
	var dummy_cells: Array = []
	for _i in range(10):
		dummy_cells.append({"r": 0, "c": _i})
	var sm_low: Array = LevelGeneratorCls.star_moves_for(dummy_cells, LevelGeneratorCls.PAR_SLACK_DAILY, 1400)
	var sm_high: Array = LevelGeneratorCls.star_moves_for(dummy_cells, LevelGeneratorCls.PAR_SLACK_DAILY, 2000)
	_assert(int(sm_high[0]) > int(sm_low[0]) and int(sm_high[1]) > int(sm_low[1]), "Günlük yıldız hedefi hedef puana göre değişiyor (1400->%s, 2000->%s)" % [str(sm_low), str(sm_high)])

	var daily_lvl: Dictionary = LevelGeneratorCls.generate_daily_level({"year": 2026, "month": 12, "day": 5})
	var expected_daily_sm: Array = LevelGeneratorCls.star_moves_for(daily_lvl["initial_cells"], LevelGeneratorCls.PAR_SLACK_DAILY, int(daily_lvl["target_score"]))
	_assert(daily_lvl["star_moves"] == expected_daily_sm, "generate_daily_level star_moves hedef puanı hesaba katıyor (%s)" % str(daily_lvl["star_moves"]))
	_assert(LevelGeneratorCls.STAGE_PAR_BASE.size() == 201, "STAGE_PAR_BASE tablosu bozulmadı (201 eleman)")

	# =========================================================================
	# 6) Mod alternatifli günlük görevler + eski kayıt uyumluluğu + EN çeviri
	# =========================================================================
	# Reklam izleme görevi yok
	var has_ad_quest: bool = false
	for p in dq.POOL:
		if str(p["type"]).contains("ad") or str(p["text"]).to_lower().contains("reklam"):
			has_ad_quest = true
	_assert(not has_ad_quest, "Günlük görev havuzunda reklam izleme görevi yok")

	# Sonsuz yolundan stage_win görevi tamamlanabiliyor
	dq.day_key = gs.get_today_key()
	dq.bonus_claimed = false
	dq.quests = [
		{
			"type": "stage_win",
			"text": "1 Macera bölümü geç veya Sonsuz'da 2000 puan yap",
			"target": 1, "progress": 0,
			"alt_type": "endless_score", "alt_target": 2000, "alt_progress": 0, "alt_max_type": false,
			"xp": 70, "coins": 25, "claimed": false, "max_type": false,
		},
		{
			"type": "daily",
			"text": "Günlük oyunu tamamla veya 25 satır temizle",
			"target": 1, "progress": 0,
			"alt_type": "lines", "alt_target": 25, "alt_progress": 0, "alt_max_type": false,
			"xp": 90, "coins": 30, "claimed": false, "max_type": false,
		},
		{
			"type": "games",
			"text": "2 oyun bitir",
			"target": 2, "progress": 0,
			"xp": 60, "coins": 20, "claimed": false, "max_type": false,
		},
	]
	dq.report("endless_score", 1200)
	_assert(not dq.is_done(0), "Mod alternatifli görev: 1200/2000 henüz tamamlanmadı")
	var disp0: Dictionary = dq.get_display_progress(dq.quests[0])
	_assert(int(disp0["progress"]) == 1200 and int(disp0["target"]) == 2000, "Mod alternatifli görev: gösterim ilerlemesi aktif yolu (1200/2000) seçti")
	dq.report("endless_score", 900)
	_assert(dq.is_done(0), "Mod alternatifli görev (stage_win): Sonsuz puanıyla tamamlandı")
	dq.report("lines", 25)
	_assert(dq.is_done(1), "Mod alternatifli görev (daily): satır temizlemeyle tamamlandı")

	# Eski kayıt (alt_type olmadan) hatasız yükleniyor
	SafeSaveCls.write_json(dq.SAVE_PATH, {
		"day_key": gs.get_today_key(),
		"bonus_claimed": false,
		"quests": [
			{"type": "stage_win", "text": "1 kampanya bölümü geç", "target": 1, "progress": 0, "xp": 70, "coins": 25, "claimed": false},
			{"type": "daily", "text": "Günlük oyunu tamamla", "target": 1, "progress": 1, "xp": 90, "coins": 30, "claimed": false},
			{"type": "games", "text": "2 oyun bitir", "target": 2, "progress": 1, "xp": 60, "coins": 20, "claimed": false},
		]
	})
	dq._load()
	_assert(dq.quests.size() == 3 and not dq.is_done(0) and dq.is_done(1), "Eski günlük görev kaydı (alt_type yok) hatasız yüklendi")

	# Yeni Türkçe görev metinlerinin EN karşılığı var
	var en1: String = LocaleDataCls.translate_text("1 Macera bölümü geç veya Sonsuz'da 2000 puan yap", "en")
	var en2: String = LocaleDataCls.translate_text("Günlük oyunu tamamla veya 25 satır temizle", "en")
	_assert(en1.contains("Adventure") and en1.contains("Endless") and not en1.contains("veya"), "LocaleData EN çevirisi (stage_win alt): '%s'" % en1)
	_assert(en2.contains("Daily Puzzle") and en2.contains("clear lines") and not en2.contains("veya"), "LocaleData EN çevirisi (daily alt): '%s'" % en2)

	board.queue_free()
	tray.queue_free()

	if _failures.is_empty():
		print("ALL GROUP 6 TESTS PASSED!")
		quit(0)
	else:
		push_error("GROUP 6 FAILURES (%d): %s" % [_failures.size(), str(_failures)])
		quit(1)
