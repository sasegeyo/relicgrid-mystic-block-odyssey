extends SceneTree
## Grup 17 (Geri dönüş, lig koruması, deneme haftası, rozetler, unvan, sezon ortası XP telafisi) testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_group17.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _prev_week_id(gs: Node, delta_weeks: int = 1) -> String:
	var cur_w: String = gs.get_current_week_id()
	var n: int = int(cur_w.substr(2))
	return "W-%d" % (n - delta_weeks)


func _future_week_id(gs: Node, delta_weeks: int = 1) -> String:
	var cur_w: String = gs.get_current_week_id()
	var n: int = int(cur_w.substr(2))
	return "W-%d" % (n + delta_weeks)


func _find_label_containing(node: Node, needle: String) -> bool:
	var st: Array = [node]
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is Label and str((cur as Label).text).find(needle) >= 0:
			return true
		for ch in cur.get_children():
			st.append(ch)
	return false


func _run() -> void:
	await process_frame
	var gs := root.get_node_or_null("/root/GameState")
	var bp := root.get_node_or_null("/root/BattlePass")
	var tm := root.get_node_or_null("/root/ThemeManager")
	_assert(gs != null and bp != null and tm != null, "Autoloadlar (GameState, BattlePass, ThemeManager) mevcut")
	if gs == null or bp == null or tm == null:
		quit(1)
		return
	tm.lang = "tr"

	var main_menu_script = load("res://scenes/MainMenu.gd")
	var mm_helper: Node = main_menu_script.new()

	# =========================================================================
	# 1. DÜŞME KORUMASI (YO-YO) & ART ARDA KAZANILAMAMA
	# =========================================================================
	gs.cohort_tier_index = 0
	gs.cohort_demotion_shield_week = ""
	gs.cohort_trial_week = ""
	gs.player_title = ""
	gs.week_summary = {}
	gs.weekly_key = _prev_week_id(gs, 1)
	gs.weekly_points = 50000 # Bronz'da 1. sıra -> Gümüş'e terfi
	bp.xp = 0
	bp.applied_xp_txs.clear()
	gs._sync_calendar_states()

	_assert(gs.cohort_tier_index == 1, "Terfi sonrası Gümüş (1) ligine çıkıldı")
	_assert(gs.has_demotion_shield(), "Terfi sonrası 1 haftalık düşme koruması aktif")
	_assert(bool(gs.week_summary.get("shield_granted", false)), "Hafta özetinde shield_granted = true")
	_assert(int(gs.week_summary.get("bp_xp", 0)) == gs.LEAGUE_PROMOTION_BP_XP, "Terfi sonrası Sezon XP bonusu verildi")
	_assert(bp.xp == gs.LEAGUE_PROMOTION_BP_XP, "BattlePass XP terfi bonusu kadar arttı")

	var promo_item: Dictionary = mm_helper._week_summary_item(gs.week_summary)
	var promo_joined: String = " | ".join(promo_item.get("lines", []))
	_assert(promo_joined.find("Bu hafta düşmeye karşı korunuyorsun") >= 0, "Terfi özeti düşme korumasını bildiriyor")

	# Korumalı haftada 0 puanla kapatma -> düşmemeli, koruma bitmeli
	var prev_w2: String = _prev_week_id(gs, 1)
	gs.weekly_key = prev_w2
	gs.cohort_demotion_shield_week = prev_w2
	gs.weekly_points = 0
	gs.week_summary = {}
	gs._sync_calendar_states()
	_assert(gs.cohort_tier_index == 1, "Korumalı haftada 0 puanla Gümüş liginden düşülmedi")
	_assert(bool(gs.week_summary.get("shield_saved", false)), "Hafta özetinde shield_saved = true")
	_assert(not gs.has_demotion_shield(), "Düşme koruması yalnızca 1 hafta sürdü ve sona erdi")

	# Koruma bittikten sonraki hafta 0 puan -> artık düşmeli
	gs.weekly_key = _prev_week_id(gs, 1)
	gs.weekly_points = 0
	gs.week_summary = {}
	gs._sync_calendar_states()
	_assert(gs.cohort_tier_index == 0, "Koruma bittikten sonra 0 puanla Bronz'a (0) düşüldü")

	# Art arda kazanılamaz: korumalı haftada tekrar terfi -> yeni koruma verilmemeli
	var prev_w3: String = _prev_week_id(gs, 1)
	gs.cohort_tier_index = 1
	gs.weekly_key = prev_w3
	gs.cohort_demotion_shield_week = prev_w3
	gs.weekly_points = 80000
	gs.week_summary = {}
	gs._sync_calendar_states()
	_assert(gs.cohort_tier_index == 2, "Korumalı haftada Altın'a (2) terfi edildi")
	_assert(not bool(gs.week_summary.get("shield_granted", false)), "Art arda koruma kazanılamadı (shield_granted = false)")
	_assert(not gs.has_demotion_shield(), "Art arda koruma aktif değil")

	# =========================================================================
	# 2. DENEME HAFTASI (CUMA-PAZAR)
	# =========================================================================
	# Pazartesi-Perşembe -> deneme haftası yok
	gs._test_weekday_override = 1 # Salı
	gs.weekly_key = ""
	gs.cohort_trial_week = ""
	gs._sync_calendar_states()
	_assert(not gs.is_in_trial_week(), "Salı günü başlayan oyuncu deneme haftası almaz")

	# Cuma (4) -> deneme haftası aktif
	gs._test_weekday_override = 4 # Cuma
	gs.weekly_key = ""
	gs.cohort_trial_week = ""
	gs._sync_calendar_states()
	_assert(gs.is_in_trial_week(), "Cuma günü başlayan oyuncu deneme haftası alır")

	# Pazar (6) -> deneme haftası aktif
	gs._test_weekday_override = 6 # Pazar
	gs.weekly_key = ""
	gs.cohort_trial_week = ""
	gs._sync_calendar_states()
	_assert(gs.is_in_trial_week(), "Pazar günü başlayan oyuncu deneme haftası alır")
	gs._test_weekday_override = -1

	# Deneme haftası kapanışı: Gümüş'te 0 puanla bile düşmez ve cezalandırıcı mesaj çıkmaz
	var trial_w: String = _prev_week_id(gs, 1)
	gs.cohort_tier_index = 1
	gs.cohort_demotion_shield_week = ""
	gs.cohort_trial_week = trial_w
	gs.weekly_key = trial_w
	gs.weekly_points = 0
	gs.week_summary = {}
	gs._sync_calendar_states()
	_assert(gs.cohort_tier_index == 1, "Deneme haftasında 0 puanla bile düşülmedi")
	_assert(bool(gs.week_summary.get("trial_week", false)), "Hafta özetinde trial_week = true")
	_assert(not gs.is_in_trial_week(), "Deneme haftası yeni haftada temizlendi")

	var trial_item: Dictionary = mm_helper._week_summary_item(gs.week_summary)
	var trial_joined: String = " | ".join(trial_item.get("lines", []))
	_assert(trial_joined.find("İlk haftan! Asıl lig pazartesi başlıyor.") >= 0, "Deneme haftası özeti sıcak karşılama mesajı gösteriyor")
	_assert(trial_joined.find("oldun") < 0 and trial_joined.find("hiç oynamadın") < 0, "Deneme haftasında cezalandırıcı mesaj yok")

	# =========================================================================
	# 3. ROZETLER (LİG & KLAN)
	# =========================================================================
	# Lig sekmesi: week_summary varken count=1
	var lb_summary: Dictionary = gs.get_league_badge_info()
	_assert(int(lb_summary.get("count", 0)) == 1, "Hafta özeti beklerken Lig rozeti 1")

	# week_summary temizlenip terfi bölgesine girince "!"
	gs.pop_week_summary()
	gs.cohort_tier_index = 0
	gs.weekly_points = 50000
	var lb_promo: Dictionary = gs.get_league_badge_info()
	_assert(str(lb_promo.get("text", "")) == "!", "Terfi bölgesindeyken Lig rozeti '!'")

	# 0 puan -> rozet yok
	gs.weekly_points = 0
	var lb_none: Dictionary = gs.get_league_badge_info()
	_assert(int(lb_none.get("count", 0)) == 0 and str(lb_none.get("text", "")) == "", "Normal durumda Lig rozeti kapalı")

	# Klan sekmesi: alınabilir sandık varken sayı rozeti
	gs.best_normal_endless = gs.CLAN_CREATE_MIN_RECORD
	gs.coins = maxi(gs.coins, gs.CLAN_CREATE_MIN_COINS)
	gs.create_clan("Test Klan")
	gs.clan_claimed_chests.clear()
	gs.clan_weekly_contribution = 50000
	var clan_claimable: int = gs.get_claimable_clan_chest_count()
	_assert(clan_claimable >= 1, "Klan sandığı alınabilirken get_claimable_clan_chest_count() >= 1 (%d)" % clan_claimable)

	# =========================================================================
	# 4. MİSTİK UNVAN, LİG ALTIN FORMÜLÜ VE SAAT GERİ ALMA GÜVENLİĞİ
	# =========================================================================
	_assert(gs.league_week_reward(1, 0) == 50, "league_week_reward Bronz 1. = 50")
	_assert(gs.league_week_reward(1, 1) == 63, "league_week_reward Gümüş 1. = 63")

	# Zümrüt (3) -> Mistik (4) terfi: kalıcı "Mistik Usta" unvanı açılmalı
	var prev_mystic: String = _prev_week_id(gs, 2)
	gs.cohort_tier_index = 3
	gs.player_title = ""
	gs.cohort_demotion_shield_week = ""
	gs.cohort_trial_week = ""
	gs.weekly_key = prev_mystic
	gs.weekly_points = 120000
	gs.week_summary = {}
	var xp_before_mystic: int = bp.xp
	gs._sync_calendar_states()
	_assert(gs.cohort_tier_index == 4, "Mistik (4) lige terfi edildi")
	_assert(gs.player_title == "Mistik Usta", "Mistik lige ilk ulaşınca 'Mistik Usta' unvanı açıldı")
	_assert(str(gs.week_summary.get("title_unlocked", "")) == "Mistik Usta", "Hafta özetinde title_unlocked = 'Mistik Usta'")
	_assert(bp.xp == xp_before_mystic + gs.LEAGUE_PROMOTION_BP_XP, "Mistik terfisinde Sezon XP tek kez verildi")

	# Aynı hafta kimliğiyle tekrar XP verilmemeli
	var dup_xp: bool = bp.add_bonus_xp_once("league:" + prev_mystic, gs.LEAGUE_PROMOTION_BP_XP)
	_assert(not dup_xp, "Aynı hafta kimliğiyle ikinci kez lig XP verilmedi")

	# Kaydet ve yeniden yükle: unvan kalıcı olmalı
	gs.save_game_now()
	gs.player_title = ""
	gs.load_save()
	_assert(gs.player_title == "Mistik Usta", "Kalıcı unvan kayıt/yükleme sonrası korundu")

	# Saat geri alma testi: weekly_key gelecek haftadayken kapanış tetiklenmemeli, altın/XP artmamalı
	var coins_before_back: int = gs.coins
	var xp_before_back: int = bp.xp
	gs.weekly_key = _future_week_id(gs, 2)
	gs.weekly_points = 90000
	gs.week_summary = {}
	gs._sync_calendar_states()
	_assert(gs.coins == coins_before_back, "Saat geri alındığında lig altını tekrar verilmedi")
	_assert(bp.xp == xp_before_back, "Saat geri alındığında lig Sezon XP tekrar verilmedi")
	_assert(gs.week_summary.is_empty(), "Saat geri alındığında hafta kapanışı tetiklenmedi")

	# =========================================================================
	# 5. SEZON ORTASI TELAFİSİ (BATTLE PASS 1.5x XP)
	# =========================================================================
	# Sezon 1, Gün 10 (10. gün -> henüz 10. günden sonra değil) => 1.0x
	bp._test_epoch_day_override = bp.SEASON_EPOCH_DAY + 9 # get_season_day() == 10
	bp.first_seen_epoch_day = -1
	bp.catchup_until_epoch_day = -1
	bp._ensure_mid_season_catchup()
	_assert(bp.get_season_day() == 10, "Sezon günü 10 hesaplandı")
	_assert(is_equal_approx(bp.get_game_xp_multiplier(), 1.0), "10. günde başlayan oyuncu 1.0x alır")

	# Sezon 1, Gün 11 (10. günden sonra) => ilk 7 gün (11..17) 1.5x
	bp._test_epoch_day_override = bp.SEASON_EPOCH_DAY + 10 # get_season_day() == 11
	bp.first_seen_epoch_day = -1
	bp.catchup_until_epoch_day = -1
	bp._ensure_mid_season_catchup()
	_assert(bp.get_season_day() == 11, "Sezon günü 11 hesaplandı")
	_assert(is_equal_approx(bp.get_game_xp_multiplier(), 1.5), "11. günde ilk kez başlayan oyuncu 1.5x alır")
	var base_200: int = bp._total_game_xp(6000, false, 0, false)
	var gained_boosted: int = bp.award_game_xp(6000, false, 0, false, 0)
	_assert(gained_boosted == int(round(float(base_200) * 1.5)), "Sezon ortası telafisi oyun XP'sini 1.5x verdi (%d vs %d)" % [gained_boosted, base_200])

	# 7. gün (ilk günden +6 gün sonra) hâlâ 1.5x
	bp._test_epoch_day_override = bp.SEASON_EPOCH_DAY + 16
	_assert(is_equal_approx(bp.get_game_xp_multiplier(), 1.5), "Telafi 7. gününde hâlâ 1.5x")

	# 8. gün (+7 gün sonra) 1.0x'e döner
	bp._test_epoch_day_override = bp.SEASON_EPOCH_DAY + 17
	_assert(is_equal_approx(bp.get_game_xp_multiplier(), 1.0), "8. günde telafi biter ve 1.0x olur")

	# Saat geri alınırsa (first_seen öncesine) 1.0x
	bp._test_epoch_day_override = bp.SEASON_EPOCH_DAY + 5
	_assert(is_equal_approx(bp.get_game_xp_multiplier(), 1.0), "Saat geri alındığında 1.5x telafi istismar edilemez")
	bp._test_epoch_day_override = -1

	# =========================================================================
	# 6. UI DOĞRULAMA (UNVAN & DÜRÜSTLÜK NOTU)
	# =========================================================================
	gs.weekly_key = gs.get_current_week_id()
	gs.player_title = "Mistik Usta"
	var wc: Node = (load("res://scenes/WeeklyCohort.tscn") as PackedScene).instantiate()
	root.add_child(wc)
	await process_frame
	_assert(_find_label_containing(wc, "Mistik Usta"), "WeeklyCohort ekranında 'Mistik Usta' unvanı görünüyor")
	_assert(_find_label_containing(wc, "Rakipler bilgisayar tarafından oynatılır"), "WeeklyCohort ekranında dürüstlük notu korunuyor")
	wc.queue_free()
	await process_frame

	var mm: Node = (load("res://scenes/MainMenu.tscn") as PackedScene).instantiate()
	root.add_child(mm)
	await process_frame
	_assert(_find_label_containing(mm, "Mistik Usta"), "MainMenu profil/rekor alanında 'Mistik Usta' unvanı görünüyor")
	mm.queue_free()
	mm_helper.queue_free()

	if _failures.is_empty():
		print("=== ALL GROUP 17 TESTS PASSED ===")
		quit(0)
	else:
		print("=== GROUP 17 TESTS FAILED (%d) ===" % _failures.size())
		for f in _failures:
			print("  - ", f)
		quit(1)
