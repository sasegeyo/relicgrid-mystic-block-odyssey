extends SceneTree
## Grup 5 (Kayıt güvenliği ve ekonomik doğruluk) doğrulama testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/test_group5.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _collect_labels(node: Node, out: Array[Label]) -> void:
	if node is Label:
		out.append(node)
	for ch in node.get_children():
		_collect_labels(ch, out)


func _initialize() -> void:
	call_deferred("_run")


func _tray_signature(tray) -> Array:
	var sig: Array = []
	for s in tray.slots:
		if typeof(s) == TYPE_DICTIONARY and not (s as Dictionary).is_empty():
			sig.append("%s:%s" % [str(s.get("id", "")), str(s.get("palette_id", ""))])
		else:
			sig.append("")
	return sig


func _run() -> void:
	var gs = root.get_node("GameState")
	var bsm = root.get_node("BoardSaveManager")
	var bp = root.get_node("BattlePass")
	var dq = root.get_node("DailyQuests")
	var adm = root.get_node("AdManager")
	var an = root.get_node("AnalyticsManager")
	var tm = root.get_node("ThemeManager")
	var SafeSaveCls := load("res://scripts/SafeSave.gd")
	var BlockSpawnerCls := load("res://scripts/BlockSpawner.gd")
	var LocaleDataCls := load("res://scripts/LocaleData.gd")
	var GameScenePacked: PackedScene = load("res://scenes/GameScene.tscn")

	tm.lang = "tr"
	an.consent_granted = true
	an.has_consent_decision = true

	# =========================================================================
	# 1) Kaydet -> yükle -> devam: sonraki tepsi, Fever ve kombo durumu aynı
	# =========================================================================
	bsm.clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
	gs.active_mode = gs.PlayMode.MODE_NORMAL_ENDLESS
	gs.selected_stage = 0
	var g1: Control = GameScenePacked.instantiate()
	root.add_child(g1)

	# Deterministik durum oluştur: Fever, kombo (paused + rescue), turn_counter, tray hint/rescue
	g1.grid_board.streak_count = 4
	g1.grid_board.moves_since_clear = 2
	g1.grid_board.round_had_clear = false
	g1.grid_board.round_moves = 2
	g1.grid_board.combo_paused = true
	g1.grid_board.combo_rescue_used = true
	g1.grid_board.fever_charge = 0.6
	g1.grid_board.fever_moves_left = 3
	g1.grid_board._turn_counter = 11
	g1.moves_used = 11
	g1.current_score = 1450
	g1.piece_tray.current_moves_hint = 11
	g1.piece_tray._combo_rescue_piece_given = true
	g1.piece_tray.record_zone = true
	g1._revive_used = true
	g1.save_current_progress()
	bsm._save_now()

	# Kesintisiz oyunda bir sonraki tepsi ne olacaktı?
	g1.piece_tray.refill_tray()
	var expected_next_tray: Array = _tray_signature(g1.piece_tray)
	g1.queue_free()

	# Yeni sahne aç -> kayıttan devam et
	var g2: Control = GameScenePacked.instantiate()
	root.add_child(g2)
	_assert(g2.grid_board.streak_count == 4, "RunSnapshot: streak_count korundu (4)")
	_assert(g2.grid_board.moves_since_clear == 2, "RunSnapshot: moves_since_clear korundu (2)")
	_assert(g2.grid_board.combo_paused == true, "RunSnapshot: combo_paused korundu (true)")
	_assert(g2.grid_board.combo_rescue_used == true, "RunSnapshot: combo_rescue_used korundu (true)")
	_assert(g2.grid_board.round_moves == 2, "RunSnapshot: round_moves korundu (2)")
	_assert(g2.grid_board.round_had_clear == false, "RunSnapshot: round_had_clear korundu (false)")
	_assert(is_equal_approx(g2.grid_board.fever_charge, 0.6), "RunSnapshot: fever_charge korundu (0.6)")
	_assert(g2.grid_board.fever_moves_left == 3, "RunSnapshot: fever_moves_left korundu (3)")
	_assert(g2.grid_board._turn_counter == 11, "RunSnapshot: board_turn_counter korundu (11)")
	_assert(g2.piece_tray._combo_rescue_piece_given == true, "RunSnapshot: _combo_rescue_piece_given korundu")
	_assert(g2.piece_tray.current_moves_hint == 11, "RunSnapshot: current_moves_hint korundu (11)")
	_assert(g2.piece_tray.record_zone == true, "RunSnapshot: record_zone korundu")
	_assert(g2._revive_used == true, "Canlanma hakkı kapatıp açınca yenilenmiyor (_revive_used=true)")

	# Aynı noktadan sonraki tepsiyi üret -> kesintisiz oyunla birebir aynı olmalı!
	g2.piece_tray.refill_tray()
	var resumed_next_tray: Array = _tray_signature(g2.piece_tray)
	_assert(resumed_next_tray == expected_next_tray, "RunSnapshot: sonraki tepsi kesintisiz oyunla birebir aynı (%s == %s)" % [str(resumed_next_tray), str(expected_next_tray)])

	# =========================================================================
	# 2) Son tepsi parçasından sonra kaydedilen oyun + boş tepsi kaydı
	# =========================================================================
	# Boş tepsi kaydı senaryosu: RNG durumu kaydedilmiş ama tray_slots boş
	var rng_snap: Dictionary = g2.piece_tray.export_rng_state()
	var empty_tray_payload: Dictionary = {
		"snapshot_version": 2,
		"mode": int(gs.PlayMode.MODE_NORMAL_ENDLESS),
		"stage": 0,
		"score": 500,
		"moves_used": 6,
		"combo_streak": 0,
		"moves_since_clear": 0,
		"occupied_cells": g2.grid_board.export_occupied_cells(),
		"tray_rng": rng_snap,
		"tray_slots": []
	}
	bsm.save_run(empty_tray_payload)
	bsm._save_now()
	# Kesintisiz tarafta o RNG'den üretilecek tepsi:
	g2.piece_tray.import_rng_state(rng_snap)
	g2.piece_tray.refill_tray()
	var expected_from_empty: Array = _tray_signature(g2.piece_tray)
	g2.queue_free()

	var g2_empty: Control = GameScenePacked.instantiate()
	root.add_child(g2_empty)
	var resumed_from_empty: Array = _tray_signature(g2_empty.piece_tray)
	_assert(not g2_empty.piece_tray.is_tray_empty(), "Boş tepsi kaydı yüklendiğinde tepsi doluyor")
	_assert(resumed_from_empty == expected_from_empty, "Boş tepsi kaydı RNG ile birebir aynı tepsiyi üretiyor")

	# Son tepsi parçası yerleştirildiğinde (turn_finished) kayıt tepsi yenilendikten sonra alınır:
	g2_empty.piece_tray.slots[0] = {}
	g2_empty.piece_tray.slots[1] = {}
	g2_empty.grid_board.streak_count = 2
	g2_empty.grid_board.round_had_clear = false
	var last_piece: Dictionary = g2_empty.piece_tray.slots[2]
	var placed_ok: bool = false
	for r in range(g2_empty.grid_board.rows):
		for c in range(g2_empty.grid_board.cols):
			if g2_empty.grid_board.can_place_piece(last_piece, Vector2i(c, r)):
				var summ: Dictionary = g2_empty.grid_board.place_piece(last_piece, Vector2i(c, r))
				g2_empty.piece_tray.slots[2] = {}
				g2_empty.piece_tray.piece_placed_from_tray.emit(summ)
				g2_empty.grid_board.end_round()
				g2_empty.piece_tray.refill_tray()
				g2_empty.piece_tray.turn_finished.emit(summ, true)
				placed_ok = true
				break
		if placed_ok:
			break
	bsm._save_now()
	var after_last_saved: Dictionary = bsm.load_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
	_assert(placed_ok and (after_last_saved.get("tray_slots", []) as Array).size() == 3, "Son tepsi parçasından sonra kayıt yeni 3 parçalı tepsiyle alınıyor")
	g2_empty.queue_free()
	bsm.clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)

	# =========================================================================
	# 3) Eski sürüm (snapshot_version yok) yarım oyun kaydı hatasız yükleniyor
	# =========================================================================
	var v1_payload: Dictionary = {
		"mode": int(gs.PlayMode.MODE_NORMAL_ENDLESS),
		"stage": 0,
		"score": 880,
		"moves_used": 9,
		"combo_streak": 3,
		"moves_since_clear": 1,
		"revive_used": true,
		"occupied_cells": [{"x": 0, "y": 0, "color": "jade", "block_type": 0, "block_value": 1, "rune_id": 0}],
		"tray_slots": [{"slot_index": 0, "shape_id": "mono_1", "cells": [[0, 0]], "color": "jade", "rune_id": 0}]
	}
	bsm.save_run(v1_payload)
	bsm._save_now()
	var g_v1: Control = GameScenePacked.instantiate()
	root.add_child(g_v1)
	_assert(g_v1.current_score == 880, "Eski sürüm (v1) kayıt skoru yüklendi (880)")
	_assert(g_v1.grid_board.streak_count == 3, "Eski sürüm (v1) kayıt kombo yüklendi (3)")
	_assert(g_v1.grid_board.fever_charge == 0.0 and g_v1.grid_board.fever_moves_left == 0, "Eski sürüm (v1) Fever varsayılanla yüklendi")
	_assert(g_v1._revive_used == true, "Eski sürüm (v1) revive_used yüklendi")
	g_v1.queue_free()
	bsm.clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)

	# =========================================================================
	# 4) 6000 puan: canlanmalı ve canlanmasız toplam altın, LP ve XP aynı (±1)
	# =========================================================================
	var saved_milestones: int = adm._milestones_claimed
	adm._milestones_claimed = 0  # bonus %0 iken kesin karşılaştırma
	var r_direct: Dictionary = gs.record_endless_run(6000, false, 0)
	var r_part1: Dictionary = gs.record_endless_run(3000, false, 0)
	var r_part2: Dictionary = gs.record_endless_run(6000, false, 3000)
	var coins_direct: int = int(r_direct["coin_gain"])
	var coins_revive: int = int(r_part1["coin_gain"]) + int(r_part2["coin_gain"])
	var lp_direct: int = int(r_direct["league_gain"])
	var lp_revive: int = int(r_part1["league_gain"]) + int(r_part2["league_gain"])
	_assert(absi(coins_direct - coins_revive) <= 1, "6000 puan altın: canlanmasız=%d, canlanmalı=%d (fark <= 1)" % [coins_direct, coins_revive])
	_assert(absi(lp_direct - lp_revive) <= 1, "6000 puan LP: canlanmasız=%d, canlanmalı=%d (fark <= 1)" % [lp_direct, lp_revive])

	bp.xp = 0
	var xp_direct: int = bp.award_game_xp(6000, false, 0, false, 0)
	bp.xp = 0
	var xp_p1: int = bp.award_game_xp(3000, false, 0, false, 0)
	var xp_p2: int = bp.award_game_xp(6000, false, 0, false, 3000)
	_assert(xp_direct == xp_p1 + xp_p2, "6000 puan BattlePass XP: canlanmasız=%d, canlanmalı=%d" % [xp_direct, xp_p1 + xp_p2])

	# Macera: başarısız deneme sonrası canlanıp kazanınca önceki ödeme düşülür
	var test_stage: int = 199
	gs.stage_stars.erase(str(test_stage))
	var fail_r: Dictionary = gs.record_failed_attempt_points(600, 0)
	var win_after_fail: Dictionary = gs.record_campaign_victory(test_stage, 1000, 3, int(fail_r["coin_gain"]), int(fail_r["league_gain"]))
	gs.stage_stars.erase(str(test_stage))
	var win_clean: Dictionary = gs.record_campaign_victory(test_stage, 1000, 3, 0, 0)
	_assert(int(fail_r["coin_gain"]) + int(win_after_fail["coin_gain"]) == int(win_clean["coin_gain"]), "Macera canlanma sonrası altın toplamı canlanmasızla eşit")
	_assert(int(fail_r["league_gain"]) + int(win_after_fail["league_gain"]) == int(win_clean["league_gain"]), "Macera canlanma sonrası LP toplamı canlanmasızla eşit")
	adm._milestones_claimed = saved_milestones

	# İstatistikler canlanma sonrası iki kez sayılmıyor
	var games_before: int = gs.stat_games_played
	var score_before: int = gs.stat_total_score
	gs.record_game_finished_stat(3000, false, 0)
	gs.record_game_finished_stat(6000, true, 3000)
	_assert(gs.stat_games_played == games_before + 1, "Canlanma sonrası stat_games_played 1 kez arttı")
	_assert(gs.stat_total_score == score_before + 6000, "Canlanma sonrası stat_total_score yalnızca 6000 arttı")

	# =========================================================================
	# 5) SafeSave: bozuk asıl dosya sağlam .bak'ın üzerine yazılmıyor
	# =========================================================================
	var test_path: String = preload("res://scripts/TestMode.gd").p("user://test_group5_safesave.json")
	SafeSaveCls.remove(test_path)
	var abs_tp: String = ProjectSettings.globalize_path(test_path)
	if FileAccess.file_exists(test_path + ".corrupt"):
		DirAccess.remove_absolute(abs_tp + ".corrupt")

	_assert(SafeSaveCls.write_json(test_path, {"ver": 1, "ok": true}), "SafeSave 1. yazım başarılı")
	_assert(SafeSaveCls.write_json(test_path, {"ver": 2, "ok": true}), "SafeSave 2. yazım başarılı (.bak oluştu)")
	var bak_before: Variant = SafeSaveCls.read_json_single(test_path + ".bak", test_path)
	_assert(bak_before is Dictionary and int(bak_before.get("ver", 0)) == 1, "SafeSave .bak her kayıtta döndü (ver=1)")

	# Asıl dosyayı boz
	var cf := FileAccess.open(test_path, FileAccess.WRITE)
	cf.store_string("{BOZUK_JSON!!!")
	cf.close()

	# Yeni kayıt yaz -> bozuk dosya .corrupt olmalı, .bak hala ver=1 (sağlam) kalmalı!
	_assert(SafeSaveCls.write_json(test_path, {"ver": 3, "ok": true}), "SafeSave bozuk dosya varken yeni yazım başarılı")
	var bak_after: Variant = SafeSaveCls.read_json_single(test_path + ".bak", test_path)
	_assert(bak_after is Dictionary and int(bak_after.get("ver", 0)) == 1, "Bozuk asıl dosya sağlam .bak'ın üzerine YAZILMADI (hala ver=1)")
	_assert(FileAccess.file_exists(test_path + ".corrupt"), "Bozuk asıl dosya .corrupt olarak saklandı")
	SafeSaveCls.remove(test_path)
	if FileAccess.file_exists(test_path + ".corrupt"):
		DirAccess.remove_absolute(abs_tp + ".corrupt")

	# =========================================================================
	# 6) Aynı ödül kimliği iki kez uygulanmıyor
	# =========================================================================
	var c0: int = gs.coins
	var tx_test: String = "test_g5:unique:%d" % Time.get_ticks_usec()
	_assert(gs.apply_reward_once(tx_test, {"coins": 50, "coins_apply_bonus": false}, false) == true, "İlk ödül kimliği uygulandı")
	_assert(gs.coins == c0 + 50, "İlk ödül altını eklendi (+50)")
	_assert(gs.apply_reward_once(tx_test, {"coins": 50, "coins_apply_bonus": false}, false) == false, "Aynı ödül kimliği ikinci kez reddedildi")
	_assert(gs.coins == c0 + 50, "İkinci çağrıda altın artmadı")

	# DailyQuests: yarım kalmış kayıt simülasyonu (claimed tekrar false olsa bile ikinci kez ödül yok)
	dq._sync_day()
	dq.quests[0]["progress"] = int(dq.quests[0]["target"])
	dq.quests[0]["claimed"] = false
	gs.applied_reward_txs.erase(dq._quest_tx_id(0))
	var dq_coins0: int = gs.coins
	var dq_xp0: int = bp.xp
	_assert(dq.claim(0) == true, "Günlük görev ilk alım başarılı")
	var dq_coins1: int = gs.coins
	var dq_xp1: int = bp.xp
	_assert(dq_coins1 > dq_coins0 and dq_xp1 > dq_xp0, "Günlük görev ilk alımda altın ve XP verdi")
	dq.quests[0]["claimed"] = false  # kayıt kesilmesi simülasyonu
	_assert(dq.claim(0) == false, "Günlük görev aynı kimlikle ikinci kez verilmedi")
	_assert(gs.coins == dq_coins1 and bp.xp == dq_xp1, "Günlük görev ikinci çağrıda altın/XP artmadı")

	# BattlePass: yarım kalmış kayıt simülasyonu
	bp.xp = bp.XP_PER_TIER * 2
	bp.claimed_free.erase(1)
	gs.applied_reward_txs.erase(bp._tx_id(1, false))
	var bp_coins0: int = gs.coins
	_assert(bp.claim(1, false) == true, "BattlePass kademe 1 ilk alım başarılı")
	var bp_coins1: int = gs.coins
	bp.claimed_free.erase(1)  # kayıt kesilmesi simülasyonu
	_assert(bp.claim(1, false) == false, "BattlePass kademe 1 aynı kimlikle ikinci kez verilmedi")
	_assert(gs.coins == bp_coins1, "BattlePass ikinci çağrıda altın artmadı")

	# =========================================================================
	# 7) Tekrar oynanan günlük bulmaca ve öğretici altın vermiyor
	# =========================================================================
	gs.last_daily_completed_key = gs.get_today_key()
	bsm.clear_saved_run(int(gs.PlayMode.DAILY_MOSAIC), 0)
	gs.active_mode = gs.PlayMode.DAILY_MOSAIC
	gs.selected_stage = 0
	var g_daily: Control = GameScenePacked.instantiate()
	root.add_child(g_daily)
	var coins_before_daily: int = gs.coins
	g_daily._on_piece_placed({
		"placed": true, "score_gained": 200, "coins_gained": 20, "lines_cleared": 2,
		"streak_count": 2, "obstacles_broken": 0, "occupied_count": 0,
		"combo_factor": 1.5, "streak_mult": 1.25
	})
	_assert(gs.coins == coins_before_daily, "Tekrar oynanan günlük bulmaca satır/All-Clear altını vermedi")
	g_daily._trigger_stage_clear()
	var dl_labels: Array[Label] = []
	_collect_labels(g_daily._modal_box, dl_labels)
	var has_practice_note: bool = false
	for l in dl_labels:
		if l.text == "Antrenman: ödül yok":
			has_practice_note = true
			break
	_assert(has_practice_note, "Tekrar oynanan günlük sonuç ekranında 'Antrenman: ödül yok' notu var")
	_assert(LocaleDataCls.translate_text("Antrenman: ödül yok", "en") != "Antrenman: ödül yok", "LocaleData EN karşılığı var: 'Antrenman: ödül yok'")
	g_daily.queue_free()

	# Tekrar oynanan öğretici altın vermiyor + kapatma butonu öğreticiyi gerçekten bitiriyor
	gs.tutorial_coins_claimed = true
	bsm.clear_saved_run(int(gs.PlayMode.CAMPAIGN), 1)
	gs.active_mode = gs.PlayMode.CAMPAIGN
	gs.selected_stage = 1
	var g_tut: Control = GameScenePacked.instantiate()
	root.add_child(g_tut)
	g_tut._start_tutorial_step(0)
	var coins_before_tut: int = gs.coins
	g_tut._on_piece_placed({
		"placed": true, "score_gained": 120, "coins_gained": 10, "lines_cleared": 1,
		"streak_count": 1, "obstacles_broken": 0, "occupied_count": 0,
		"combo_factor": 1.0, "streak_mult": 1.0
	})
	_assert(gs.coins == coins_before_tut, "Tekrar oynanan öğretici altın vermedi")
	g_tut._start_tutorial_step(1)
	_assert(g_tut._tut_step == 1 and not g_tut.grid_board.tutorial_cells.is_empty(), "Öğretici adımı 1 aktif")
	g_tut.skip_tutorial()
	_assert(g_tut._tut_step == -1 and g_tut.grid_board.tutorial_cells.is_empty(), "Öğretici kapatma zorunlu alanları kaldırdı ve öğreticiyi bitirdi")
	_assert(not g_tut.piece_tray.is_tray_empty(), "Öğretici kapatılınca normal tepsi doldu")
	g_tut.queue_free()
	bsm.clear_saved_run(int(gs.PlayMode.CAMPAIGN), 1)

	# =========================================================================
	# 8) Oyunu bitiren hamlenin satırları günlük göreve sayılıyor
	# =========================================================================
	dq.quests = [
		{"type": "lines", "text": "15 satır temizle", "target": 15, "progress": 0, "xp": 60, "coins": 20, "claimed": false, "max_type": false},
		{"type": "combo", "text": "2 kez aynı anda 2+ satır temizle", "target": 2, "progress": 0, "xp": 70, "coins": 25, "claimed": false, "max_type": false},
		{"type": "games", "text": "2 oyun bitir", "target": 2, "progress": 0, "xp": 60, "coins": 20, "claimed": false, "max_type": false}
	]
	bsm.clear_saved_run(int(gs.PlayMode.CAMPAIGN), 7)
	gs.active_mode = gs.PlayMode.CAMPAIGN
	gs.selected_stage = 7
	var g_fin: Control = GameScenePacked.instantiate()
	root.add_child(g_fin)
	g_fin.current_score = g_fin.target_score
	g_fin.broken_obstacles = g_fin.target_obstacles
	g_fin.lines_done = maxi(0, g_fin.target_lines - 2)  # bu hamlenin 2 satırı hedefi tamamlar
	g_fin.gems_collected = g_fin.target_gems
	g_fin._on_piece_placed({
		"placed": true, "score_gained": 300, "coins_gained": 0, "lines_cleared": 2,
		"streak_count": 1, "obstacles_broken": 0, "occupied_count": 5,
		"combo_factor": 1.5, "streak_mult": 1.0
	})
	_assert(g_fin.session_ended == true, "Son hamle bölümü bitirdi")
	_assert(int(dq.quests[0]["progress"]) == 2, "Oyunu bitiren hamlenin satırları günlük göreve sayıldı (2)")
	_assert(int(dq.quests[1]["progress"]) == 1, "Oyunu bitiren hamlenin kombosu günlük göreve sayıldı (1)")
	g_fin.queue_free()
	bsm.clear_saved_run(int(gs.PlayMode.CAMPAIGN), 7)

	# =========================================================================
	# 9) Hediyeli reklam ads_watched'ı 1 artırıyor (çift sayım yok)
	# =========================================================================
	var ads_w0: int = int(an.stats["ads_watched"])
	an.log_event("ad_watched", {"type": "gifted_interstitial", "placement": "mid_game"})
	an.log_event("interstitial_shown", {"placement": "mid_game"})
	_assert(int(an.stats["ads_watched"]) == ads_w0 + 1, "Hediyeli reklam ads_watched'ı yalnızca 1 artırdı")

	# =========================================================================
	# 10) BlockSpawner son çare parça seti: is_trio_solvable veya en az 2 sığan parça
	# =========================================================================
	var sp = BlockSpawnerCls.new(42)
	var tight: Array[Array] = []
	for r in range(8):
		var row: Array = []
		for c in range(8):
			# 4 izole 1x1 boşluk: tek parça satır temizlemez, ana arama 25 denemede tıkanıp son çareye düşer
			var is_hole: bool = (r == 0 or r == 2) and (c == 0 or c == 2)
			row.append(0 if is_hole else 1)
		tight.append(row)
	var fb_trio: Array = sp.generate_trio(tight, true)
	var fb_solvable: bool = sp.is_trio_solvable(tight, fb_trio)
	var fb_fits: int = sp._count_fittable_in_trio(tight, fb_trio)
	_assert(fb_trio.size() == 3 and (fb_solvable or fb_fits >= 2), "BlockSpawner son çare seti çözülebilir veya en az 2 sığan parça veriyor (solvable=%s, sığan=%d)" % [str(fb_solvable), fb_fits])

	if _failures.is_empty():
		print("ALL GROUP 5 TESTS PASSED!")
		quit(0)
	else:
		print("GROUP 5 TESTS FAILED: %d" % _failures.size())
		quit(1)
