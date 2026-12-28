extends SceneTree
## Kritik tur: kayıt birleştirme, saat geri alma koruması, bozuk görev kaydı.
var _f := 0
var _fails := 0

func ok(c: bool, msg: String) -> void:
	print(("PASS " if c else "FAIL ") + msg)
	if not c:
		_fails += 1

func _process(_d: float) -> bool:
	_f += 1
	var gs = root.get_node("GameState")
	var bp = root.get_node("BattlePass")
	var dq = root.get_node("DailyQuests")
	if _f == 3:
		# 2) Saat geri alma: hafta kapanmıyor
		gs.cohort_tier_index = 3
		gs.weekly_key = "W-999999"
		gs.weekly_points = 0
		gs.clan_weekly_key = "W-999999"
		gs.clan_claimed_chests = [0, 1]
		gs._sync_calendar_states()
		ok(gs.cohort_tier_index == 3, "saat geri alınınca lig haftası kapanmıyor (tier=%d)" % gs.cohort_tier_index)
		ok(gs.clan_claimed_chests.size() == 2, "saat geri alınınca klan sandıkları yeniden açılmıyor")
		ok(gs.is_week_after("W-10", "W-9") and not gs.is_week_after("W-9", "W-10") and gs.is_week_after("W-1", "2000-W01"), "hafta karşılaştırması sayısal (W-10 > W-9, eski biçim her zaman önce)")
		# 3) Sezon: gelecekteki sezon kimliği premium'u silmiyor
		bp.season_id = bp.get_current_season_id() + 1
		bp.premium = true
		bp.xp = 1234
		bp._sync_season()
		ok(bp.premium and bp.xp == 1234, "saat geri alınınca sezon kartı premium ve XP korunuyor")
		bp.season_id = bp.get_current_season_id() - 1
		bp._sync_season()
		ok(not bp.premium and bp.season_id == bp.get_current_season_id(), "yeni sezona geçince sıfırlanıyor")
		# 4) Bozuk görev kaydı script hatası vermiyor
		var f := FileAccess.open(dq.SAVE_PATH, FileAccess.WRITE)
		f.store_string(JSON.stringify({"day_key": gs.get_today_key(), "quests": [{"progress": 1}, "x", {"type": "lines", "target": 5, "progress": 2}], "bonus_claimed": false}))
		f.close()
		for p in [".bak", ".tmp"]:
			if FileAccess.file_exists(dq.SAVE_PATH + p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(dq.SAVE_PATH + p))
		dq._load()
		dq._sync_day()
		ok(dq.quests.size() == dq.QUESTS_PER_DAY, "bozuk görev kaydından sonra görevler düzgün (%d görev)" % dq.quests.size())
	if _f == 5:
		# Takvim testinin haftalık ödülü tamamlandıktan sonra sabit test bakiyesini yaz.
		# 1) Kayıt birleştirme: aynı karede 5 kayıt -> tek yazma, sonraki karede diske iner
		gs.save_game_now()
		gs.coins = 4242
		for i in 5:
			gs.save_game()
		ok(gs._save_queued, "aynı karedeki kayıtlar kuyruğa alındı")
		var d = load("res://scripts/SafeSave.gd").read_json(gs.SAVE_PATH)
		ok(int(d.get("coins", -1)) != 4242, "kayıt henüz diske yazılmadı (birleştiriliyor)")
	if _f == 8:
		var SafeSaveCls = load("res://scripts/SafeSave.gd")
		# Ertelenen iş birkaç kare önce başlar. Disk yazımının bitişi kare sayısına bağlı değildir.
		if gs._writer != null:
			gs._writer.join()
		var d2 = SafeSaveCls.read_json(gs.SAVE_PATH)
		ok(d2 is Dictionary and int(d2.get("coins", -1)) == 4242 and not gs._save_queued, "birleştirilen kayıt işçi tamamlanınca diskte")
		# 5) Kayıt maliyeti
		var t0 := Time.get_ticks_usec()
		for i in 20:
			gs.save_game_now()
		ok(true, "GameState kaydı ortalama %.2f ms" % ((Time.get_ticks_usec() - t0) / 20000.0))
		print("BITTI hatalar=%d" % _fails)
		quit()
	return false
