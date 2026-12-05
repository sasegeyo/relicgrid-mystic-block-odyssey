class_name LevelGenerator
extends RefCounted
## 200 bölümlük deterministik Macera (ilk 6 bölüm interaktif öğretici),
## Günlük Mozaik ve iki ayrı Sonsuz Mod seviye üreteci.

const MAX_STAGE: int = 200
const MODE_CAMPAIGN: String = "campaign"
const MODE_DAILY: String = "daily"
const MODE_NORMAL_ENDLESS: String = "normal_endless"
const MODE_SPECIAL_ENDLESS: String = "special_endless"

enum ObstacleType {
	NONE = 0,
	CRACKED_STONE = 1,
	FROZEN_RELIC = 2,
	CURSED_SEAL = 3
}

enum ArchType {
	CLASSIC_8X8 = 0,
	OCTAGON_SANCTUM = 1,
	COURTYARD_RING = 2,
	GRAND_9X9 = 3,
	TWIN_CORRIDORS = 4,
	SACRED_CROSS = 5,
	STEPPED_SHRINE = 6
}

const BIOME_NAMES: Array = [
	"Zümrüt",
	"Kehribar",
	"Buzul",
	"Koridor",
	"Ametist",
	"Yakut",
	"Safir",
	"Obsidyen",
	"Dikilitaş",
	"Ebedi"
]


static func get_biome_name_for_stage(stage: int) -> String:
	var idx: int = clampi(int((stage - 1) / 20), 0, BIOME_NAMES.size() - 1)
	return str(BIOME_NAMES[idx])


static func get_architecture_name(arch: int) -> String:
	match arch:
		ArchType.CLASSIC_8X8: return "8x8"
		ArchType.OCTAGON_SANCTUM: return "Sekizgen"
		ArchType.COURTYARD_RING: return "Avlu"
		ArchType.GRAND_9X9: return "9x9"
		ArchType.TWIN_CORRIDORS: return "Koridor"
		ArchType.SACRED_CROSS: return "Artı"
		ArchType.STEPPED_SHRINE: return "Sunak"
		_: return "Izgara"


static func build_architecture_mask(arch: int) -> Dictionary:
	var rows: int = 8
	var cols: int = 8
	if arch in [ArchType.GRAND_9X9, ArchType.TWIN_CORRIDORS, ArchType.SACRED_CROSS, ArchType.STEPPED_SHRINE]:
		rows = 9
		cols = 9

	var mask: Array = []
	var active_count: int = 0

	for r in range(rows):
		var row_arr: Array[bool] = []
		for c in range(cols):
			var is_active: bool = true
			match arch:
				ArchType.CLASSIC_8X8, ArchType.GRAND_9X9:
					is_active = true
				ArchType.OCTAGON_SANCTUM:
					var corner_dist: int = mini(r, rows - 1 - r) + mini(c, cols - 1 - c)
					is_active = (corner_dist >= 2)
				ArchType.COURTYARD_RING:
					is_active = not ((r == 3 or r == 4) and (c == 3 or c == 4))
				ArchType.TWIN_CORRIDORS:
					var pillar_r: bool = (r == 2 or r == 6)
					var pillar_c: bool = (c == 2 or c == 6)
					is_active = not (pillar_r and pillar_c)
				ArchType.SACRED_CROSS:
					var in_corner_2x2: bool = (r < 2 or r > 6) and (c < 2 or c > 6)
					is_active = not in_corner_2x2
				ArchType.STEPPED_SHRINE:
					var edge_sum: int = mini(r, rows - 1 - r) + mini(c, cols - 1 - c)
					var center_hole: bool = (r == 4 and c == 4)
					is_active = (edge_sum >= 2) and not center_hole

			row_arr.append(is_active)
			if is_active:
				active_count += 1
		mask.append(row_arr)

	return {
		"rows": rows,
		"cols": cols,
		"mask": mask,
		"active_count": active_count
	}


static func _make_cell(col: int, row: int, obs: int, pal: String, rune: int, hp: int = 1, ice: int = 0, curse: int = 0) -> Dictionary:
	return {
		"col": col,
		"row": row,
		"obstacle": obs,
		"hp": hp,
		"ice_layers": ice,
		"curse_timer": curse,
		"curse_max": maxi(5, curse),
		"palette_id": pal,
		"rune_id": rune,
		"special_rune": false
	}


## İlk 6 bölüm: Oyuncu blok türlerini ve mekanikleri bizzat oynayarak öğrenir.
static func _generate_tutorial_stage(stage: int) -> Dictionary:
	var arch_data: Dictionary = build_architecture_mask(ArchType.CLASSIC_8X8)
	var rows: int = int(arch_data["rows"])
	var cols: int = int(arch_data["cols"])
	var mask: Array = arch_data["mask"]
	var initial_cells: Array[Dictionary] = []
	var target_score: int = 200
	var max_shape_tier: int = 0
	var tut_title: String = ""
	var tut_tip: String = ""

	match stage:
		1:
			# Bölüm 1: Temel sürükle-bırak ve satır temizleme
			# Adım adım rehber (GameScene yürütür), sonra serbest oyun
			tut_title = "ÖĞRETİCİ"
			tut_tip = ""
			target_score = 500
			max_shape_tier = 0
		2:
			# Bölüm 2: Kombo ve çoklu satır temizleme
			tut_title = "ÖĞRETİCİ 2 · KOMBO"
			tut_tip = "Üst üste veya aynı anda 2 satır temizleyerek KOMBO çarpanını büyüt!"
			for c in [0, 1, 2, 6, 7]:
				initial_cells.append(_make_cell(c, 3, ObstacleType.NONE, "amber", c % 6))
				initial_cells.append(_make_cell(c, 4, ObstacleType.NONE, "sapphire", (c + 2) % 6))
			target_score = 600
			max_shape_tier = 0
		3:
			# Bölüm 3: Çatlak Taşlar (bitişik temizlemeyle kırılır)
			tut_title = "ÖĞRETİCİ 3 · ÇATLAK TAŞ"
			tut_tip = "Çatlak taşlar, yanındaki satır veya sütun temizlenince kırılır!"
			initial_cells.append(_make_cell(3, 3, ObstacleType.CRACKED_STONE, "relic_stone", 0, 1))
			initial_cells.append(_make_cell(4, 4, ObstacleType.CRACKED_STONE, "relic_stone", 1, 1))
			for c in [0, 1, 6, 7]:
				initial_cells.append(_make_cell(c, 2, ObstacleType.NONE, "jade", c % 6))
			target_score = 650
			max_shape_tier = 0
		4:
			# Bölüm 4: Buzlu Kalıntılar (2 katman: önce çözülür, sonra kırılır)
			tut_title = "ÖĞRETİCİ 4 · BUZLU BLOK"
			tut_tip = "Buzlu bloklar ilk temizlemede çözülür, ikinci temizlemede kırılır!"
			initial_cells.append(_make_cell(2, 3, ObstacleType.FROZEN_RELIC, "sapphire", 2, 1, 1))
			initial_cells.append(_make_cell(5, 4, ObstacleType.FROZEN_RELIC, "amethyst", 3, 1, 1))
			for c in [0, 1, 6, 7]:
				initial_cells.append(_make_cell(c, 3, ObstacleType.NONE, "jade", c % 6))
			target_score = 700
			max_shape_tier = 1
		5:
			# Bölüm 5: Bomba / Lanetli Mühür (sayaç 0 olmadan temizle)
			tut_title = "ÖĞRETİCİ 5 · BOMBA MÜHÜR"
			tut_tip = "Sayaç 0 olmadan bombalı satır veya sütunu temizle!"
			initial_cells.append(_make_cell(4, 3, ObstacleType.CURSED_SEAL, "ruby", 4, 1, 0, 7))
			initial_cells.append(_make_cell(2, 5, ObstacleType.CRACKED_STONE, "relic_stone", 1, 1))
			for c in [0, 1, 6, 7]:
				initial_cells.append(_make_cell(c, 3, ObstacleType.NONE, "amber", c % 6))
			target_score = 750
			max_shape_tier = 1
		_:
			# Bölüm 6: Güçlendiriciler (Çekiç, Döndür, Yenile, 3x3 Bomba)
			tut_title = "ÖĞRETİCİ 6 · GÜÇLENDİRİCİLER"
			tut_tip = "Sıkışırsan alttaki Çekiç, Döndür, Yenile veya Bomba'yı kullan!"
			initial_cells.append(_make_cell(3, 3, ObstacleType.CRACKED_STONE, "relic_stone", 0, 2))
			initial_cells.append(_make_cell(4, 4, ObstacleType.FROZEN_RELIC, "sapphire", 2, 1, 1))
			initial_cells.append(_make_cell(2, 2, ObstacleType.CRACKED_STONE, "relic_stone", 1, 1))
			target_score = 800
			max_shape_tier = 1

	var target_obs: int = 0
	for ic in initial_cells:
		if int(ic.get("obstacle", ObstacleType.NONE)) != ObstacleType.NONE:
			target_obs += 1

	var star_1: int = target_score
	var star_2: int = int(round(float(target_score) * 1.35 / 25.0)) * 25
	var star_3: int = int(round(float(target_score) * 1.75 / 25.0)) * 25
	var star_moves: Array = star_moves_for(initial_cells, PAR_SLACK_EARLY, target_score)
	return {
		"mode": MODE_CAMPAIGN,
		"scoring_mode": "standard",
		"spawn_dynamic": false,
		"stage": stage,
		"title": "MACERA %d" % stage,
		"tutorial_title": tut_title,
		"tutorial_tip": tut_tip,
		"tutorial_steps": _tutorial_steps() if stage == 1 else [],
		"arch": ArchType.CLASSIC_8X8,
		"arch_name": get_architecture_name(ArchType.CLASSIC_8X8),
		"biome_name": get_biome_name_for_stage(stage),
		"rows": rows,
		"cols": cols,
		"active_mask": mask,
		"initial_cells": initial_cells,
		"target_score": target_score,
		"target_obstacles": target_obs,
		"star_thresholds": [star_1, star_2, star_3],
		"star_moves": star_moves,
		"piece_seed": int(stage) * 747796405 + 98765,
		"max_shape_tier": max_shape_tier
	}


## Bölüm 1 rehberi: her adımda tahtaya hazır bloklar konur, tepsiye tek parça verilir,
## parçanın gideceği yer parlar. cells/target: [sütun, satır]. need_lines: adımı bitiren satır sayısı.
static func _tutorial_steps() -> Array:
	var row7: Array = []
	var rows67: Array = []
	for c in [0, 1, 2, 5, 6, 7]:
		row7.append([c, 7])
		rows67.append([c, 6])
		rows67.append([c, 7])
	return [
		{
			"tip": "Aşağıdaki parçayı parmağınla tut ve tahtada parlayan boşluğa sürükle. Satır dolunca temizlenir.",
			"cells": row7, "piece": "duo_h", "target": [[3, 7], [4, 7]], "need_lines": 1
		},
		{
			"tip": "Harika! Şimdi kareyi koyup iki satırı aynı anda doldur. Buna KOMBO denir, daha çok puan verir.",
			"cells": rows67, "piece": "sq_2x2", "target": [[3, 6], [4, 6], [3, 7], [4, 7]], "need_lines": 2
		},
		{
			"tip": "Sütunlar da temizlenir. Dikey parçayı parlayan yere koy.",
			"cells": [[7, 0], [7, 1], [7, 2], [7, 6], [7, 7]], "piece": "trio_v", "target": [[7, 3], [7, 4], [7, 5]], "need_lines": 1
		}
	]


## Bölüm -> yeniden dizme sayısı. Bot (10 oyun) bu bölümlerde %60 ve altı kazanıyordu, çevresi ~%90.
const OBSTACLE_RESEED: Dictionary = {
	17: 1, 18: 3, 45: 1, 78: 1, 81: 1, 94: 1, 111: 1, 113: 1, 119: 1,
	121: 1, 143: 1, 158: 1, 160: 1, 162: 1, 163: 1, 189: 1, 190: 1,
}

static func generate_campaign_level(stage_num: int) -> Dictionary:
	var stage: int = clampi(stage_num, 1, MAX_STAGE)
	if stage <= 6:
		return _generate_tutorial_stage(stage)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage) * 1103515245 + 12345

	var progress: float = float(stage - 7) / float(MAX_STAGE - 7)
	var allowed_archs: Array[int] = [ArchType.CLASSIC_8X8]
	if stage >= 11:
		allowed_archs.append(ArchType.OCTAGON_SANCTUM)
	if stage >= 21:
		allowed_archs.append(ArchType.COURTYARD_RING)
	if stage >= 31:
		allowed_archs.append(ArchType.GRAND_9X9)
	if stage >= 45:
		allowed_archs.append(ArchType.SACRED_CROSS)
	if stage >= 60:
		allowed_archs.append(ArchType.TWIN_CORRIDORS)
	if stage >= 75:
		allowed_archs.append(ArchType.STEPPED_SHRINE)

	var arch: int = ArchType.CLASSIC_8X8
	if stage == 11:
		arch = ArchType.OCTAGON_SANCTUM
	elif stage == 21:
		arch = ArchType.COURTYARD_RING
	elif stage == 31:
		arch = ArchType.GRAND_9X9
	elif stage == 45:
		arch = ArchType.SACRED_CROSS
	elif stage == 60:
		arch = ArchType.TWIN_CORRIDORS
	elif stage == 75:
		arch = ArchType.STEPPED_SHRINE
	else:
		arch = allowed_archs[rng.randi_range(0, allowed_archs.size() - 1)]

	var arch_data: Dictionary = build_architecture_mask(arch)
	var rows: int = int(arch_data["rows"])
	var cols: int = int(arch_data["cols"])
	var mask: Array = arch_data["mask"]
	var active_count: int = int(arch_data["active_count"])

	var base_obs: int = 3 + int(floor(progress * 9.0)) + (1 if stage % 10 == 0 else 0)
	var max_safe_obs: int = maxi(4, int(floor(float(active_count) * 0.22)))
	var obstacle_count: int = clampi(base_obs, 3, max_safe_obs)
	if stage == 12 or stage == 45:
		obstacle_count = maxi(2, obstacle_count - 1)

	var allow_cracked_2hp: bool = (stage >= 10)
	var allow_frozen: bool = (stage >= 12)
	var allow_cursed: bool = (stage >= 20)

	# Bot testinde engel yerleşimi yüzünden ani zorlaşan bölümler: engeller farklı tohumla yeniden dizilir.
	if OBSTACLE_RESEED.has(stage):
		rng.seed = int(stage) * 2654435761 + int(OBSTACLE_RESEED[stage]) * 97
	var initial_cells: Array[Dictionary] = _place_deterministic_obstacles(
		rng, rows, cols, mask, obstacle_count, allow_cracked_2hp, allow_frozen, allow_cursed, stage
	)

	var target_obstacles: int = initial_cells.size()
	var raw_score: int = 360 + stage * 22 + int(pow(float(stage), 1.38) * 1.4)
	var target_score: int = int(round(float(raw_score) / 25.0)) * 25

	var max_shape_tier: int = 1
	if stage >= 22:
		max_shape_tier = 2

	var star_1: int = target_score
	var star_2: int = int(round(float(target_score) * 1.35 / 25.0)) * 25
	var star_3: int = int(round(float(target_score) * 1.75 / 25.0)) * 25
	# Yıldızlar hamle sayısına göre (beceri): ilk bölümlerde cömert, ilerledikçe sıkılaşır.
	var star_moves: Array = stage_star_moves(stage, initial_cells, lerpf(PAR_SLACK_EARLY, PAR_SLACK_LATE, progress))

	return {
		"mode": MODE_CAMPAIGN,
		"scoring_mode": "standard",
		"spawn_dynamic": false,
		"stage": stage,
		"title": "MACERA %d" % stage,
		"tutorial_title": "",
		"tutorial_tip": "",
		"arch": arch,
		"arch_name": get_architecture_name(arch),
		"biome_name": get_biome_name_for_stage(stage),
		"rows": rows,
		"cols": cols,
		"active_mask": mask,
		"initial_cells": initial_cells,
		"target_score": target_score,
		"target_obstacles": target_obstacles,
		"star_thresholds": [star_1, star_2, star_3],
		"star_moves": star_moves,
		"piece_seed": int(stage) * 747796405 + 98765,
		"max_shape_tier": max_shape_tier
	}


## Yıldız için hamle hedefleri [3 yıldız, 2 yıldız]. Taban: açgözlü botun o bölümü bitirdiği hamle sayısının ortancası (20 oyun).
## slack > 1 cömert (ilk bölümler), < 1 sıkı (son bölümler: 3 yıldız için bottan iyi oynamak gerekir).
const PAR_SLACK_EARLY: float = 1.3
const PAR_SLACK_LATE: float = 0.75
const PAR_SLACK_DAILY: float = 0.70
const PAR_TWO_STAR: float = 1.6

## Greedy botun bölümü bitirdiği hamle sayısının ortancası (bölüm başına 20 oyun, 10..90 aralığına kırpılmış; Grup 6 sonrası yeniden ölçüldü).
## Dizin = bölüm numarası (1-6 öğretici, yıldızı puandan). Üretici değişirse yeniden ölçülmeli.
const STAGE_PAR_BASE: PackedInt32Array = [
	0, 0, 0, 0, 0, 0, 0, 37, 10, 52, 21, 39, 90, 72, 10, 58, 57, 48, 82, 55,
	55, 25, 10, 22, 16, 57, 23, 13, 16, 12, 31, 65, 34, 45, 13, 13, 28, 19, 35, 36,
	36, 13, 49, 26, 28, 27, 40, 38, 35, 15, 59, 59, 25, 61, 71, 34, 31, 15, 21, 41,
	60, 53, 21, 31, 28, 53, 19, 37, 34, 34, 39, 71, 43, 57, 21, 25, 57, 58, 41, 22,
	43, 33, 70, 49, 11, 44, 90, 37, 24, 33, 49, 86, 89, 28, 37, 32, 22, 37, 33, 90,
	46, 25, 49, 26, 25, 74, 31, 31, 27, 34, 47, 18, 21, 25, 28, 64, 34, 26, 30, 45,
	64, 15, 37, 49, 21, 33, 48, 37, 77, 27, 28, 40, 26, 35, 41, 46, 36, 51, 67, 34,
	39, 42, 57, 21, 25, 22, 24, 48, 32, 38, 33, 67, 27, 36, 39, 39, 54, 26, 26, 46,
	52, 32, 37, 37, 29, 28, 50, 28, 37, 42, 23, 43, 28, 38, 56, 55, 27, 55, 42, 31,
	27, 53, 36, 37, 35, 48, 33, 36, 24, 37, 40, 35, 44, 31, 55, 33, 64, 24, 50, 27,
	48,
]


static func stage_star_moves(stage: int, cells: Array, slack: float, target_score: int = 0) -> Array:
	if stage < 0 or stage >= STAGE_PAR_BASE.size() or STAGE_PAR_BASE[stage] <= 0:
		return star_moves_for(cells, slack, target_score)
	var par3: int = maxi(8, int(round(float(STAGE_PAR_BASE[stage]) * slack)))
	return [par3, int(ceil(float(par3) * PAR_TWO_STAR))]


## Tablo dışı (öğretici, günlük bulmaca, yeni bölümler): engel başına ~4 hamle (veya hedef puana göre taban).
static func star_moves_for(cells: Array, slack: float, target_score: int = 0) -> Array:
	var base_moves: float = maxf(4.0 * float(cells.size()), ceil(float(target_score) / 22.0))
	var par3: int = maxi(8, int(round(base_moves * slack)))
	return [par3, int(ceil(float(par3) * PAR_TWO_STAR))]


static func generate_daily_level(date_dict: Dictionary) -> Dictionary:
	var y: int = int(date_dict.get("year", 2026))
	var m: int = int(date_dict.get("month", 1))
	var d: int = int(date_dict.get("day", 1))
	var date_seed: int = y * 10000 + m * 100 + d

	var rng := RandomNumberGenerator.new()
	rng.seed = date_seed * 2654435761 + 40503

	var daily_archs: Array[int] = [
		ArchType.OCTAGON_SANCTUM,
		ArchType.COURTYARD_RING,
		ArchType.GRAND_9X9,
		ArchType.TWIN_CORRIDORS,
		ArchType.SACRED_CROSS,
		ArchType.STEPPED_SHRINE
	]
	var arch: int = daily_archs[rng.randi_range(0, daily_archs.size() - 1)]
	var arch_data: Dictionary = build_architecture_mask(arch)
	var rows: int = int(arch_data["rows"])
	var cols: int = int(arch_data["cols"])
	var mask: Array = arch_data["mask"]
	var active_count: int = int(arch_data["active_count"])

	# Günlük bulmaca orta-zor bir Macera bölümü kadar: daha çok engel, daha çok 2 canlı taş.
	var obs_count: int = clampi(rng.randi_range(10, 13), 6, int(floor(float(active_count) * 0.22)))
	var initial_cells: Array[Dictionary] = _place_deterministic_obstacles(
		rng, rows, cols, mask, obs_count, true, true, true, 160
	)

	var target_score: int = 1400 + rng.randi_range(0, 6) * 100
	return {
		"mode": MODE_DAILY,
		"scoring_mode": "standard",
		"spawn_dynamic": false,
		"stage": 0,
		"title": "GÜNLÜK %02d/%02d" % [d, m],
		"arch": arch,
		"arch_name": get_architecture_name(arch),
		"biome_name": "Günlük",
		"rows": rows,
		"cols": cols,
		"active_mask": mask,
		"initial_cells": initial_cells,
		"target_score": target_score,
		"target_obstacles": initial_cells.size(),
		"star_thresholds": [target_score, int(target_score * 1.35), int(target_score * 1.75)],
		"star_moves": star_moves_for(initial_cells, PAR_SLACK_DAILY, target_score),
		"piece_seed": date_seed * 1597334677 + 31337,
		"max_shape_tier": 2
	}


## 1) Normal Sonsuz: Klasik 8x8, engel yok, klasik kombo puanlaması.
static func generate_normal_endless_level() -> Dictionary:
	var arch_data: Dictionary = build_architecture_mask(ArchType.CLASSIC_8X8)
	var seed_now: int = int(Time.get_ticks_usec() & 0x3FFFFFFF) + int(Time.get_unix_time_from_system())
	return {
		"mode": MODE_NORMAL_ENDLESS,
		"scoring_mode": MODE_NORMAL_ENDLESS,
		"spawn_dynamic": false,
		"stage": 0,
		"title": "NORMAL ∞",
		"arch": ArchType.CLASSIC_8X8,
		"arch_name": "8x8",
		"biome_name": "Normal",
		"rows": int(arch_data["rows"]),
		"cols": int(arch_data["cols"]),
		"active_mask": arch_data["mask"],
		"initial_cells": [],
		"target_score": 0,
		"target_obstacles": 0,
		"star_thresholds": [500, 1500, 3000],
		"piece_seed": seed_now,
		"max_shape_tier": 2
	}


## 2) Özel Sonsuz: Dinamik engeller + Özel Rün blokları + katlanan seri çarpanı.
static func generate_special_endless_level() -> Dictionary:
	var arch_data: Dictionary = build_architecture_mask(ArchType.CLASSIC_8X8)
	var rows: int = int(arch_data["rows"])
	var cols: int = int(arch_data["cols"])
	var mask: Array = arch_data["mask"]
	var seed_now: int = int(Time.get_ticks_usec() & 0x3FFFFFFF) + int(Time.get_unix_time_from_system()) + 777
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_now

	var initial_cells: Array[Dictionary] = _place_deterministic_obstacles(
		rng, rows, cols, mask, 4, true, true, true, 120
	)
	# Başlangıçta 2 adet parlak Özel Rün taşı da ekle
	initial_cells.append({
		"col": 2,
		"row": 2,
		"obstacle": ObstacleType.NONE,
		"hp": 1,
		"ice_layers": 0,
		"curse_timer": 0,
		"curse_max": 5,
		"palette_id": "amber",
		"rune_id": 0,
		"special_rune": true
	})
	initial_cells.append({
		"col": 5,
		"row": 5,
		"obstacle": ObstacleType.NONE,
		"hp": 1,
		"ice_layers": 0,
		"curse_timer": 0,
		"curse_max": 5,
		"palette_id": "jade",
		"rune_id": 3,
		"special_rune": true
	})

	return {
		"mode": MODE_SPECIAL_ENDLESS,
		"scoring_mode": MODE_SPECIAL_ENDLESS,
		"spawn_dynamic": true,
		"stage": 0,
		"title": "ÖZEL ∞",
		"arch": ArchType.CLASSIC_8X8,
		"arch_name": "8x8",
		"biome_name": "Özel",
		"rows": rows,
		"cols": cols,
		"active_mask": mask,
		"initial_cells": initial_cells,
		"target_score": 0,
		"target_obstacles": 0,
		"star_thresholds": [800, 2200, 4500],
		"piece_seed": seed_now,
		"max_shape_tier": 2
	}


static func generate_endless_level() -> Dictionary:
	return generate_normal_endless_level()


static func _place_deterministic_obstacles(
	rng: RandomNumberGenerator,
	rows: int,
	cols: int,
	mask: Array,
	count: int,
	allow_cracked_2hp: bool,
	allow_frozen: bool,
	allow_cursed: bool,
	stage_hint: int
) -> Array[Dictionary]:
	var candidates: Array[Vector2i] = []
	for r in range(rows):
		var row_mask: Array = mask[r]
		for c in range(cols):
			if bool(row_mask[c]):
				candidates.append(Vector2i(c, r))

	for i in range(candidates.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp

	var row_counts: Array[int] = []
	row_counts.resize(rows)
	row_counts.fill(0)
	var col_counts: Array[int] = []
	col_counts.resize(cols)
	col_counts.fill(0)

	var placed: Array[Dictionary] = []
	var cursed_placed: int = 0
	var max_cursed: int = 1 if stage_hint < 90 else (2 if stage_hint < 240 else 3)

	for pos in candidates:
		if placed.size() >= count:
			break
		if row_counts[pos.y] >= 3 or col_counts[pos.x] >= 3:
			continue

		var obs_type: int = ObstacleType.CRACKED_STONE
		var roll: float = rng.randf()

		if allow_cursed and cursed_placed < max_cursed and roll < 0.22:
			obs_type = ObstacleType.CURSED_SEAL
			cursed_placed += 1
		elif allow_frozen and roll < 0.56:
			obs_type = ObstacleType.FROZEN_RELIC
		else:
			obs_type = ObstacleType.CRACKED_STONE

		if stage_hint == 16 and placed.is_empty():
			obs_type = ObstacleType.FROZEN_RELIC
		elif stage_hint == 32 and placed.is_empty():
			obs_type = ObstacleType.CURSED_SEAL
			cursed_placed += 1

		var pal_id: String = str(PieceLibrary.PALETTE_ORDER[rng.randi_range(0, PieceLibrary.PALETTE_ORDER.size() - 1)])
		var rune_id: int = rng.randi_range(0, 5)
		var hp: int = 1
		var ice_layers: int = 0
		var curse_timer: int = 0

		match obs_type:
			ObstacleType.CRACKED_STONE:
				hp = 2 if (allow_cracked_2hp and rng.randf() < clampf(0.28 + float(stage_hint) * 0.0012, 0.28, 0.72)) else 1
				pal_id = "relic_stone"
			ObstacleType.FROZEN_RELIC:
				hp = 1
				ice_layers = 1
			ObstacleType.CURSED_SEAL:
				hp = 1
				curse_timer = clampi(6 - int(stage_hint / 180), 4, 6)

		placed.append({
			"col": pos.x,
			"row": pos.y,
			"obstacle": obs_type,
			"hp": hp,
			"ice_layers": ice_layers,
			"curse_timer": curse_timer,
			"curse_max": curse_timer,
			"palette_id": pal_id,
			"rune_id": rune_id,
			"special_rune": false
		})
		row_counts[pos.y] += 1
		col_counts[pos.x] += 1

	return placed
