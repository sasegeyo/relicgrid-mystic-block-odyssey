extends Node
## Google Play Oyunlar hesap bağlantısı ve bulut kayıt (Cloud Save) yöneticisi.
## - GameState, BattlePass ve DailyQuests ilerlemesini tek bir imzalı bulut paketinde yedekler.
## - Paket SafeSave.pack_cloud_envelope(player_id, ...) ile hesap ID'sine bağlı HMAC-SHA256
##   imzasıyla korunur; başka bir telefonda aynı Google hesabıyla giriş yapılınca güvenle açılır.
## - Çakışma (farklı cihazlarda ilerleme) durumunda oyuncuya seçim sunulur; ücretli haklar (VIP,
##   No Ads, Premium Sezon Kartı) hiçbir zaman kaybolmaz.
## - Kural 21: player_id, display_name veya e-posta kesinlikle analitiğe gönderilmez.

const SafeSave := preload("res://scripts/SafeSave.gd")
const SavePaths := preload("res://scripts/SavePaths.gd")
const PlayGamesBackendScript := preload("res://scripts/platform/PlayGamesBackend.gd")
const SdkConfig := preload("res://scripts/platform/SdkConfig.gd")

signal sign_in_changed(signed_in: bool)
signal sync_started
signal sync_completed(ok: bool, message: String)
signal conflict_detected(local_summary: Dictionary, cloud_summary: Dictionary)

const CLOUD_SCHEMA_VERSION: int = 1
const AUTO_SYNC_MIN_INTERVAL_SEC: int = 60

var ACCOUNT_SAVE_PATH: String = SavePaths.p("user://cloud_account.json")

var _backend: RefCounted = null
var is_signed_in: bool = false
var provider: String = ""
var player_id: String = ""
var display_name: String = ""
var last_sync_unix: int = 0
var auto_sync: bool = true
var is_busy: bool = false
var last_status_message: String = ""

var _pending_cloud_bundle: Dictionary = {}
var _pending_action: String = "" # "auto_merge" | "pull_only"


func _ready() -> void:
	_backend = PlayGamesBackendScript.new()
	_wire_backend()
	_load_account_state()
	if GameState.has_signal("state_updated") and not GameState.state_updated.is_connected(_on_game_state_updated):
		GameState.state_updated.connect(_on_game_state_updated)
	# Daha önce bağlıysa ve gerçek Play Games eklentisi varsa sessiz oturum yenileme dene
	if is_signed_in and _backend.has_native_plugin() and SdkConfig.is_play_games_enabled():
		_backend.sign_in(false)


func set_backend_for_test(backend: RefCounted) -> void:
	if _backend != null:
		if _backend.auth_completed.is_connected(_on_auth_completed):
			_backend.auth_completed.disconnect(_on_auth_completed)
		if _backend.snapshot_loaded.is_connected(_on_snapshot_loaded):
			_backend.snapshot_loaded.disconnect(_on_snapshot_loaded)
		if _backend.snapshot_saved.is_connected(_on_snapshot_saved):
			_backend.snapshot_saved.disconnect(_on_snapshot_saved)
	_backend = backend
	_wire_backend()


func get_backend() -> RefCounted:
	return _backend


func get_backend_mode() -> String:
	return _backend.get_backend_mode() if _backend != null else "unavailable"


func _wire_backend() -> void:
	if _backend == null:
		return
	if not _backend.auth_completed.is_connected(_on_auth_completed):
		_backend.auth_completed.connect(_on_auth_completed)
	if not _backend.snapshot_loaded.is_connected(_on_snapshot_loaded):
		_backend.snapshot_loaded.connect(_on_snapshot_loaded)
	if not _backend.snapshot_saved.is_connected(_on_snapshot_saved):
		_backend.snapshot_saved.connect(_on_snapshot_saved)


func sign_in_google_play() -> void:
	if is_busy:
		return
	if not SdkConfig.is_play_games_enabled():
		last_status_message = "Google Play Oyunlar şu an devre dışı."
		sync_completed.emit(false, last_status_message)
		return
	is_busy = true
	sync_started.emit()
	_backend.sign_in(true)


func sign_out() -> void:
	is_signed_in = false
	provider = ""
	player_id = ""
	display_name = ""
	_pending_cloud_bundle = {}
	_pending_action = ""
	is_busy = false
	last_status_message = "Hesap bağlantısı kesildi."
	_save_account_state()
	AnalyticsManager.log_event("cloud_sign_out", {})
	sign_in_changed.emit(false)


func set_auto_sync(enabled: bool) -> void:
	auto_sync = enabled
	_save_account_state()


func upload_progress_now() -> void:
	if not is_signed_in or player_id == "":
		last_status_message = "Önce Google Play Oyunlar hesabına bağlan."
		sync_completed.emit(false, last_status_message)
		return
	if is_busy:
		return
	is_busy = true
	sync_started.emit()
	var bundle: Dictionary = build_cloud_bundle()
	var env_str: String = SafeSave.pack_cloud_envelope(player_id, bundle)
	var desc: String = "RelicGrid · Bölüm %d · %d Altın" % [GameState.unlocked_stage, GameState.coins]
	_backend.save_snapshot(env_str, desc)


func pull_progress_now() -> void:
	if not is_signed_in or player_id == "":
		last_status_message = "Önce Google Play Oyunlar hesabına bağlan."
		sync_completed.emit(false, last_status_message)
		return
	if is_busy:
		return
	is_busy = true
	_pending_action = "pull_only"
	sync_started.emit()
	_backend.load_snapshot()


## Çakışma penceresinde oyuncunun seçimine göre uygular ("local" veya "cloud").
func resolve_conflict(choice: String) -> void:
	if _pending_cloud_bundle.is_empty():
		return
	var cloud_bundle: Dictionary = _pending_cloud_bundle.duplicate(true)
	_pending_cloud_bundle = {}
	if choice == "cloud":
		_apply_cloud_bundle(cloud_bundle)
		last_sync_unix = int(Time.get_unix_time_from_system())
		_save_account_state()
		last_status_message = "Bulut kaydı bu cihaza yüklendi."
		AnalyticsManager.log_event("cloud_conflict_resolved", {"choice": "cloud"})
		sync_completed.emit(true, last_status_message)
	else:
		AnalyticsManager.log_event("cloud_conflict_resolved", {"choice": "local"})
		upload_progress_now()


func has_pending_conflict() -> bool:
	return not _pending_cloud_bundle.is_empty()


func build_cloud_bundle() -> Dictionary:
	return {
		"schema_version": CLOUD_SCHEMA_VERSION,
		"saved_unix": int(Time.get_unix_time_from_system()),
		"account_id": player_id,
		"game_state": GameState.export_cloud_payload(),
		"battle_pass": BattlePass.export_cloud_payload(),
		"daily_quests": DailyQuests.export_cloud_payload()
	}


static func summarize_bundle(bundle: Dictionary) -> Dictionary:
	var gs: Dictionary = bundle.get("game_state", {}) if typeof(bundle.get("game_state", {})) == TYPE_DICTIONARY else {}
	var stars_dict: Dictionary = gs.get("stage_stars", {}) if typeof(gs.get("stage_stars", {})) == TYPE_DICTIONARY else {}
	var total_stars: int = 0
	for v in stars_dict.values():
		total_stars += clampi(int(v), 0, 3)
	return {
		"unlocked_stage": clampi(SafeSave.as_int(gs, "unlocked_stage", 1), 1, GameState.MAX_CAMPAIGN_STAGE),
		"total_stars": total_stars,
		"coins": clampi(SafeSave.as_int(gs, "coins", 0), 0, GameState.MAX_COINS),
		"best_endless": maxi(SafeSave.as_int(gs, "best_normal_endless", 0), SafeSave.as_int(gs, "best_special_endless", 0)),
		"games_played": maxi(0, SafeSave.as_int(gs, "stat_games_played", 0)),
		"vip": SafeSave.as_bool(gs, "vip", false),
		"saved_unix": maxi(0, SafeSave.as_int(bundle, "saved_unix", 0))
	}


static func _progress_weight(s: Dictionary) -> int:
	return int(s.get("unlocked_stage", 1)) * 100 \
		+ int(s.get("total_stars", 0)) * 20 \
		+ int(s.get("games_played", 0)) * 5 \
		+ (500 if bool(s.get("vip", false)) else 0)


func _on_auth_completed(ok: bool, pid: String, dname: String, error_msg: String) -> void:
	if not ok or pid.strip_edges() == "":
		is_busy = false
		last_status_message = error_msg if error_msg != "" else "Google Play Oyunlar bağlantısı başarısız."
		AnalyticsManager.log_event("cloud_sign_in_failed", {"mode": get_backend_mode()})
		sync_completed.emit(false, last_status_message)
		return

	is_signed_in = true
	provider = "google_play_games"
	player_id = pid.strip_edges()
	display_name = dname.strip_edges() if dname.strip_edges() != "" else "Play Oyuncu"
	_save_account_state()
	AnalyticsManager.log_event("cloud_sign_in_ok", {"mode": get_backend_mode()})
	sign_in_changed.emit(true)

	# Giriş başarılı olunca bulut kaydını kontrol et
	_pending_action = "auto_merge"
	_backend.load_snapshot()


func _on_snapshot_loaded(ok: bool, data_str: String, error_msg: String) -> void:
	var action: String = _pending_action
	_pending_action = ""
	if not ok:
		is_busy = false
		last_status_message = error_msg if error_msg != "" else "Bulut kaydı okunamadı."
		sync_completed.emit(false, last_status_message)
		return

	# Bulutta henüz kayıt yoksa yerel ilerlemeyi hemen yükle
	if data_str.strip_edges() == "":
		is_busy = false
		if action == "pull_only":
			last_status_message = "Bulutta henüz kayıt bulunamadı."
			sync_completed.emit(false, last_status_message)
		else:
			upload_progress_now()
		return

	var unpacked: Variant = SafeSave.unpack_cloud_envelope(player_id, data_str)
	if typeof(unpacked) != TYPE_DICTIONARY:
		is_busy = false
		last_status_message = "Bulut kaydı doğrulanamadı (bozuk veya başka hesaba ait)."
		sync_completed.emit(false, last_status_message)
		return

	var cloud_bundle: Dictionary = unpacked
	if str(cloud_bundle.get("account_id", "")) != player_id:
		is_busy = false
		last_status_message = "Bulut kaydı hesap kimliği uyuşmuyor."
		sync_completed.emit(false, last_status_message)
		return

	var local_bundle: Dictionary = build_cloud_bundle()
	var local_sum: Dictionary = summarize_bundle(local_bundle)
	var cloud_sum: Dictionary = summarize_bundle(cloud_bundle)

	var local_fresh: bool = (int(local_sum["unlocked_stage"]) <= 1 and int(local_sum["games_played"]) == 0 and int(local_sum["best_endless"]) == 0)
	var cloud_fresh: bool = (int(cloud_sum["unlocked_stage"]) <= 1 and int(cloud_sum["games_played"]) == 0 and int(cloud_sum["best_endless"]) == 0)

	# 1) Yeni kurulum + bulutta gerçek ilerleme varsa otomatik geri yükle
	if local_fresh and not cloud_fresh:
		_apply_cloud_bundle(cloud_bundle)
		last_sync_unix = int(Time.get_unix_time_from_system())
		_save_account_state()
		is_busy = false
		last_status_message = "Buluttaki ilerlemen geri yüklendi."
		AnalyticsManager.log_event("cloud_restore_auto", {})
		sync_completed.emit(true, last_status_message)
		return

	# 2) Bulut boş/yeni ve yerelde ilerleme varsa otomatik yedekle
	if cloud_fresh and not local_fresh and action != "pull_only":
		is_busy = false
		upload_progress_now()
		return

	# 3) İkisi de aynı ilerleme düzeyindeyse (ör. zaten eşleşmiş)
	var same_progress: bool = (
		int(local_sum["unlocked_stage"]) == int(cloud_sum["unlocked_stage"])
		and int(local_sum["total_stars"]) == int(cloud_sum["total_stars"])
		and int(local_sum["coins"]) == int(cloud_sum["coins"])
		and int(local_sum["best_endless"]) == int(cloud_sum["best_endless"])
	)
	if same_progress:
		last_sync_unix = int(Time.get_unix_time_from_system())
		_save_account_state()
		is_busy = false
		last_status_message = "İlerlemen bulutla güncel."
		sync_completed.emit(true, last_status_message)
		return

	# 4) İki tarafta da anlamlı farklı ilerleme var -> oyuncuya sor (çakışma)
	if action == "pull_only":
		_pending_cloud_bundle = cloud_bundle
		is_busy = false
		last_status_message = "Cihaz ve bulut kaydı farklı. Hangisini kullanacağını seç."
		conflict_detected.emit(local_sum, cloud_sum)
		return

	var w_local: int = _progress_weight(local_sum)
	var w_cloud: int = _progress_weight(cloud_sum)
	if w_local > w_cloud and int(local_sum["saved_unix"]) >= int(cloud_sum["saved_unix"]):
		is_busy = false
		upload_progress_now()
	else:
		_pending_cloud_bundle = cloud_bundle
		is_busy = false
		last_status_message = "Bulutta farklı bir kayıt bulundu. Hangisini kullanacağını seç."
		conflict_detected.emit(local_sum, cloud_sum)


func _on_snapshot_saved(ok: bool, error_msg: String) -> void:
	is_busy = false
	if ok:
		last_sync_unix = int(Time.get_unix_time_from_system())
		_save_account_state()
		last_status_message = "İlerlemen buluta yedeklendi."
		AnalyticsManager.log_event("cloud_upload_ok", {"mode": get_backend_mode()})
		sync_completed.emit(true, last_status_message)
	else:
		last_status_message = error_msg if error_msg != "" else "Bulut yedekleme başarısız."
		AnalyticsManager.log_event("cloud_upload_failed", {"mode": get_backend_mode()})
		sync_completed.emit(false, last_status_message)


func _apply_cloud_bundle(bundle: Dictionary) -> void:
	var gs: Variant = bundle.get("game_state", {})
	if typeof(gs) == TYPE_DICTIONARY and not (gs as Dictionary).is_empty():
		GameState.import_cloud_payload(gs as Dictionary)
	var bp: Variant = bundle.get("battle_pass", {})
	if typeof(bp) == TYPE_DICTIONARY and not (bp as Dictionary).is_empty():
		BattlePass.import_cloud_payload(bp as Dictionary)
	var dq: Variant = bundle.get("daily_quests", {})
	if typeof(dq) == TYPE_DICTIONARY and not (dq as Dictionary).is_empty():
		DailyQuests.import_cloud_payload(dq as Dictionary)


func _on_game_state_updated() -> void:
	if not is_signed_in or not auto_sync or is_busy:
		return
	var now: int = int(Time.get_unix_time_from_system())
	if now - last_sync_unix < AUTO_SYNC_MIN_INTERVAL_SEC:
		return
	upload_progress_now()


func get_last_sync_label() -> String:
	if last_sync_unix <= 0:
		return ThemeManager.localize("Henüz yedeklenmedi")
	var diff: int = maxi(0, int(Time.get_unix_time_from_system()) - last_sync_unix)
	if diff < 60:
		return ThemeManager.localize("Az önce")
	if diff < 3600:
		return ThemeManager.localize("%d dk önce") % int(diff / 60)
	if diff < 86400:
		return ThemeManager.localize("%d sa önce") % int(diff / 3600)
	return ThemeManager.localize("%d gün önce") % int(diff / 86400)


func _save_account_state() -> void:
	SafeSave.write_json(ACCOUNT_SAVE_PATH, {
		"is_signed_in": is_signed_in,
		"provider": provider,
		"player_id": player_id,
		"display_name": display_name,
		"last_sync_unix": last_sync_unix,
		"auto_sync": auto_sync
	})


func _load_account_state() -> void:
	var parsed: Variant = SafeSave.read_json(ACCOUNT_SAVE_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	is_signed_in = SafeSave.as_bool(d, "is_signed_in", false)
	provider = SafeSave.as_str(d, "provider", "")
	player_id = SafeSave.as_str(d, "player_id", "")
	display_name = SafeSave.as_str(d, "display_name", "")
	last_sync_unix = maxi(0, SafeSave.as_int(d, "last_sync_unix", 0))
	auto_sync = SafeSave.as_bool(d, "auto_sync", true)
	if player_id == "":
		is_signed_in = false
