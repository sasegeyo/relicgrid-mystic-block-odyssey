extends Node
const SafeSave := preload("res://scripts/SafeSave.gd")
const UmpConsentBackend := preload("res://scripts/platform/UmpConsentBackend.gd")
## KVKK & Google Play Uyumlu Oynanış Telemetri ve Analitik Yöneticisi.
## Kullanıcı açık rızası (consent_granted) verildiğinde tüm anonim oyun içi verileri
## (skor, kombo, satır, süre, mod, güçlendirici, oturum, D1/D7) user://analytics.json
## dosyasına kaydeder; FirebaseAnalytics eklentisi veya özel sunucu URL'si tanımlıysa iletir.

signal consent_changed(granted: bool)

const SavePaths := preload("res://scripts/SavePaths.gd")
var ANALYTICS_PATH: String = SavePaths.p("user://analytics.json")
const MAX_RECENT_RUNS: int = 50
# İleride kendi sunucunuza/Supabase'e göndermek isterseniz HTTPS uç noktasını buraya yazabilirsiniz:
const TELEMETRY_ENDPOINT: String = ""

var has_consent_decision: bool = false
var consent_granted: bool = false
var consent_timestamp: String = ""
var consent_source: String = "" # "kvkk" | "ump"
var player_uuid: String = ""
var _ump_backend: RefCounted = null

var first_day: String = ""
var sessions_count: int = 0
var total_play_seconds: int = 0
var active_days: Array = []
var milestones: Dictionary = {}

# Kapsamlı oyun içi istatistik & telemetri havuzu
var stats: Dictionary = {
	"pieces_placed": 0,
	"lines_cleared": 0,
	"max_combo": 0,
	"all_clears": 0,
	"games_started": 0,
	"games_finished": 0,
	"highest_score": 0,
	"total_score": 0,
	"revives_used": 0,
	"ads_watched": 0,
	"purchases_made": 0,
	"modes_played": {},
	"boosters_used": {}
}
var recent_runs: Array = []

# ---------------- A/B TESTLERİ ----------------
## Her oyuncu her deneyde kalıcı olarak bir gruba atanır (oyuncu kimliğinden, rastgele ama sabit).
## Grup, analitik oturum kaydına ve Firebase kullanıcı özelliğine ("ab_<deney>") yazılır;
## böylece D1/D7 geri dönüş, reklam sayısı ve satın almalar gruplara göre karşılaştırılabilir.
## Yeni deney: buraya bir satır ekle, kodda AnalyticsManager.ab_value("ad", varsayılan) ile oku.
## Bir deneyi bitirmek için kazanan değeri koda yaz ve satırı sil.
## A her zaman mevcut (kontrol) değer olsun.
const AB_TESTS: Dictionary = {
	# Oyun ortası reklam sıklığı: eşik çarpanı (küçük = daha sık reklam)
	"ad_freq": {"A": 1.0, "B": 0.8, "C": 1.25},
	# Sürüklerken parçanın parmağın ne kadar üstünde durduğu (hücre)
	"lift_gap": {"A": 0.9, "B": 0.6, "C": 1.2},
	# Hediyeli reklam ön ekranında geri sayım (saniye)
	"gift_intro": {"A": 5, "B": 3},
	# Normal Sonsuz zorluk artışı: 200 hamleden sonra büyük parça olasılığı artar (0 = artış yok).
	# Her set yine çözülebilir kalır (BlockSpawner.is_trio_solvable). Zayıf oyuncu etkilenmez (ilk 200 hamlede 0).
	# C eskiden 2.0 idi: oyuncuların 1/3'üne en sert rampayı vermek riskliydi, yumuşak bir ara değerle değiştirildi.
	"difficulty_ramp": {"A": 0.0, "B": 1.0, "C": 0.5},
	# Fever dolum hızı (satır başına). Küçük = Fever daha nadir, daha özel.
	"fever_charge": {"A": 0.20, "B": 0.10, "C": 0.15},
	# Sonsuz modlarda tur kombosu çarpanı: [artış, tavan]. Tavan 0 = tavansız (7 Aralık 2026, proje sahibi:
	# kombo büyüdükçe puan da büyüsün, Block Blast gibi). Altın ve lig puanı ödülleri ayrıca tavanlı.
	# A = hızlı artış, B = yavaş artış.
	"combo_curve": {"A": [0.45, 0.0], "B": [0.25, 0.0]},
}
## Bot ölçümüne göre önerilen gruplar. Sadece atama yoksa kullanılır: deney gerçek oyuncu verisi gelene kadar
## rastgele atamayla sürer (herkesi tek gruba zorlamak deneyi bitirirdi).
const AB_DEFAULTS: Dictionary = {
	"difficulty_ramp": "C",
	"fever_charge": "C",
	"combo_curve": "B",
}
var ab_assignments: Dictionary = {}

const MAX_PENDING_EVENTS: int = 64
var _firebase: Object = null
var _session_start_msec: int = 0
var _http: HTTPRequest = null
var _initialized: bool = false
var _pending_events: Array = []


func _ready() -> void:
	if OS.is_debug_build() and ResourceLoader.exists("res://autoload/PerfProbe.gd"):
		var probe: Node = load("res://autoload/PerfProbe.gd").new()
		probe.name = "PerfProbe"
		get_tree().root.add_child.call_deferred(probe)
	_session_start_msec = Time.get_ticks_msec()
	if Engine.has_singleton("FirebaseAnalytics"):
		_firebase = Engine.get_singleton("FirebaseAnalytics")
	_load()
	if player_uuid == "":
		player_uuid = _generate_uuid()
	_assign_ab_groups()
	var today: String = GameState.get_today_key()
	if first_day == "":
		first_day = today
	_initialized = true
	if consent_granted:
		_record_session_start(today)
		_flush_pending_events()
	elif has_consent_decision:
		_pending_events.clear()
	_save()
	# Autoload sırasından dolayı daha önce başlayan AdManager gibi dinleyicileri güncel rıza ile senkronize et
	if has_consent_decision:
		consent_changed.emit(consent_granted)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if consent_granted:
			total_play_seconds += get_session_seconds()
			_session_start_msec = Time.get_ticks_msec()
			_dirty = false
			_flush_acc = 0.0
			_save_now()
		elif _dirty:
			_dirty = false
			_flush_acc = 0.0
			_save_now()
		elif _writer != null:
			_writer.join()


func set_consent(granted: bool, source: String = "kvkk") -> void:
	has_consent_decision = true
	consent_granted = granted
	consent_source = source
	consent_timestamp = Time.get_datetime_string_from_system()
	_initialized = true
	if consent_granted:
		_sync_ab_to_firebase()
		_record_session_start(GameState.get_today_key())
		log_event("kvkk_consent_accepted", {"source": source})
		_flush_pending_events()
	else:
		_pending_events.clear()
		clear_telemetry_data(false)
	_save()
	consent_changed.emit(consent_granted)


## Kişiselleştirilmiş reklam yalnızca açık kullanıcı onayı verildikten sonra açılır.
func can_request_personalized_ads() -> bool:
	return has_consent_decision and consent_granted


## Birleşik UMP + KVKK onay akışı: kullanıcı aynı şeyi iki kez onaylamaz.
## on_done(granted: bool) tam bir kez çağrılır.
func request_consent_flow(on_need_kvkk_ui: Callable, on_done: Callable) -> void:
	if has_consent_decision:
		if on_done.is_valid():
			on_done.call(consent_granted)
		return
	if _ump_backend == null:
		_ump_backend = UmpConsentBackend.new()
	if _ump_backend.is_available():
		_ump_backend.request_consent(func(handled_by_ump: bool, granted: bool) -> void:
			if handled_by_ump:
				set_consent(granted, "ump")
				if on_done.is_valid():
					on_done.call(granted)
			else:
				if on_need_kvkk_ui.is_valid():
					on_need_kvkk_ui.call()
				elif on_done.is_valid():
					on_done.call(false)
		)
	else:
		if on_need_kvkk_ui.is_valid():
			on_need_kvkk_ui.call()
		elif on_done.is_valid():
			on_done.call(false)


func clear_telemetry_data(reset_consent: bool = false) -> void:
	milestones.clear()
	recent_runs.clear()
	active_days.clear()
	sessions_count = 0
	total_play_seconds = 0
	stats = {
		"pieces_placed": 0,
		"lines_cleared": 0,
		"max_combo": 0,
		"all_clears": 0,
		"games_started": 0,
		"games_finished": 0,
		"highest_score": 0,
		"total_score": 0,
		"revives_used": 0,
		"ads_watched": 0,
		"purchases_made": 0,
		"modes_played": {},
		"boosters_used": {}
	}
	if reset_consent:
		has_consent_decision = false
		consent_granted = false
		consent_timestamp = ""
	_save()


const AsyncSaveWriter := preload("res://scripts/AsyncSaveWriter.gd")
var _writer: RefCounted = null
var _dirty: bool = false
var _flush_acc: float = 0.0


func _process(delta: float) -> void:
	if _writer != null:
		_writer.poll()
	if not _dirty:
		return
	_flush_acc += delta
	if _flush_acc >= 15.0:
		_flush_acc = 0.0
		_dirty = false
		_save()


func _record_session_start(today: String) -> void:
	if not active_days.has(today):
		active_days.append(today)
	sessions_count += 1
	log_event("session_start", {
		"session": sessions_count,
		"days_active": active_days.size(),
		"os": OS.get_name(),
		"lang": ThemeManager.lang,
		"theme": ThemeManager.appearance_mode,
		"ab": ab_label()
	})


func _flush_pending_events() -> void:
	if _pending_events.is_empty() or not consent_granted:
		return
	var queued: Array = _pending_events.duplicate()
	_pending_events.clear()
	for ev in queued:
		if typeof(ev) == TYPE_DICTIONARY:
			var ed: Dictionary = ev
			_log_event_inner(str(ed.get("name", "")), ed.get("params", {}), false)


## Son olaylar (sadece ad + parametre, kişisel veri yok): hata ayıklama ve testler için.
const RECENT_MAX: int = 64
var recent_events: Array = []


func log_event(event_name: String, params: Dictionary = {}) -> void:
	_log_event_inner(event_name, params, true)


func _log_event_inner(event_name: String, params: Dictionary, record_recent: bool) -> void:
	if record_recent:
		recent_events.append({"name": event_name, "params": params.duplicate()})
		if recent_events.size() > RECENT_MAX:
			recent_events.pop_front()
	if not _initialized:
		if _pending_events.size() < MAX_PENDING_EVENTS:
			_pending_events.append({"name": event_name, "params": params.duplicate()})
		return
	if not consent_granted:
		if not has_consent_decision and _pending_events.size() < MAX_PENDING_EVENTS:
			_pending_events.append({"name": event_name, "params": params.duplicate()})
		return
	if not _pending_events.is_empty():
		_flush_pending_events()
	if _firebase != null and _firebase.has_method("log_event"):
		_firebase.call("log_event", event_name, params)
	if not milestones.has(event_name):
		milestones[event_name] = {
			"first_at": GameState.get_today_key(),
			"count": 1
		}
	else:
		milestones[event_name]["count"] = int(milestones[event_name].get("count", 0)) + 1

	match event_name:
		"piece_placed":
			stats["pieces_placed"] = int(stats["pieces_placed"]) + 1
		"line_cleared":
			stats["lines_cleared"] = int(stats["lines_cleared"]) + int(params.get("lines", 0))
			stats["max_combo"] = maxi(int(stats["max_combo"]), int(params.get("combo", 0)))
		"all_clear":
			stats["all_clears"] = int(stats["all_clears"]) + 1
		"game_started":
			stats["games_started"] = int(stats["games_started"]) + 1
			var m_key: String = str(params.get("mode", "unknown"))
			var mp: Dictionary = stats["modes_played"]
			mp[m_key] = int(mp.get(m_key, 0)) + 1
		"booster_used":
			var b_key: String = str(params.get("booster", "unknown"))
			var bp: Dictionary = stats["boosters_used"]
			bp[b_key] = int(bp.get(b_key, 0)) + 1
		"revive_used":
			stats["revives_used"] = int(stats["revives_used"]) + 1
		"ad_watched":
			stats["ads_watched"] = int(stats["ads_watched"]) + 1
		"interstitial_shown":
			pass
		"purchase_completed":
			stats["purchases_made"] = int(stats["purchases_made"]) + 1
		"economy_flow", "campaign_stage_result":
			pass
		"game_over":
			var sc: int = int(params.get("score", 0))
			var is_revive_cont: bool = bool(params.get("revive_continuation", false))
			var prev_sc: int = int(params.get("prev_score", 0))
			if not is_revive_cont:
				stats["games_finished"] = int(stats["games_finished"]) + 1
				stats["total_score"] = int(stats["total_score"]) + sc
			else:
				stats["total_score"] = int(stats["total_score"]) + maxi(0, sc - maxi(0, prev_sc))
			stats["highest_score"] = maxi(int(stats["highest_score"]), sc)
			recent_runs.append({
				"date": Time.get_datetime_string_from_system(),
				"mode": str(params.get("mode", int(GameState.active_mode))),
				"score": sc,
				"new_best": bool(params.get("new_best", false)),
				"session_sec": get_session_seconds()
			})
			while recent_runs.size() > MAX_RECENT_RUNS:
				recent_runs.pop_front()
			_try_upload_snapshot()

	# Yüksek frekanslı hamle olaylarında her kare diske yazma; 15sn batch kaydına bırak
	if event_name == "piece_placed" or event_name == "line_cleared":
		_dirty = true
	else:
		_dirty = false
		_flush_acc = 0.0
		_save()


func get_session_seconds() -> int:
	return int((Time.get_ticks_msec() - _session_start_msec) / 1000)


func export_telemetry_snapshot() -> Dictionary:
	return {
		"player_uuid": player_uuid,
		"consent_granted": consent_granted,
		"consent_timestamp": consent_timestamp,
		"device_os": OS.get_name(),
		"lang": ThemeManager.lang,
		"theme_mode": ThemeManager.appearance_mode,
		"first_day": first_day,
		"sessions_count": sessions_count,
		"total_play_seconds": total_play_seconds + get_session_seconds(),
		"active_days_count": active_days.size(),
		"stats": stats,
		"ab": ab_assignments,
		"recent_runs": recent_runs
	}


func _try_upload_snapshot() -> void:
	if not consent_granted or TELEMETRY_ENDPOINT == "" or DisplayServer.get_name() == "headless":
		return
	if _http == null:
		_http = HTTPRequest.new()
		add_child(_http)
	var body: String = JSON.stringify(export_telemetry_snapshot())
	var headers := PackedStringArray(["Content-Type: application/json"])
	_http.request(TELEMETRY_ENDPOINT, headers, HTTPClient.METHOD_POST, body)


func _generate_uuid() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "%08x-%04x-%04x-%04x-%08x" % [
		rng.randi(),
		rng.randi() & 0xFFFF,
		(rng.randi() & 0x0FFF) | 0x4000,
		(rng.randi() & 0x3FFF) | 0x8000,
		rng.randi()
	]


func _build_save_payload() -> Dictionary:
	return {
		"has_consent_decision": has_consent_decision,
		"consent_granted": consent_granted,
		"consent_source": consent_source,
		"consent_timestamp": consent_timestamp,
		"player_uuid": player_uuid,
		"first_day": first_day,
		"sessions_count": sessions_count,
		"total_play_seconds": total_play_seconds,
		"active_days": active_days,
		"milestones": milestones,
		"ab_assignments": ab_assignments,
		"stats": stats,
		"recent_runs": recent_runs
	}


func _save() -> void:
	if DisplayServer.get_name() == "headless":
		_save_now()
		return
	if _writer == null:
		_writer = AsyncSaveWriter.new()
	_writer.write(ANALYTICS_PATH, _build_save_payload())


func _save_now() -> void:
	if _writer != null:
		_writer.join()
	SafeSave.write_json(ANALYTICS_PATH, _build_save_payload())


func _load() -> void:
	if _writer != null:
		_writer.join()
	var parsed: Variant = SafeSave.read_json(ANALYTICS_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	has_consent_decision = SafeSave.as_bool(d, "has_consent_decision", false)
	consent_granted = SafeSave.as_bool(d, "consent_granted", false)
	consent_source = SafeSave.as_str(d, "consent_source", "")
	consent_timestamp = SafeSave.as_str(d, "consent_timestamp", "")
	player_uuid = SafeSave.as_str(d, "player_uuid", "")
	first_day = SafeSave.as_str(d, "first_day", "")
	sessions_count = maxi(0, SafeSave.as_int(d, "sessions_count", 0))
	total_play_seconds = maxi(0, SafeSave.as_int(d, "total_play_seconds", 0))
	var raw_days: Variant = d.get("active_days", [])
	if typeof(raw_days) == TYPE_ARRAY:
		active_days = raw_days
	var raw_ab: Variant = d.get("ab_assignments", {})
	if typeof(raw_ab) == TYPE_DICTIONARY:
		ab_assignments = raw_ab
	var raw_m: Variant = d.get("milestones", {})
	if typeof(raw_m) == TYPE_DICTIONARY:
		milestones = raw_m
	var raw_s: Variant = d.get("stats", {})
	if typeof(raw_s) == TYPE_DICTIONARY:
		for k in stats.keys():
			if raw_s.has(k):
				if k in ["modes_played", "boosters_used"]:
					if typeof(raw_s[k]) == TYPE_DICTIONARY:
						stats[k] = raw_s[k]
				else:
					stats[k] = raw_s[k]
	var raw_r: Variant = d.get("recent_runs", [])
	if typeof(raw_r) == TYPE_ARRAY:
		recent_runs = raw_r


# --- A/B ---

func _assign_ab_groups() -> void:
	for test in AB_TESTS.keys():
		var groups: Array = (AB_TESTS[test] as Dictionary).keys()
		groups.sort()
		var cur: String = str(ab_assignments.get(test, ""))
		if not groups.has(cur):
			ab_assignments[test] = groups[absi(hash(player_uuid + ":" + str(test))) % groups.size()]
	# Biten deneyleri kayıttan temizle
	for test in ab_assignments.keys():
		if not AB_TESTS.has(test):
			ab_assignments.erase(test)
	if consent_granted:
		_sync_ab_to_firebase()


func _sync_ab_to_firebase() -> void:
	if not consent_granted:
		return
	if _firebase != null and _firebase.has_method("set_user_property"):
		for test in ab_assignments.keys():
			_firebase.call("set_user_property", "ab_" + str(test), str(ab_assignments[test]))


## Oyuncunun bu deneydeki grubu ("A", "B", ...).
func ab_group(test: String) -> String:
	var fallback: String = str(AB_DEFAULTS.get(test, "A"))
	return str(ab_assignments.get(test, fallback))


## Oyuncunun grubuna ait değer. Deney yoksa varsayılan döner.
func ab_value(test: String, default_value: Variant) -> Variant:
	if not AB_TESTS.has(test):
		return default_value
	var table: Dictionary = AB_TESTS[test]
	return table.get(ab_group(test), default_value)


## "ad_freq=B,lift_gap=A" gibi kısa etiket (olay kayıtlarına eklenir).
func ab_label() -> String:
	var parts: Array = []
	var keys: Array = ab_assignments.keys()
	keys.sort()
	for k in keys:
		parts.append("%s=%s" % [k, ab_assignments[k]])
	return ",".join(parts)
