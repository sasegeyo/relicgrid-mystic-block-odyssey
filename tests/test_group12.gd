extends SceneTree
## Grup 12 (test güveni ve kalan hatalar) doğrulama testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_group12.gd

const TestMode := preload("res://scripts/TestMode.gd")

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _run() -> void:
	await process_frame  # Debug ölçeri sahne ağacına ertelenmiş olarak eklenir.
	var gs = root.get_node("GameState")
	var bp = root.get_node("BattlePass")
	var adm = root.get_node("AdManager")
	var bsm = root.get_node("BoardSaveManager")

	# =========================================================================
	# 1) Test yalıtımı: kayıtlar oyuncunun dosyalarına değil, test klasörüne gider
	# =========================================================================
	_assert(TestMode.is_active(), "Yalıtım: test modu açık")
	var all_paths: Array = [gs.SAVE_PATH, bp.SAVE_PATH, adm.SAVE_PATH, root.get_node("DailyQuests").SAVE_PATH,
		root.get_node("ThemeManager").SETTINGS_PATH, root.get_node("AudioManager").SETTINGS_PATH,
		root.get_node("AnalyticsManager").ANALYTICS_PATH, bsm.SAVED_RUN_TEMPLATE, root.get_node("PerfProbe").LOG_PATH]
	var all_test: bool = true
	for p in all_paths:
		if not str(p).begins_with(TestMode.TEST_DIR):
			all_test = false
			print("  test klasörü dışında: ", p)
	_assert(all_test, "Yalıtım: bütün kayıt yolları user://_test/ altında (%d yol)" % all_paths.size())
	_assert(gs.coins >= 0 and bp.xp == 0 and bp.season_id > 0, "Yalıtım: test temiz kayıtla başladı (sezon XP 0)")

	# =========================================================================
	# 2) Yarım oyun kaydı tip güvenli
	# =========================================================================
	var GameSceneCls = load("res://scenes/GameScene.gd")
	var bad: Dictionary = {"mode": 2, "score": [5], "moves_used": {"a": 1}, "fever_charge": "x", "combo_paused": [true],
		"occupied_cells": "bozuk", "tray_slots": {"0": 1}, "board_rng": [1], "day_key": 7, "free_boosters_given": NAN}
	var clean: Dictionary = GameSceneCls.sanitize_run_data(bad)
	_assert(not clean.has("score") and not clean.has("moves_used") and not clean.has("fever_charge") and not clean.has("combo_paused"), "Kayıt: yanlış tipteki sayı/bayrak alanları atıldı")
	_assert(not clean.has("occupied_cells") and not clean.has("tray_slots") and not clean.has("board_rng") and not clean.has("day_key") and not clean.has("free_boosters_given"), "Kayıt: yanlış tipteki liste/sözlük/NaN alanları atıldı")
	_assert(int(clean.get("mode", -1)) == 2, "Kayıt: sağlam alanlar korundu")

	gs.active_mode = gs.PlayMode.MODE_NORMAL_ENDLESS
	gs.selected_stage = 0
	var payload: Dictionary = {"mode": int(gs.PlayMode.MODE_NORMAL_ENDLESS), "stage": 0, "snapshot_version": 2,
		"score": [5], "moves_used": "on", "combo_streak": {}, "fever_charge": [0.5], "revive_used": [1],
		"occupied_cells": [{"x": [1], "y": 2, "block_type": "buz", "color": 5}, 7, {"x": 3, "y": 3, "color": "jade"}],
		"tray_slots": [{"slot_index": "0", "cells": [["a", 0], [0, 0]]}, {"slot_index": 1, "cells": [[0, 0], [1, 0]], "shape_id": "duo_h"}]}
	bsm.save_run(payload)
	bsm._save_now()
	var g: Control = (load("res://scenes/GameScene.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(3)
	_assert(g.current_score == 0 and g.moves_used == 0, "Kayıt: bozuk alanlarla devam edildi, sayılar varsayılan (0)")
	_assert(bool(g.grid_board.cells[3][3]["occupied"]), "Kayıt: sağlam taş geri yüklendi")
	_assert(not g.piece_tray.slots[1].is_empty() and str(g.piece_tray.slots[1].get("id", "")) == "duo_h", "Kayıt: sağlam tepsi parçası geri yüklendi")
	g.session_ended = true
	bsm.clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
	g.queue_free()
	await _frames(2)

	# =========================================================================
	# 3) Saat ileri-geri: ücretli premium ve ilerleme kaybolmaz, ödül iki kez alınmaz
	# =========================================================================
	bp.debug_day_offset = 0
	bp._sync_season()
	var s0: int = bp.season_id
	bp.premium = true
	bp.xp = 5 * bp.XP_PER_TIER
	bp.claim(1, false)
	bp.claim(1, true)
	var coins_before_jump: int = gs.coins
	# Saat kazayla 40 gün ileri
	bp.debug_day_offset = 40
	bp._sync_season()
	_assert(bp.season_id > s0 and not bp.premium and bp.xp == 0, "Sezon: saat ileri gidince yeni sezon başladı")
	var coins_after_forward: int = gs.coins
	# Saat geri düzeltildi
	bp.debug_day_offset = 0
	bp._sync_season()
	_assert(bp.season_id == s0 and bp.premium, "Sezon: saat geri alınınca ücretli premium geri geldi")
	_assert(bp.xp == 5 * bp.XP_PER_TIER, "Sezon: saat geri alınınca XP geri geldi (%d)" % bp.xp)
	_assert(bp.is_claimed(1, false) and bp.is_claimed(1, true), "Sezon: alınmış ödüller alınmış olarak kaldı")
	var coins_back: int = gs.coins
	bp.claim(1, false)
	_assert(gs.coins == coins_back, "Sezon: aynı ödül ikinci kez alınamadı")
	# İleri-geri tekrar: ileri gidince otomatik dağıtılanlar ikinci kez verilmez
	bp.debug_day_offset = 40
	bp._sync_season()
	bp.debug_day_offset = 0
	bp._sync_season()
	_assert(gs.coins == coins_back, "Sezon: ikinci ileri-geri gidişte altın tekrar verilmedi (%d → %d)" % [coins_back, gs.coins])
	_assert(coins_after_forward >= coins_before_jump, "Sezon: ileri geçişte alınmamış ödüller kaybolmadı")
	# Kayıt / yükleme arşivi korur
	bp.debug_day_offset = 40
	bp._sync_season()
	bp._save_now()
	bp._load()
	_assert(bp.season_archive.has(str(s0)), "Sezon: arşiv kayda yazıldı ve geri okundu")
	bp.debug_day_offset = 0
	bp._sync_season()
	_assert(bp.premium and bp.season_id == s0, "Sezon: yeniden yüklemeden sonra da premium geri geldi")
	_assert(bp.season_archive.size() <= bp.SEASON_ARCHIVE_MAX, "Sezon: arşiv sınırlı")

	# =========================================================================
	# 4) Hediye Çarkı: çevrilmeden kapanırsa ödül sonra verilir, iki kez verilmez
	# =========================================================================
	var GiftWheelCls = load("res://scripts/GiftWheel.gd")
	var coin_idx: int = 2  # 50 altın
	var coins0: int = gs.coins
	var tx: String = adm.begin_wheel_reward(coin_idx)
	_assert(tx != "" and str(adm.pending_wheel.get("tx", "")) == tx, "Çark: sonuç açılışta kaydedildi")
	var SafeSaveCls = load("res://scripts/SafeSave.gd")
	var disk: Variant = SafeSaveCls.read_json(adm.SAVE_PATH)
	_assert(typeof(disk) == TYPE_DICTIONARY and str((disk as Dictionary).get("pending_wheel", {}).get("tx", "")) == tx, "Çark: bekleyen ödül hemen diske yazıldı")
	# Uygulama kapandı, yeniden açıldı
	adm._load()
	adm._pending_notices.clear()
	adm._grant_pending_wheel()
	var gained: int = gs.coins - coins0
	_assert(gained >= 10, "Çark: kapanıştan sonra ödül verildi (+%d)" % gained)
	_assert(adm.pending_wheel.is_empty() and adm._pending_notices.size() == 1, "Çark: bekleyen kayıt temizlendi, oyuncuya bildirildi")
	gs.apply_reward_once(tx, GiftWheelCls.reward_of(GiftWheelCls.segment(coin_idx)))
	_assert(gs.coins - coins0 == gained, "Çark: aynı ödül ikinci kez verilmedi")
	# Normal akış: çark çevrilip ödül alınınca bekleyen kayıt kalmaz
	var wheel: Control = GiftWheelCls.new()
	root.add_child(wheel)
	await _frames(1)
	_assert(not adm.pending_wheel.is_empty(), "Çark: açılınca bekleyen ödül var")
	var c1: int = gs.coins
	var b1: int = 0
	for bid in ["hammer", "rotate", "refresh", "bomb"]:
		b1 += gs.get_booster_count(bid)
	wheel._grant(GiftWheelCls.segment(wheel._won_index))
	var b2: int = 0
	for bid in ["hammer", "rotate", "refresh", "bomb"]:
		b2 += gs.get_booster_count(bid)
	_assert(adm.pending_wheel.is_empty() and (gs.coins > c1 or b2 > b1), "Çark: ödül verildi, bekleyen kayıt temizlendi")
	adm._grant_pending_wheel()
	_assert(gs.coins >= c1 and adm._pending_notices.size() == 1, "Çark: verilmiş ödül açılışta tekrar verilmedi")
	wheel.queue_free()

	# =========================================================================
	# 5) İşlem kimliği listesi daha uzun süre korur
	# =========================================================================
	_assert(gs.MAX_APPLIED_REWARD_TXS >= 1000 and bp.MAX_APPLIED_XP_TXS >= 1000, "Ödül kimliği: liste sınırı 1000")

	await _frames(2)
	print("\n=== GRUP 12: %d hata ===" % _failures.size())
	quit(1 if _failures.size() > 0 else 0)
