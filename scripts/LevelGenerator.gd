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
	var target_lines: int = 0
	var target_gems: int = 0
	var gem_rate: float = 0.0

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
			# Bölüm 3: Mücevher toplama (Grup 12b: engeller kaldırıldı)
			tut_title = "ÖĞRETİCİ 3 · MÜCEVHER"
			tut_tip = "Bazı parçalarda parlayan mücevher var. Mücevherli taşın satırını ya da sütununu temizleyince mücevheri toplarsın!"
			for c in [0, 1, 2, 5, 6, 7]:
				initial_cells.append(_make_cell(c, 6, ObstacleType.NONE, "jade", c % 6))
				initial_cells.append(_make_cell(c, 7, ObstacleType.NONE, "sapphire", (c + 1) % 6))
			target_score = 0
			target_gems = 3
			gem_rate = 0.75
			max_shape_tier = 0
		4:
			# Bölüm 4: Satır hedefi
			tut_title = "ÖĞRETİCİ 4 · SATIR HEDEFİ"
			tut_tip = "Bu bölümde hedef satır ve sütun temizlemek. Aynı anda iki çizgi temizlersen ikisi de sayılır!"
			for c in [0, 1, 6, 7]:
				initial_cells.append(_make_cell(c, 3, ObstacleType.NONE, "amber", c % 6))
				initial_cells.append(_make_cell(c, 4, ObstacleType.NONE, "ruby", (c + 2) % 6))
			target_score = 0
			target_lines = 5
			max_shape_tier = 1
		5:
			# Bölüm 5: İki hedef birden
			tut_title = "ÖĞRETİCİ 5 · ÇİFT HEDEF"
			tut_tip = "Bazı bölümlerde iki hedef olur: hem puanı topla hem mücevherleri al!"
			for c in [0, 1, 6, 7]:
				initial_cells.append(_make_cell(c, 5, ObstacleType.NONE, "amethyst", c % 6))
			target_score = 600
			target_gems = 3
			gem_rate = 0.6
			max_shape_tier = 1
		_:
			# Bölüm 6: Güçlendiriciler (Çekiç, Döndür, Yenile, 3x3 Bomba)
			tut_title = "ÖĞRETİCİ 6 · GÜÇLENDİRİCİLER"
			tut_tip = "Sıkışırsan alttaki Çekiç, Döndür, Yenile veya Bomba'yı kullan!"
			for pos in [[3, 3], [4, 4], [2, 2], [5, 2], [2, 5]]:
				initial_cells.append(_make_cell(int(pos[0]), int(pos[1]), ObstacleType.NONE, "ruby", 2))
			target_score = 800
			max_shape_tier = 1

	var goals: Dictionary = {"score": target_score, "lines": target_lines, "gems": target_gems}
	# Öğreticide 3 yıldız kolay olsun: tahmini hamlenin 2 katı, en az 12 hamle.
	var tut_par3: int = maxi(12, int(round(estimate_par_moves(goals) * PAR_SLACK_TUTORIAL)))
	var star_moves: Array = [tut_par3, int(ceil(float(tut_par3) * PAR_TWO_STAR))]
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
		"goal_kind": _kind_from_goals(goals),
		"target_score": target_score,
		"target_lines": target_lines,
		"target_gems": target_gems,
		"gem_rate": gem_rate,
		"target_obstacles": 0,
		"star_thresholds": [maxi(1, target_score), int(round(float(target_score) * 1.35 / 25.0)) * 25, int(round(float(target_score) * 1.75 / 25.0)) * 25],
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


## Grup 12b (proje sahibinin isteği): Macera, Günlük ve Özel Sonsuz'da tahtaya engel konmaz.
## Bölüm hedefleri puan, satır/sütun temizleme ve mücevher toplamanın karışımıdır.
## Mücevherler yalnızca tepsiden gelen parçaların üstünde çıkar (gem_rate: parça başına olasılık);
## mücevherli taşın satırı/sütunu temizlenince toplanır.
const GOAL_SCORE: String = "score"
const GOAL_LINES: String = "lines"
const GOAL_GEMS: String = "gems"

## Bölümün hedef türü: ilk bölümlerde tek hedef sırayla döner, 40'tan sonra karışık hedefler gelir,
## her 10. bölüm (bölge sonu) iki hedeflidir.
static func goal_kind_for_stage(stage: int) -> String:
	if stage <= 6:
		return GOAL_SCORE
	if stage % 10 == 0:
		return "gems_score" if (stage / 10) % 2 == 0 else "lines_gems"
	if stage < 40:
		return [GOAL_SCORE, GOAL_LINES, GOAL_GEMS][stage % 3]
	match stage % 5:
		0: return "gems_score"
		1: return GOAL_SCORE
		2: return GOAL_LINES
		3: return GOAL_GEMS
		_: return "lines_gems"


## Hedef türüne ve ilerlemeye göre hedef sayıları. Önce bölümün tahmini uzunluğu seçilir
## (zayıf oyuncuyu taklit eden botun bitirdiği hamle: ilk bölümlerde ~18, son bölümlerde ~45),
## sonra her hedef o uzunluğa göre hesaplanır. İki hedefli bölümlerde iki hedef aynı anda ilerlediği için
## her hedef %80 alınır. Ayarlar bot ölçümüyle seçildi (bkz. docs/KARAR_12B.md, tools/bot_sim.gd).
static func goals_for_stage(stage: int) -> Dictionary:
	var kind: String = goal_kind_for_stage(stage)
	var p: float = clampf(float(stage - 7) / float(MAX_STAGE - 7), 0.0, 1.0)
	var moves: float = lerpf(float(GOAL_TUNING["moves_lo"]), float(GOAL_TUNING["moves_hi"]), p)
	if stage % 10 == 0:
		moves *= 1.1
	var parts: PackedStringArray = kind.split("_")
	var mixed: float = float(GOAL_TUNING["mixed"]) if parts.size() > 1 else 1.0
	var out: Dictionary = {"score": 0, "lines": 0, "gems": 0}
	for part in parts:
		match part:
			GOAL_SCORE:
				var spm: float = lerpf(float(GOAL_TUNING["score_per_move_lo"]), float(GOAL_TUNING["score_per_move_hi"]), p)
				out["score"] = maxi(100, int(round(moves * spm * mixed / 25.0)) * 25)
			GOAL_LINES:
				out["lines"] = maxi(3, int(round(moves * float(GOAL_TUNING["lines_per_move"]) * mixed)))
			GOAL_GEMS:
				out["gems"] = maxi(2, int(round(moves * float(GOAL_TUNING["gems_per_move"]) * mixed)))
	return out


const GOAL_TUNING: Dictionary = {
	"moves_lo": 18.0, "moves_hi": 45.0, "mixed": 0.8,
	"score_per_move_lo": 85.0, "score_per_move_hi": 145.0,
	"lines_per_move": 0.38,
	"gems_per_move": 0.31,
	## Parça başına mücevher olasılığı (Macera ve Günlük)
	"gem_rate": 0.40,
}


static func _kind_from_goals(goals: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k in [GOAL_LINES, GOAL_GEMS, GOAL_SCORE]:
		if int(goals.get(k, 0)) > 0:
			parts.append(k)
	if parts.is_empty():
		return GOAL_SCORE
	if parts.size() == 2 and parts[0] == GOAL_GEMS:
		return "gems_score"
	return "_".join(parts)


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
	var goals: Dictionary = goals_for_stage(stage)
	var target_score: int = int(goals["score"])

	var max_shape_tier: int = 1
	if stage >= 22:
		max_shape_tier = 2

	# Yıldızlar hamle sayısına göre (beceri): ilk bölümlerde cömert, ilerledikçe sıkılaşır.
	var star_moves: Array = stage_star_moves(stage, goals, lerpf(PAR_SLACK_EARLY, PAR_SLACK_LATE, progress))
	var move_limit: int = stage_move_limit(stage, star_moves)
	if is_boss_stage(stage):
		move_limit = int(ceil(float(move_limit) * BOSS_LIMIT_BONUS))
	if move_limit > 0:
		# Sınırlı bölümde 2 yıldız, 3 yıldız hedefiyle sınırın ortasında (1 yıldız = sınıra yakın bitirmek).
		star_moves[1] = mini(int(star_moves[1]), int(star_moves[0]) + int(ceil(float(move_limit - int(star_moves[0])) * 0.5)))
	var boss: bool = is_boss_stage(stage)
	var initial_cells: Array = boss_initial_cells(stage, arch_data) if boss else []

	return {
		"mode": MODE_CAMPAIGN,
		"scoring_mode": "standard",
		"spawn_dynamic": false,
		"stage": stage,
		"title": ("PATRON · MACERA %d" if boss else "MACERA %d") % stage,
		"tutorial_title": "",
		"tutorial_tip": "",
		"arch": arch,
		"arch_name": get_architecture_name(arch),
		"biome_name": get_biome_name_for_stage(stage),
		"rows": int(arch_data["rows"]),
		"cols": int(arch_data["cols"]),
		"active_mask": arch_data["mask"],
		"initial_cells": initial_cells,
		"boss": boss,
		"boss_pattern": boss_pattern_name(stage) if boss else "",
		"move_limit": move_limit,
		"goal_kind": goal_kind_for_stage(stage),
		"target_score": target_score,
		"target_lines": int(goals["lines"]),
		"target_gems": int(goals["gems"]),
		"gem_rate": float(GOAL_TUNING["gem_rate"]) if int(goals["gems"]) > 0 else 0.0,
		"target_obstacles": 0,
		"star_thresholds": [maxi(1, target_score), int(round(float(target_score) * 1.35 / 25.0)) * 25, int(round(float(target_score) * 1.75 / 25.0)) * 25],
		"star_moves": star_moves,
		"piece_seed": int(stage) * 747796405 + 98765,
		"max_shape_tier": max_shape_tier
	}


## Macera kaybedilebilir olsun (5. tur puanlaması: 364 bot oyununun hiçbiri kaybetmiyordu).
## 30. bölümden sonra hamle sınırı var: açgözlü botun o bölümü bitirdiği hamle ortancasının (STAGE_PAR_BASE)
## 1,4 katı (30. bölüm) ile 1,15 katı (son bölüm) arası. Bot ölçümü (30 oyun): iyi oynayan bot erken
## bölümlerde ~%5, son bölümlerde ~%20 kaybeder. Sınır dolunca hedefler
## tamamlanmadıysa bölüm biter; ödüllü reklamla bir kez +5 hamle alınabilir.
const MOVE_LIMIT_FROM_STAGE: int = 30
const MOVE_LIMIT_FACTOR_EARLY: float = 1.4
const MOVE_LIMIT_FACTOR_LATE: float = 1.15
const REVIVE_EXTRA_MOVES: int = 5
## Her 10. bölüm (40'tan itibaren) "patron bölümü": tahta kısmen dolu başlar.
## 6. tur: ilk hamle sınırı (30) ile ilk patron aynı bölümdeydi, bot %100'den %73'e düşüyordu: ayrıldı.
const BOSS_FROM_STAGE: int = 40
const BOSS_EVERY: int = 10
const BOSS_FILL_RATIO: float = 0.22
## Hamle ortancası boş tahtada ölçüldü; patron tahtası dolu başladığı için sınır biraz geniş.
const BOSS_LIMIT_BONUS: float = 1.1


static func stage_move_limit(stage: int, star_moves: Array) -> int:
	if stage < MOVE_LIMIT_FROM_STAGE or star_moves.size() < 2:
		return 0
	var t: float = clampf(float(stage - MOVE_LIMIT_FROM_STAGE) / float(MAX_STAGE - MOVE_LIMIT_FROM_STAGE), 0.0, 1.0)
	var base: float = float(STAGE_PAR_BASE[stage]) if stage < STAGE_PAR_BASE.size() and STAGE_PAR_BASE[stage] > 0 else float(star_moves[0])
	return maxi(int(star_moves[0]) + 4, int(ceil(base * lerpf(MOVE_LIMIT_FACTOR_EARLY, MOVE_LIMIT_FACTOR_LATE, t))))


const BOSS_PATTERN_NAMES: Array[String] = [
	"Çifte Sütun",
	"Köşe Kaleleri",
	"Merkez Haçı",
	"Dama Kalkanı",
	"Tapınak Kemeri"
]


static func boss_pattern_name(stage: int) -> String:
	return BOSS_PATTERN_NAMES[int(int(stage / 10) % BOSS_PATTERN_NAMES.size())]


static func is_boss_stage(stage: int) -> bool:
	return stage >= BOSS_FROM_STAGE and stage % BOSS_EVERY == 0


## Patron bölümünün başlangıç taşları: tahtanın alt yarısında dağınık, hiçbir satır ya da sütun
## dolu değil ve her satır/sütunda en az 2 boş hücre kalır (ilk hamlede bedava temizleme olmasın).
## Her bölüm için sabit (aynı bölüm her açılışta aynı başlar).
static func boss_initial_cells(stage: int, arch_data: Dictionary) -> Array:
	var rows: int = int(arch_data["rows"])
	var cols: int = int(arch_data["cols"])
	var mask: Array = arch_data["mask"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage) * 2654435761 + 4242
	var primary: Array[Vector2i] = []
	var secondary: Array[Vector2i] = []
	var pattern_id: int = int(int(stage / 10) % 5)
	var mid_r: int = rows / 2
	var mid_c: int = cols / 2
	var active: int = 0
	for r in range(rows):
		for c in range(cols):
			if bool((mask[r] as Array)[c]):
				active += 1
				var pt := Vector2i(c, r)
				var is_pat: bool = false
				match pattern_id:
					0: # Çifte Sütun Kapısı (sol/sağ simetrik sütunlar)
						is_pat = (c == 1 or c == cols - 2) and r >= 1 and r <= rows - 2
					1: # Köşe Kaleleri (4 köşe bölgesinde çapraz savunma)
						is_pat = ((r <= 2 or r >= rows - 3) and (c <= 2 or c >= cols - 3))
					2: # Merkez Haçı (ortada taktiksel artı deseni)
						is_pat = ((absi(r - mid_r) <= 1 and absi(c - mid_c) <= 2) or (absi(c - mid_c) <= 1 and absi(r - mid_r) <= 2))
					3: # Dama Örüntüsü (alt-orta alanda çapraz boşluklar)
						is_pat = (r >= mid_r - 1) and ((r + c) % 2 == 0)
					_: # Tapınak Kemeri (alt ve yan çerçeve kemeri)
						is_pat = (r >= rows - 2) or (r >= mid_r - 1 and (c <= 1 or c >= cols - 2))
				if is_pat:
					primary.append(pt)
				elif r >= mid_r - 1:
					secondary.append(pt)
	# Küçük tahtalarda (Sekizgen 52 hücre) dolgu azalır: 64+ hücrede tam oran, 52'de yarısı.
	var size_scale: float = clampf(float(active - 40) / 24.0, 0.5, 1.0)
	var want: int = int(round(float(active) * BOSS_FILL_RATIO * size_scale))
	var row_free: Dictionary = {}
	var col_free: Dictionary = {}
	for r in range(rows):
		var n: int = 0
		for c in range(cols):
			if bool((mask[r] as Array)[c]):
				n += 1
		row_free[r] = n
	for c in range(cols):
		var n2: int = 0
		for r in range(rows):
			if bool((mask[r] as Array)[c]):
				n2 += 1
		col_free[c] = n2
	var pals: Array[String] = ["ruby", "amber", "jade", "sapphire", "amethyst"]
	var out: Array = []
	# Desen adaylarını ve yedek adayları ayrı ayrı sabit tohumla karıştır (taktiksel kimlik korunur)
	for list_arr in [primary, secondary]:
		for i in range(list_arr.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var t: Vector2i = list_arr[i]
			list_arr[i] = list_arr[j]
			list_arr[j] = t
	var candidates: Array[Vector2i] = []
	candidates.append_array(primary)
	candidates.append_array(secondary)
	for p in candidates:
		if out.size() >= want:
			break
		if int(row_free[p.y]) <= 2 or int(col_free[p.x]) <= 2:
			continue
		row_free[p.y] = int(row_free[p.y]) - 1
		col_free[p.x] = int(col_free[p.x]) - 1
		var cell_d: Dictionary = _make_cell(p.x, p.y, ObstacleType.NONE, pals[rng.randi_range(0, pals.size() - 1)], rng.randi_range(0, 5))
		# Görsel patron taşı işareti (ekonomi/puan/engel değiştirmeden yalnızca statik altın iç çerçeve verir)
		cell_d["boss_tile"] = true
		out.append(cell_d)
	return out


## Yıldız için hamle hedefleri [3 yıldız, 2 yıldız]. Taban: açgözlü botun o bölümü bitirdiği hamle sayısının ortancası (20 oyun).
## slack > 1 cömert (ilk bölümler), < 1 sıkı (son bölümler: 3 yıldız için bottan iyi oynamak gerekir).
const PAR_SLACK_TUTORIAL: float = 2.0
const PAR_SLACK_EARLY: float = 1.3
const PAR_SLACK_LATE: float = 0.75
const PAR_SLACK_DAILY: float = 0.70
const PAR_TWO_STAR: float = 1.6

## Greedy botun bölümü bitirdiği hamle sayısının ortancası (bölüm başına 20 oyun; Grup 12b'de engelsiz
## yeni hedeflerle yeniden ölçüldü: tools/bot_sim.gd mode=campaign stage=N bot=greedy games=20).
## Dizin = bölüm numarası (1-6 öğretici, yıldızı hedeflerden). Üretici değişirse yeniden ölçülmeli.
const STAGE_PAR_BASE: PackedInt32Array = [
	0, 0, 0, 0, 0, 0, 0, 20, 18, 19, 19, 16, 19, 20, 18, 9, 20, 18, 10, 10,
	18, 19, 13, 18, 19, 22, 16, 19, 21, 19, 16, 25, 19, 9, 25, 22, 18, 25, 19, 19,
	19, 18, 24, 19, 22, 18, 21, 23, 22, 19, 26, 22, 22, 21, 18, 19, 19, 22, 20, 22,
	25, 13, 27, 19, 21, 16, 13, 31, 21, 25, 25, 28, 16, 22, 22, 19, 26, 18, 28, 19,
	28, 28, 22, 24, 19, 19, 25, 34, 27, 29, 28, 15, 18, 28, 18, 23, 22, 24, 30, 25,
	30, 30, 30, 28, 26, 22, 31, 31, 28, 31, 34, 13, 30, 25, 31, 30, 27, 39, 31, 23,
	33, 15, 38, 32, 27, 27, 34, 33, 31, 25, 37, 33, 22, 28, 33, 33, 34, 40, 28, 34,
	27, 35, 42, 28, 25, 23, 17, 40, 36, 37, 33, 39, 35, 34, 30, 25, 37, 37, 31, 32,
	31, 31, 36, 31, 31, 28, 22, 36, 37, 27, 28, 19, 38, 34, 40, 38, 33, 46, 37, 31,
	31, 24, 26, 34, 34, 38, 37, 39, 33, 31, 33, 23, 49, 37, 31, 31, 48, 28, 40, 31,
	44
]


static func stage_star_moves(stage: int, goals: Dictionary, slack: float) -> Array:
	if stage < 0 or stage >= STAGE_PAR_BASE.size() or STAGE_PAR_BASE[stage] <= 0:
		return star_moves_for_goals(goals, slack)
	var par3: int = maxi(8, int(round(float(STAGE_PAR_BASE[stage]) * slack)))
	return [par3, int(ceil(float(par3) * PAR_TWO_STAR))]


## Tablo dışı bölümler (öğretici, günlük bulmaca): hedeflerden tahmini hamle sayısı.
## Katsayılar bot ölçümünden (Grup 12b, açgözlü bot): 1 puan ~0.01, 1 satır ~2.6, 1 mücevher ~4 hamle.
## İki hedef aynı anda ilerler ama ikisi birden tamamlanmak zorunda olduğu için daha uzun sürer:
## tahmin = en uzun hedef + diğerlerinin yarısı (günlük bulmacada bot ölçümüyle doğrulandı).
const MOVES_PER_SCORE: float = 1.0 / 100.0
const MOVES_PER_LINE: float = 2.6
const MOVES_PER_GEM: float = 4.0

static func estimate_par_moves(goals: Dictionary) -> float:
	var parts: Array[float] = [
		float(goals.get("score", 0)) * MOVES_PER_SCORE,
		float(goals.get("lines", 0)) * MOVES_PER_LINE,
		float(goals.get("gems", 0)) * MOVES_PER_GEM,
	]
	parts.sort()
	return parts[2] + 0.5 * (parts[0] + parts[1])


static func star_moves_for_goals(goals: Dictionary, slack: float) -> Array:
	var par3: int = maxi(8, int(round(estimate_par_moves(goals) * slack)))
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

	# Günlük bulmaca: engel yok; her gün iki hedefli (orta-zor bir Macera bölümü kadar).
	var kinds: Array = ["gems_score", "lines_gems", "lines_score"]
	var kind: String = str(kinds[rng.randi_range(0, kinds.size() - 1)])
	var goals: Dictionary = {"score": 0, "lines": 0, "gems": 0}
	if kind.contains(GOAL_SCORE):
		goals["score"] = 1000 + rng.randi_range(0, 6) * 100
	if kind.contains(GOAL_LINES):
		goals["lines"] = rng.randi_range(12, 16)
	if kind.contains(GOAL_GEMS):
		goals["gems"] = rng.randi_range(7, 9)
	var target_score: int = int(goals["score"])
	return {
		"mode": MODE_DAILY,
		"scoring_mode": "standard",
		"spawn_dynamic": false,
		"stage": 0,
		"title": "GÜNLÜK %02d/%02d" % [d, m],
		"arch": arch,
		"arch_name": get_architecture_name(arch),
		"biome_name": "Günlük",
		"rows": int(arch_data["rows"]),
		"cols": int(arch_data["cols"]),
		"active_mask": arch_data["mask"],
		"initial_cells": [],
		"goal_kind": _kind_from_goals(goals),
		"target_score": target_score,
		"target_lines": int(goals["lines"]),
		"target_gems": int(goals["gems"]),
		"gem_rate": float(GOAL_TUNING["gem_rate"]) if int(goals["gems"]) > 0 else 0.0,
		"target_obstacles": 0,
		"star_thresholds": [maxi(1, target_score), int(target_score * 1.35), int(target_score * 1.75)],
		"star_moves": star_moves_for_goals(goals, PAR_SLACK_DAILY),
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


## 2) Özel Sonsuz (Grup 12b): engel ve dinamik engel yok. Çeşitlilik farklı tahta şekillerinden,
## parlak Özel Rün taşlarından (temizlenince +250) ve Yıldırım parçasından gelir.
## arch_override >= 0: kaldığın yerden devam ederken aynı tahta şekli kullanılır.
const SPECIAL_ARCHS: Array[int] = [
	ArchType.CLASSIC_8X8,
	ArchType.OCTAGON_SANCTUM,
	ArchType.COURTYARD_RING,
	ArchType.GRAND_9X9,
	ArchType.SACRED_CROSS,
]

static func generate_special_endless_level(arch_override: int = -1) -> Dictionary:
	var seed_now: int = int(Time.get_ticks_usec() & 0x3FFFFFFF) + int(Time.get_unix_time_from_system()) + 777
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_now
	var arch: int = arch_override if SPECIAL_ARCHS.has(arch_override) else SPECIAL_ARCHS[rng.randi_range(0, SPECIAL_ARCHS.size() - 1)]
	var arch_data: Dictionary = build_architecture_mask(arch)
	var rows: int = int(arch_data["rows"])
	var cols: int = int(arch_data["cols"])
	var mask: Array = arch_data["mask"]

	# Başlangıçta 2 parlak Özel Rün taşı (tahtanın aktif hücrelerinde)
	var initial_cells: Array[Dictionary] = []
	for pos in [Vector2i(2, 2), Vector2i(cols - 3, rows - 3)]:
		if bool((mask[pos.y] as Array)[pos.x]):
			var cell: Dictionary = _make_cell(pos.x, pos.y, ObstacleType.NONE, "amber" if pos.x == 2 else "jade", 0 if pos.x == 2 else 3)
			cell["special_rune"] = true
			initial_cells.append(cell)

	return {
		"mode": MODE_SPECIAL_ENDLESS,
		"scoring_mode": MODE_SPECIAL_ENDLESS,
		"spawn_dynamic": false,
		"stage": 0,
		"title": "ÖZEL ∞",
		"arch": arch,
		"arch_name": get_architecture_name(arch),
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
