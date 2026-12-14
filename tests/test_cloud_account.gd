extends SceneTree
## Google Play Oyunlar & Bulut Kayıt (CloudAccountManager + PlayGamesBackend + SafeSave bulut zarfı) testleri.

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("PASS: " + msg)
	else:
		_failed += 1
		push_error("FAIL: " + msg)


class MockPlayGamesPlugin extends Object:
	signal userAuthenticated(ok: bool, player_id: String, display_name: String)
	signal gameLoaded(data: PackedByteArray)
	signal gameSaved(ok: bool, err: String)

	var stored_snapshot: PackedByteArray = PackedByteArray()
	var next_pid: String = "pgs_real_998877"
	var next_name: String = "MistikOyuncu"
	var sign_in_calls: int = 0
	var save_calls: int = 0
	var load_calls: int = 0

	func signIn() -> void:
		sign_in_calls += 1
		userAuthenticated.emit(true, next_pid, next_name)

	func loadGame(_name: String) -> void:
		load_calls += 1
		gameLoaded.emit(stored_snapshot)

	func saveGame(_name: String, _desc: String, data: PackedByteArray, _played_ms: int) -> void:
		save_calls += 1
		stored_snapshot = data
		gameSaved.emit(true, "")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame

	var SafeSaveCls = load("res://scripts/SafeSave.gd")
	var PlayGamesBackendScript = load("res://scripts/platform/PlayGamesBackend.gd")
	var CAM = root.get_node_or_null("/root/CloudAccountManager")
	var GS = root.get_node_or_null("/root/GameState")
	var BP = root.get_node_or_null("/root/BattlePass")
	var AM = root.get_node_or_null("/root/AnalyticsManager")

	_assert(CAM != null, "CloudAccountManager autoload yüklü olmalı")
	if CAM == null:
		quit(1)
		return

	# 1) SafeSave bulut zarfı: hesap ID'sine bağlı imzalama & kurcalama reddi
	var sample := {"coins": 321, "unlocked_stage": 14, "vip": true}
	var env: String = SafeSaveCls.pack_cloud_envelope("acc_alpha_1", sample)
	_assert(not env.contains("321") and not env.contains("unlocked_stage"), "Bulut zarfında düz metin görünmemeli")

	var ok_unpack: Variant = SafeSaveCls.unpack_cloud_envelope("acc_alpha_1", env)
	_assert(ok_unpack is Dictionary and int((ok_unpack as Dictionary).get("coins", 0)) == 321, "Aynı hesap ID ile bulut zarfı açılmalı")

	var wrong_acc: Variant = SafeSaveCls.unpack_cloud_envelope("acc_beta_2", env)
	_assert(wrong_acc == null, "Başka hesap ID ile bulut zarfı reddedilmeli")

	var parsed_env: Dictionary = JSON.parse_string(env)
	var sig_s: String = str(parsed_env["_sig"])
	parsed_env["_sig"] = ("0" if sig_s.substr(0, 1) != "0" else "1") + sig_s.substr(1)
	_assert(SafeSaveCls.unpack_cloud_envelope("acc_alpha_1", JSON.stringify(parsed_env)) == null, "1 bayt kurcalanan bulut zarfı reddedilmeli")

	# 2) PlayGamesBackend: release modunda eklenti yoksa sahte giriş reddedilmeli
	var rel_backend: RefCounted = PlayGamesBackendScript.new()
	rel_backend.force_release_mode = true
	var rel_res: Array = [true]
	rel_backend.auth_completed.connect(func(ok: bool, _pid: String, _dn: String, _err: String) -> void:
		rel_res[0] = ok
	)
	rel_backend.sign_in(true)
	_assert(rel_res[0] == false, "Release modunda eklentisiz sahte Play Games girişi reddedilmeli")

	# 3) Mock native plugin ile CloudAccountManager uçtan uca akış
	var mock := MockPlayGamesPlugin.new()
	var backend: RefCounted = PlayGamesBackendScript.new()
	backend.set_plugin_for_test(mock, "MockPlayGames")
	CAM.set_backend_for_test(backend)
	CAM.sign_out()

	# Yerel ilerleme oluştur -> giriş yap -> bulut boş olduğu için otomatik yüklemeli
	GS.unlocked_stage = 18
	GS.coins = 420
	GS.best_normal_endless = 6500
	GS.stat_games_played = 9
	GS.vip = false
	GS.no_ads = false
	BP.xp = 1300
	BP.premium = false
	CAM.sign_in_google_play()

	_assert(CAM.is_signed_in, "Google Play Oyunlar girişi başarılı olmalı")
	_assert(CAM.player_id == "pgs_real_998877", "player_id doğru atanmalı")
	_assert(CAM.display_name == "MistikOyuncu", "display_name doğru atanmalı")
	_assert(mock.save_calls == 1 and mock.stored_snapshot.size() > 0, "Boş buluta yerel ilerleme otomatik yedeklenmeli")

	# 4) Yeni cihaz simülasyonu: yereli sıfırla, tekrar giriş yap -> buluttan otomatik geri yüklemeli
	CAM.sign_out()
	GS.unlocked_stage = 1
	GS.coins = 50
	GS.best_normal_endless = 0
	GS.stat_games_played = 0
	BP.xp = 0
	CAM.sign_in_google_play()

	_assert(GS.unlocked_stage == 18, "Yeni cihazda Macera bölümü buluttan geri yüklenmeli")
	_assert(GS.coins == 420, "Yeni cihazda altın buluttan geri yüklenmeli")
	_assert(GS.best_normal_endless == 6500, "Yeni cihazda en iyi skor buluttan geri yüklenmeli")
	_assert(BP.xp == 1300, "Yeni cihazda Sezon Kartı XP'si buluttan geri yüklenmeli")

	# 5) Çakışma testi + ücretli hak koruması (VIP & Premium Sezon Kartı kaybolmamalı)
	var conflict_fired: Array = [false]
	CAM.conflict_detected.connect(func(_loc: Dictionary, _cld: Dictionary) -> void:
		conflict_fired[0] = true
	)
	GS.unlocked_stage = 12
	GS.coins = 900
	GS.vip = true
	GS.no_ads = true
	BP.premium = true
	CAM.pull_progress_now()

	_assert(conflict_fired[0] == true, "Farklı yerel ve bulut kaydında çakışma sinyali tetiklenmeli")
	_assert(CAM.has_pending_conflict(), "Bekleyen çakışma durumu açık olmalı")

	CAM.resolve_conflict("cloud")
	_assert(GS.unlocked_stage == 18, "Bulut seçilince bulut bölümü uygulanmalı")
	_assert(GS.vip == true and GS.no_ads == true, "Bulut yüklense bile yerel VIP/No-Ads hakkı korunmalı")
	_assert(BP.premium == true, "Bulut yüklense bile yerel Premium Sezon Kartı korunmalı")

	# 6) Kural 21: player_id veya display_name analitiğe sızmamalı
	var leaked_pii: bool = false
	var evs: Array = AM.get_recent_events() if AM.has_method("get_recent_events") else []
	for ev in evs:
		var s: String = JSON.stringify(ev)
		if s.contains("pgs_real_998877") or s.contains("MistikOyuncu"):
			leaked_pii = true
			break
	_assert(not leaked_pii, "Kural 21: player_id veya display_name analitiğe gönderilmemeli")

	# Temizlik
	CAM.sign_out()
	mock.free()

	print("test_cloud_account: geçti=%d kaldı=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
