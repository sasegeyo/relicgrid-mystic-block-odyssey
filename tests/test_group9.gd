extends SceneTree
## Grup 9 (veri ve ödül güvenliği) doğrulama testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/test_group9.gd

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


## Bir kayıt yolunun .tmp dosyası yerine klasör açarak yazmayı bozar (disk hatası taklidi).
func _block(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path + ".tmp"))


func _unblock(path: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))


func _run() -> void:
	var gs = root.get_node("GameState")
	var bp = root.get_node("BattlePass")
	var dq = root.get_node("DailyQuests")
	var adm = root.get_node("AdManager")
	var bsm = root.get_node("BoardSaveManager")
	var an = root.get_node("AnalyticsManager")
	var tm = root.get_node("ThemeManager")
	tm.lang = "tr"
	an.consent_granted = true
	an.has_consent_decision = true
	var GameScenePacked: PackedScene = load("res://scenes/GameScene.tscn")

	# =========================================================================
	# 1) Günlük bulmaca: canlanma sonrası zafer = doğrudan zafer (temel altın, LP, XP)
	# =========================================================================
	var results: Array = []
	for revive_path in [false, true]:
		gs.last_daily_completed_key = ""
		bsm.clear_saved_run(int(gs.PlayMode.DAILY_MOSAIC), 0)
		gs.active_mode = gs.PlayMode.DAILY_MOSAIC
		gs.selected_stage = 0
		var g: Control = GameScenePacked.instantiate()
		root.add_child(g)
		await _frames(2)
		var c0: int = gs.coins
		var lp0: int = gs.weekly_points
		var xp0: int = bp.xp
		if revive_path:
			g.current_score = 1200
			g._trigger_game_over()
			await _frames(1)
			# Ödüllü reklamla canlanma: oyun aynı skorla sürer
			g.session_ended = false
			g._revive_used = true
		g.current_score = 2000
		g._trigger_stage_clear()
		await _frames(1)
		results.append({"coins": gs.coins - c0, "lp": gs.weekly_points - lp0, "xp": bp.xp - xp0})
		g.queue_free()
		await _frames(2)
	_assert(results[0]["coins"] == results[1]["coins"], "Günlük canlanma: toplam altın doğrudan zaferle aynı (%d / %d)" % [results[0]["coins"], results[1]["coins"]])
	_assert(results[0]["lp"] == results[1]["lp"], "Günlük canlanma: toplam LP doğrudan zaferle aynı (%d / %d)" % [results[0]["lp"], results[1]["lp"]])
	_assert(results[0]["xp"] == results[1]["xp"], "Günlük canlanma: toplam XP doğrudan zaferle aynı (%d / %d)" % [results[0]["xp"], results[1]["xp"]])
	_assert(int(results[0]["coins"]) > 0 and int(results[0]["lp"]) > 0, "Günlük canlanma: zafer ödülü hâlâ veriliyor")
	# Doğrudan çağrı: önceden ödenen düşülür, fazla ödenmişse eksiye inmez
	gs.last_daily_completed_key = ""
	var r_over: Dictionary = gs.record_daily_victory(2000, 100000, 100000)
	_assert(int(r_over["coin_gain"]) == 0 and int(r_over["league_gain"]) == 0, "Günlük zafer: önceden ödenen haktan büyükse ek ödeme 0, eksi yok")
	_assert(bool(r_over["first_clear_today"]), "Günlük zafer: seri/mozaik ilerlemesi yine işlendi")

	# =========================================================================
	# 2) Görev XP'si: altın ve XP ayrı korunur; kesintide eksik olan tamamlanır, iki kez verilmez
	# =========================================================================
	dq._sync_day()
	var qi: int = 0
	dq.quests[qi]["progress"] = int(dq.quests[qi]["target"])
	dq.quests[qi]["claimed"] = false
	var q_xp: int = int(dq.quests[qi]["xp"])
	var q_coins: int = int(dq.quests[qi]["coins"])
	# Kesinti taklidi: altın ve işlem kimliği yazıldı, XP ve görev "alındı" yazılmadan uygulama kapandı
	gs.apply_reward_once(dq._quest_tx_id(qi), {"coins": q_coins}, true)
	bp.xp = 0
	var c_before: int = gs.coins
	dq.claim(qi)
	_assert(bp.xp == q_xp, "Görev XP: kesinti sonrası tekrar almada XP verildi (%d)" % bp.xp)
	_assert(gs.coins == c_before, "Görev XP: altın ikinci kez verilmedi")
	dq.quests[qi]["claimed"] = false
	dq.claim(qi)
	_assert(bp.xp == q_xp, "Görev XP: aynı görev XP'yi ikinci kez vermedi")
	# Ters kesinti: XP yazıldı, altın yazılmadı
	var qj: int = 1
	dq.quests[qj]["progress"] = int(dq.quests[qj]["target"])
	dq.quests[qj]["claimed"] = false
	bp.add_bonus_xp_once("xp:" + dq._quest_tx_id(qj), int(dq.quests[qj]["xp"]))
	var xp_mid: int = bp.xp
	c_before = gs.coins
	dq.claim(qj)
	_assert(bp.xp == xp_mid and gs.coins > c_before, "Görev XP: XP'si verilmiş görevde sadece eksik altın tamamlandı")
	# Kalıcılık: XP işlem kimlikleri yeniden yüklemede korunuyor
	bp._save_now()
	var saved_tx: int = bp.applied_xp_txs.size()
	bp.applied_xp_txs = []
	bp._load()
	_assert(bp.applied_xp_txs.size() == saved_tx and saved_tx >= 2, "Görev XP: işlem kimlikleri kayıttan yüklendi (%d)" % saved_tx)
	_assert(not bp.add_bonus_xp_once("xp:" + dq._quest_tx_id(qi), 50), "Görev XP: yüklemeden sonra da tekrar vermiyor")
	# Gün sonu otomatik dağıtım da aynı korumayı kullanıyor
	var qk: int = 2
	dq.quests[qk]["progress"] = int(dq.quests[qk]["target"])
	dq.quests[qk]["claimed"] = false
	var xp_k0: int = bp.xp
	dq._auto_claim_leftovers()
	_assert(bp.xp == xp_k0 + int(dq.quests[qk]["xp"]), "Görev XP: gün sonu otomatik ödülde XP bir kez verildi")
	dq.quests[qk]["claimed"] = false
	dq._auto_claim_leftovers()
	_assert(bp.xp == xp_k0 + int(dq.quests[qk]["xp"]), "Görev XP: otomatik ödül tekrar çalışınca XP iki kez verilmedi")

	# =========================================================================
	# 3) Kayıt yazılamazsa bellek korunur ve yeniden denenir
	# =========================================================================
	gs.save_game_now()
	_block(gs.SAVE_PATH)
	gs.coins += 777
	var target_coins: int = gs.coins
	gs.save_game_now()
	_assert(not gs.last_save_ok, "Kayıt hatası: GameState başarısız yazmayı fark etti")
	_assert(gs._save_queued, "Kayıt hatası: bekleyen kayıt bayrağı açık kaldı (kapanışta yeniden yazılır)")
	_unblock(gs.SAVE_PATH)
	await create_timer(gs.SAVE_RETRY_SEC + 0.6).timeout
	await _frames(2)
	_assert(gs.last_save_ok and not gs._save_queued, "Kayıt hatası: GameState kendiliğinden yeniden denedi ve yazdı")
	var SafeSaveCls9 = load("res://scripts/SafeSave.gd")
	var disk: Variant = SafeSaveCls9.read_json(gs.SAVE_PATH)
	_assert(disk is Dictionary and int(disk.get("coins", -1)) == target_coins, "Kayıt hatası: diskteki altın güncel (%s)" % str(disk.get("coins", -1) if disk is Dictionary else "?"))

	for pair in [[bp, "BattlePass"], [dq, "DailyQuests"], [adm, "AdManager"]]:
		var node = pair[0]
		_block(node.SAVE_PATH)
		node._save_now()
		var failed: bool = not node.last_save_ok and node._save_queued
		_unblock(node.SAVE_PATH)
		await create_timer(node.SAVE_RETRY_SEC + 0.6).timeout
		await _frames(2)
		_assert(failed and node.last_save_ok and not node._save_queued, "Kayıt hatası: %s yeniden denedi ve yazdı" % pair[1])

	# Yarım oyun kaydı: yazılamayan kayıt kuyruğa geri döner
	var run_path: String = bsm._path_for_mode(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
	bsm.clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
	_block(run_path)
	bsm.save_run({"mode": int(gs.PlayMode.MODE_NORMAL_ENDLESS), "stage": 0, "score": 4321})
	var ok_first: bool = bsm._save_now()
	_assert(not ok_first and bsm._pending_saves.has(run_path), "Yarım oyun: yazılamayan kayıt kuyrukta kaldı")
	_unblock(run_path)
	await create_timer(bsm.SAVE_RETRY_SEC + 0.6).timeout
	await _frames(2)
	_assert(bsm._pending_saves.is_empty() and FileAccess.file_exists(run_path), "Yarım oyun: kayıt kendiliğinden yeniden yazıldı")

	# =========================================================================
	# 4) "Devam et": asıl dosya yoksa sağlam .bak / .tmp bulunur
	# =========================================================================
	bsm.clear_saved_run(int(gs.PlayMode.MODE_SPECIAL_ENDLESS), 0)
	var sp_path: String = bsm._path_for_mode(int(gs.PlayMode.MODE_SPECIAL_ENDLESS), 0)
	bsm.save_run({"mode": int(gs.PlayMode.MODE_SPECIAL_ENDLESS), "stage": 0, "score": 999})
	bsm._save_now()
	var abs_sp: String = ProjectSettings.globalize_path(sp_path)
	DirAccess.remove_absolute(abs_sp + ".bak")
	DirAccess.rename_absolute(abs_sp, abs_sp + ".bak")
	_assert(not FileAccess.file_exists(sp_path), "Devam et: test için asıl dosya kaldırıldı")
	# Daha yeni normal kayıt varken de .bak kaydı listeye girer: normal kaydı sil
	bsm.clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
	var latest: Dictionary = bsm.get_latest_run()
	_assert(int(latest.get("score", 0)) == 999, "Devam et: sadece .bak kalan yarım oyun bulundu")
	DirAccess.rename_absolute(abs_sp + ".bak", abs_sp + ".tmp")
	latest = bsm.get_latest_run()
	_assert(int(latest.get("score", 0)) == 999, "Devam et: sadece .tmp kalan yarım oyun bulundu")
	bsm.clear_saved_run(int(gs.PlayMode.MODE_SPECIAL_ENDLESS), 0)
	_assert(bsm.get_latest_run().is_empty(), "Devam et: silinen kayıt geri gelmiyor")

	# Eski tek yuvalı kayıt: taşınamazsa silinmiyor
	var legacy: String = bsm.LEGACY_SAVED_RUN_PATH
	var f := FileAccess.open(legacy, FileAccess.WRITE)
	f.store_string(JSON.stringify({"mode": int(gs.PlayMode.MODE_NORMAL_ENDLESS), "stage": 0, "score": 55}))
	f.close()
	_block(run_path)
	bsm._migrate_legacy_save()
	_assert(FileAccess.file_exists(legacy), "Eski kayıt: taşıma başarısızsa eski dosya silinmedi")
	_unblock(run_path)
	bsm._migrate_legacy_save()
	_assert(not FileAccess.file_exists(legacy) and FileAccess.file_exists(run_path), "Eski kayıt: taşıma başarılı olunca yeni yuvaya geçti")
	bsm.clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)

	# =========================================================================
	# 5) Yarım oyun kaydı: oyun başındaki rekor korunur
	# =========================================================================
	gs.best_normal_endless = 5000
	gs.active_mode = gs.PlayMode.MODE_NORMAL_ENDLESS
	gs.selected_stage = 0
	var g1: Control = GameScenePacked.instantiate()
	root.add_child(g1)
	await _frames(2)
	_assert(g1._run_initial_best == 5000, "Rekor: oyun başı rekor 5000")
	g1.current_score = 6200
	g1._revive_used = true
	# Canlanma öncesi Game Over rekoru güncellemişti
	gs.best_normal_endless = 6200
	g1.save_current_progress()
	bsm._save_now()
	g1.queue_free()
	await _frames(2)
	var g2: Control = GameScenePacked.instantiate()
	root.add_child(g2)
	await _frames(2)
	_assert(g2.current_score == 6200, "Rekor: kayıttan devam edildi")
	_assert(g2._run_initial_best == 5000, "Rekor: devam edince oyun başı rekor korundu (%d)" % g2._run_initial_best)
	_assert(g2._new_best_announced, "Rekor: rekor kırıldığı bilgisi korundu")
	g2.session_ended = true
	bsm.clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
	g2.queue_free()
	await _frames(2)
	# Eski kayıt (alan yok): hatasız, oyun başı rekor GameState'ten
	bsm.save_run({"mode": int(gs.PlayMode.MODE_NORMAL_ENDLESS), "stage": 0, "snapshot_version": 2})
	bsm._save_now()

	# =========================================================================
	# 6) Ertelenen açılış bildirimleri kalıcı
	# =========================================================================
	adm._pending_notices = ["Kalıcı ödül X"]
	adm.gift_backlog = []
	adm.push_gift_notice({"title": "GÜNLÜK HEDİYEN", "lines": ["+1 Çekiç"], "icon": "gift", "name": "daily_gift"})
	adm._save_now()
	adm._pending_notices = []
	adm.gift_backlog = []
	adm._load()
	_assert(adm._pending_notices == ["Kalıcı ödül X"], "Bildirim: kalıcı ödül notu yeniden açılışta duruyor")
	_assert(adm.gift_backlog.size() == 1 and str(adm.gift_backlog[0]["lines"][0]) == "+1 Çekiç", "Bildirim: günlük hediye notu yeniden açılışta duruyor")
	adm.pop_notices()
	var gift: Dictionary = adm.pop_gift_notice()
	adm._save_now()
	adm._load()
	_assert(not gift.is_empty() and adm._pending_notices.is_empty() and adm.gift_backlog.is_empty(), "Bildirim: gösterilen notlar bir daha çıkmıyor")
	for i in range(6):
		adm.push_gift_notice({"title": "GÜNLÜK HEDİYEN", "lines": ["+%d" % i], "icon": "gift"})
	_assert(adm.gift_backlog.size() == adm.MAX_GIFT_BACKLOG, "Bildirim: hediye sırası sınırlı (%d)" % adm.gift_backlog.size())
	adm.gift_backlog = []
	adm._save_now()

	# =========================================================================
	# 7) Sezon Kartı: görünür alan kaydırmadan değişince kartlar yenilenir
	# =========================================================================
	bp.xp = 20 * bp.XP_PER_TIER
	root.size = Vector2i(720, 900)
	var bps: Node = (load("res://scenes/BattlePassScene.tscn") as PackedScene).instantiate()
	root.add_child(bps)
	await _frames(6)
	var small_n: int = bps._free_btns.size()
	root.size = Vector2i(720, 2600)
	await _frames(6)
	var rng_t: Vector2i = bps.visible_tier_range()
	var covered: bool = true
	for t in range(rng_t.x, rng_t.y + 1):
		if not bps._free_btns.has(t):
			covered = false
	_assert(covered and bps._free_btns.size() > small_n, "Sezon: ekran büyüyünce yeni görünen kademelerin kartları kuruldu (%d → %d)" % [small_n, bps._free_btns.size()])
	bps.queue_free()
	root.size = Vector2i(720, 1280)
	await _frames(2)

	print("\n=== GRUP 9: %d hata ===" % _failures.size())
	quit(1 if _failures.size() > 0 else 0)
