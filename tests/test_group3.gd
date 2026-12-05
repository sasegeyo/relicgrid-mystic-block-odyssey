extends SceneTree
## Grup 3 (Oynanış ayarı) doğrulama testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/test_group3.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var LevelGen := load("res://scripts/LevelGenerator.gd")
	var BlockSpawnerCls := load("res://scripts/BlockSpawner.gd")
	var PieceTrayCls := load("res://scripts/PieceTray.gd")
	var GridBoardCls := load("res://scripts/GridBoard.gd")
	var PieceLib := load("res://scripts/PieceLibrary.gd")
	var analytics = root.get_node("AnalyticsManager")

	# 1) A/B varsayılanları ve mevcut grup tanımlarının korunması
	_assert(analytics.AB_TESTS["difficulty_ramp"].has("A") and analytics.AB_TESTS["difficulty_ramp"].has("B") and analytics.AB_TESTS["difficulty_ramp"].has("C"), "difficulty_ramp A/B/C tanımları korunuyor")
	_assert(analytics.AB_TESTS["fever_charge"].has("A") and analytics.AB_TESTS["fever_charge"].has("B") and analytics.AB_TESTS["fever_charge"].has("C"), "fever_charge A/B/C tanımları korunuyor")
	_assert(analytics.AB_TESTS["combo_curve"].has("A") and analytics.AB_TESTS["combo_curve"].has("B"), "combo_curve A/B tanımları korunuyor")
	# Önerilen gruplar sadece yedek değer; deney rastgele atamayla sürer (herkes tek gruba zorlanmaz)
	_assert(str(analytics.AB_DEFAULTS["difficulty_ramp"]) == "C" and str(analytics.AB_DEFAULTS["fever_charge"]) == "C" and str(analytics.AB_DEFAULTS["combo_curve"]) == "B", "önerilen A/B grupları kayıtlı")
	for tname in ["difficulty_ramp", "fever_charge", "combo_curve"]:
		_assert((analytics.AB_TESTS[tname] as Dictionary).has(analytics.ab_group(tname)), "%s deneyi geçerli bir gruba atanmış" % tname)
	analytics.ab_assignments["difficulty_ramp"] = "C"

	# 2) Sonsuz mod, usta tavanı: hamleye bağlı zorluk eğrisi (ilk 200 hamlede 0)
	_assert(is_equal_approx(PieceTrayCls.difficulty_for_moves(0), 0.0), "moves=0 -> d=0")
	_assert(is_equal_approx(PieceTrayCls.difficulty_for_moves(200), 0.0), "moves=200 -> d=0 (ilk 200 hamle değişmez)")
	_assert(is_equal_approx(PieceTrayCls.difficulty_for_moves(600), 0.25), "moves=600 -> d=0.5*0.5=0.25")
	_assert(is_equal_approx(PieceTrayCls.difficulty_for_moves(1000), 0.5), "moves=1000 -> d=1.0*0.5=0.5")
	_assert(is_equal_approx(PieceTrayCls.difficulty_for_moves(2000), 0.5), "moves=2000 -> d clamped at 0.5")

	# BlockSpawner ağırlık katsayısı: oversized × (1 + 2 * d)
	var sp = BlockSpawnerCls.new(42)
	var big_shape = null
	for s in sp._catalog:
		if s.is_oversized:
			big_shape = s
			break
	_assert(big_shape != null, "oversized şekil mevcut")
	sp.difficulty = 0.0
	var w0: float = sp._weight_of(big_shape)
	sp.difficulty = 0.5
	var w_half: float = sp._weight_of(big_shape)
	_assert(is_equal_approx(w_half, w0 * 2.0), "d=0.5 iken büyük parça ağırlığı ×(1 + 2*0.5) = ×2.0")

	# 3) Kombo zinciri: bir zincir boyunca en fazla 1 kurtarıcı parça
	var board = GridBoardCls.new()
	board._pool_tile_tex = board._build_tile_fx_texture(4)
	var tray = PieceTrayCls.new()
	board.setup_from_level(LevelGen.generate_normal_endless_level())
	tray.setup_tray(board, 12345, 2, false)
	# Bir satırda 7 hücre doldur (kurtarıcı parça mevcut olsun, doluluk < %65)
	for c in range(7):
		board.cells[0][c]["occupied"] = true
	board.streak_count = 2
	tray.current_moves_hint = 300  # kombo sınırı sadece 200 hamleden sonra (usta oyun)
	tray._combo_rescue_piece_given = false
	var saw_first_rescue: bool = false
	for _i in range(20):
		tray.refill_tray()
		if tray._combo_rescue_piece_given:
			saw_first_rescue = true
			break
	_assert(saw_first_rescue, "kombo zincirinde ilk kurtarıcı parça verilebiliyor")
	# İkinci tepsi yenilemesinde allow_rescue_boost = false olmalı -> last_trio_used_rescue false kalmalı (<%65 doluluk)
	tray.refill_tray()
	_assert(not tray._block_spawner.last_trio_used_rescue, "kombo zincirinde ikinci kurtarıcı parça verilmiyor")
	# Zincir kopunca hak sıfırlanmalı
	board.streak_count = 0
	board.combo_paused = false
	tray.refill_tray()
	_assert(not tray._combo_rescue_piece_given, "kombo kopunca kurtarıcı hakkı sıfırlanır")

	# 4) Yıldız hedefleri ve geç bölüm slack
	_assert(is_equal_approx(LevelGen.PAR_SLACK_LATE, 0.75), "PAR_SLACK_LATE == 0.75")
	_assert(LevelGen.STAGE_PAR_BASE.size() == 201, "STAGE_PAR_BASE 201 elemanlı")

	# 5) Ani zorlaşan bölümler: OBSTACLE_RESEED ve 12/45 engel azaltma
	for st in [45, 78, 94, 113, 119, 158, 162, 163, 189]:
		_assert(LevelGen.OBSTACLE_RESEED.has(st), "OBSTACLE_RESEED içinde bölüm %d var" % st)
	var lvl12: Dictionary = LevelGen.generate_campaign_level(12)
	var lvl45: Dictionary = LevelGen.generate_campaign_level(45)
	_assert(int(lvl12["target_obstacles"]) == 2, "Bölüm 12 engel sayısı azaltıldı (2)")
	_assert(int(lvl45["target_obstacles"]) == 3, "Bölüm 45 engel sayısı azaltıldı (3)")

	# 6) Günlük bulmaca: PAR_SLACK_DAILY = 0.70, engel sayısı 10-13 (veya küçük mimaride güvenli tavan)
	_assert(is_equal_approx(LevelGen.PAR_SLACK_DAILY, 0.70), "PAR_SLACK_DAILY == 0.70")
	var daily_min: int = 999
	var daily_max: int = 0
	for day in range(1, 31):
		var dl: Dictionary = LevelGen.generate_daily_level({"year": 2026, "month": 12, "day": day})
		var oc: int = int(dl["target_obstacles"])
		daily_min = mini(daily_min, oc)
		daily_max = maxi(daily_max, oc)
	_assert(daily_min >= 10 and daily_max <= 13, "Günlük engel sayısı 10-13 aralığında (ölçülen: %d..%d)" % [daily_min, daily_max])

	# 7) Özel Sonsuz seri çarpanı en fazla x4 (A/B grubu A=[0.45, 6.0] olsa bile!)
	analytics.ab_assignments["combo_curve"] = "A"
	board.setup_from_level(LevelGen.generate_special_endless_level())
	# Satır 7'yi 7 hücre doldurup tek parça ile temizleyelim, streak_count=20 yapalım
	for r in range(8):
		for c in range(8):
			board.cells[r][c]["occupied"] = false
			board.cells[r][c]["obstacle"] = 0
	for c in range(7):
		board.cells[7][c]["occupied"] = true
	board.streak_count = 20
	var mono: Dictionary = PieceLib.get_shape_by_id("mono_1")
	var sum: Dictionary = board.place_piece(mono, Vector2i(7, 7))
	_assert(float(sum.get("streak_mult", 0.0)) <= 4.0, "Özel Sonsuz seri çarpanı en fazla x4 (ölçülen: %.2f)" % float(sum.get("streak_mult", 0.0)))

	board.free()
	tray.free()

	if _failures.is_empty():
		print("ALL GROUP 3 TESTS PASSED!")
		quit(0)
	else:
		print("GROUP 3 TESTS FAILED: %d" % _failures.size())
		quit(1)
