extends Node
const SafeSave := preload("res://scripts/SafeSave.gd")
## Günlük Görevler: her gün 3 görev (gün anahtarına göre seçilir, herkes için aynı
## gün aynı görevler). Görev bitince oyuncu ödülünü "AL" ile alır: sezon XP'si +
## altın. Üçü de alınınca bonus güçlendirici.
##
## Oyun ilerlemeyi report(...) ile bildirir; reklam izleme görevi YOKTUR.

signal quests_updated
signal quest_completed(text: String)

const SavePaths := preload("res://scripts/SavePaths.gd")
var SAVE_PATH: String = SavePaths.p("user://daily_quests.json")
const QUESTS_PER_DAY: int = 3

## type: ilerleme türü. targets: [kolay, orta, zor]. text: %d hedefle doldurulur.
## max_type: true ise ilerleme toplanmaz, tek oyundaki en iyi değer alınır.
const POOL: Array = [
	{"type": "games", "text": "%d oyun bitir", "targets": [2, 3, 5], "xp": [60, 90, 140], "coins": [3, 5, 8]},
	{"type": "score_game", "text": "Tek oyunda %d puan yap", "targets": [800, 1500, 2500], "xp": [70, 110, 160], "coins": [4, 6, 10], "max_type": true},
	{"type": "lines", "text": "%d satır temizle", "targets": [15, 30, 50], "xp": [60, 100, 150], "coins": [3, 5, 8]},
	{"type": "combo", "text": "%d kez aynı anda 2+ satır temizle", "targets": [2, 4, 7], "xp": [70, 110, 160], "coins": [4, 6, 10]},
	{"type": "booster", "text": "%d güçlendirici kullan", "targets": [1, 2, 3], "xp": [50, 80, 110], "coins": [2, 4, 6]},
	{"type": "stage_win", "text": "%d Macera bölümü geç veya Sonsuz'da %d puan yap", "targets": [1, 2, 3], "alt_type": "endless_score", "alt_targets": [2000, 3500, 5000], "xp": [70, 110, 150], "coins": [4, 6, 10]},
	{"type": "daily", "text": "Günlük oyunu tamamla veya %d satır temizle", "targets": [1, 1, 1], "alt_type": "lines", "alt_targets": [25, 25, 25], "xp": [90, 90, 90], "coins": [5, 5, 5]},
]
## Üç görevin hepsi alınınca verilen bonus.
const ALL_DONE_BONUS: Dictionary = {"booster": "bomb", "amount": 1}

var day_key: String = ""
var quests: Array = []   # [{type, text, target, progress, xp, coins, claimed}]
var bonus_claimed: bool = false


func _ready() -> void:
	_load()
	_sync_day()


# --- OKUMA ---

func get_quests() -> Array:
	_sync_day()
	return quests


func _is_quest_done(q: Dictionary) -> bool:
	if int(q.get("progress", 0)) >= int(q.get("target", 1)):
		return true
	var at: String = str(q.get("alt_type", ""))
	if at != "" and int(q.get("alt_progress", 0)) >= int(q.get("alt_target", 1)):
		return true
	return false


func is_done(i: int) -> bool:
	return _is_quest_done(quests[i])


## Alternatifli görevde oyuncunun daha çok ilerlediği yolu gösterir.
func get_display_progress(q: Dictionary) -> Dictionary:
	var p1: int = int(q.get("progress", 0))
	var t1: int = maxi(1, int(q.get("target", 1)))
	var at: String = str(q.get("alt_type", ""))
	if at != "":
		var p2: int = int(q.get("alt_progress", 0))
		var t2: int = maxi(1, int(q.get("alt_target", 1)))
		if float(p2) / float(t2) > float(p1) / float(t1):
			return {"progress": p2, "target": t2}
	return {"progress": p1, "target": t1}


func get_claimable_count() -> int:
	_sync_day()
	var n: int = 0
	for i in range(quests.size()):
		if is_done(i) and not bool(quests[i]["claimed"]):
			n += 1
	if can_claim_bonus():
		n += 1
	return n


func all_claimed() -> bool:
	for q in quests:
		if not bool(q["claimed"]):
			return false
	return quests.size() > 0


func can_claim_bonus() -> bool:
	return all_claimed() and not bonus_claimed


## Yenilenmeye kalan süre ("5 sa 12 dk").
func get_time_left_label() -> String:
	var t: Dictionary = Time.get_datetime_dict_from_system()
	var left: int = 86400 - (int(t["hour"]) * 3600 + int(t["minute"]) * 60 + int(t["second"]))
	return "%d sa %d dk" % [left / 3600, (left % 3600) / 60]


# --- İLERLEME ---

## Oyundan ilerleme bildirimi. score_game gibi max_type görevlerde amount o
## oyundaki değerdir; diğerlerinde eklenecek miktardır.
func report(type: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	_sync_day()
	var changed: bool = false
	for q in quests:
		if bool(q["claimed"]) or _is_quest_done(q):
			continue
		var hit: bool = false
		if str(q["type"]) == type:
			if bool(q.get("max_type", false)):
				q["progress"] = maxi(int(q["progress"]), amount)
			else:
				q["progress"] = int(q["progress"]) + amount
			q["progress"] = mini(int(q["progress"]), int(q["target"]))
			hit = true
		var at: String = str(q.get("alt_type", ""))
		if at != "" and at == type:
			if bool(q.get("alt_max_type", false)):
				q["alt_progress"] = maxi(int(q.get("alt_progress", 0)), amount)
			else:
				q["alt_progress"] = int(q.get("alt_progress", 0)) + amount
			q["alt_progress"] = mini(int(q["alt_progress"]), maxi(1, int(q.get("alt_target", 1))))
			hit = true
		if hit:
			changed = true
			if _is_quest_done(q):
				quest_completed.emit(quest_text(q))
	if changed:
		_save()
		quests_updated.emit()


# --- ÖDÜL ---

func _quest_tx_id(i: int) -> String:
	return "quest:%s:%d" % [day_key, i]


func _bonus_tx_id() -> String:
	return "quest_bonus:%s" % day_key


func claim(i: int) -> bool:
	_sync_day()
	if i < 0 or i >= quests.size() or not is_done(i) or bool(quests[i]["claimed"]):
		return false
	var q: Dictionary = quests[i]
	var applied: bool = GameState.apply_reward_once(_quest_tx_id(i), {"coins": int(q["coins"])}, true)
	var xp_applied: bool = BattlePass.add_bonus_xp_once("xp:" + _quest_tx_id(i), int(q["xp"]))
	q["claimed"] = true
	applied = applied or xp_applied
	_save_now()
	quests_updated.emit()
	return applied


## Gün biterken tamamlanmış ama alınmamış görev ödüllerini oyuncu adına verir (eskiden siliniyordu).
func _auto_claim_leftovers() -> void:
	if quests.size() != QUESTS_PER_DAY:
		return
	var given: int = 0
	var any_applied: bool = false
	for i in range(quests.size()):
		var q: Dictionary = quests[i]
		if _is_quest_done(q) and not bool(q["claimed"]):
			var applied: bool = GameState.apply_reward_once(_quest_tx_id(i), {"coins": int(q["coins"])}, false)
			var xp_applied: bool = BattlePass.add_bonus_xp_once("xp:" + _quest_tx_id(i), int(q["xp"]))
			q["claimed"] = true
			if applied or xp_applied:
				given += 1
				any_applied = true
	if all_claimed() and not bonus_claimed:  # elle alınmış görevlerin bonusu da kaybolmasın
		var bid: String = str(ALL_DONE_BONUS["booster"])
		if GameState.apply_reward_once(_bonus_tx_id(), {"booster": bid, "booster_amount": int(ALL_DONE_BONUS["amount"])}, false):
			any_applied = true
		bonus_claimed = true
	if any_applied:
		GameState.save_game_now()
		AnalyticsManager.log_event("quests_auto_claimed", {"count": given})


func claim_bonus() -> bool:
	if not can_claim_bonus():
		return false
	var bid: String = str(ALL_DONE_BONUS["booster"])
	var applied: bool = GameState.apply_reward_once(_bonus_tx_id(), {"booster": bid, "booster_amount": int(ALL_DONE_BONUS["amount"])}, true)
	bonus_claimed = true
	_save_now()
	quests_updated.emit()
	return applied


# --- GÜN DEĞİŞİMİ ---

func _sync_day() -> void:
	var today: String = GameState.get_today_key()
	# Saat geri alınmışsa (today < day_key) görevler sıfırlanmaz: saat hilesiyle tekrar ödül alınamasın.
	# Tarih anahtarı YYYY-AA-GG olduğu için metin karşılaştırması tarih sırasıyla aynıdır.
	if quests.size() == QUESTS_PER_DAY and today <= day_key:
		return
	_auto_claim_leftovers()
	day_key = today
	bonus_claimed = false
	quests = _generate_for_day(today)
	_save()
	quests_updated.emit()


## Gün anahtarından tohumlu seçim: aynı gün herkese aynı 3 görev, zorluk sırayla
## kolay / orta / zor. Günlük oyun görevi en fazla bir kez gelir.
func _generate_for_day(key: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("relicgrid-quests-" + key)
	var idx: Array = []
	for i in range(POOL.size()):
		idx.append(i)
	# Fisher-Yates
	for i in range(idx.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = idx[i]
		idx[i] = idx[j]
		idx[j] = tmp
	var out: Array = []
	for k in range(QUESTS_PER_DAY):
		var p: Dictionary = POOL[idx[k]]
		var tier: int = k  # 0 kolay, 1 orta, 2 zor
		var target: int = int(p["targets"][tier])
		var text: String = str(p["text"])
		var fmt: String = text
		var args: Array = []
		var alt_type: String = str(p.get("alt_type", ""))
		var alt_target: int = 0
		if alt_type != "":
			alt_target = int(p["alt_targets"][tier])
			if text.count("%d") >= 2:
				args = [target, alt_target]
			elif text.contains("%d"):
				args = [alt_target]
		elif text.contains("%d"):
			args = [target]
		if not args.is_empty():
			text = text % args
		var qd: Dictionary = {
			"type": str(p["type"]),
			"text": text,
			# Gösterim dile göre: şablon çevrilir, sayılar sonra konur ("Clear 30 lines", "2 finish games" değil).
			"fmt": fmt,
			"args": args,
			"target": target,
			"progress": 0,
			"xp": int(p["xp"][tier]),
			"coins": int(p["coins"][tier]),
			"claimed": false,
			"max_type": bool(p.get("max_type", false)),
		}
		if alt_type != "":
			qd["alt_type"] = alt_type
			qd["alt_target"] = alt_target
			qd["alt_progress"] = 0
			qd["alt_max_type"] = bool(p.get("alt_max_type", false))
		out.append(qd)
	return out


# --- KAYIT ---

## Kayıt birleştirme: aynı karede gelen kayıt istekleri tek yazmaya iner (eskiden satır temizleyen
## bir hamlede 3-4 ayrı güvenli kayıt yapılıyordu ve takılma yaratıyordu). Bekleyen kayıt
## uygulama arka plana atılınca / kapanınca / ağaçtan çıkarken hemen yazılır.
const SAVE_RETRY_SEC: float = 2.0
var _save_queued: bool = false


func _save() -> void:
	if _save_queued:
		return
	_save_queued = true
	_flush_queued_save.call_deferred()


## Grup 13: ertelenmiş kayıt arka planda yazılır (bkz. GameState, scripts/AsyncSaveWriter.gd).
const AsyncSaveWriter := preload("res://scripts/AsyncSaveWriter.gd")
var async_saves: bool = true
var _writer: RefCounted = null


func _save_writer() -> RefCounted:
	if _writer == null:
		_writer = AsyncSaveWriter.new()
		_writer.on_done = _on_async_save_done
	return _writer


func _on_async_save_done(ok: bool) -> void:
	last_save_ok = ok
	if not ok:
		_on_save_failed()


func _poll_save_writer() -> void:
	if not _save_writer().poll() and is_inside_tree() and get_tree().process_frame.is_connected(_poll_save_writer):
		get_tree().process_frame.disconnect(_poll_save_writer)


func _save_payload() -> Dictionary:
	return {"day_key": day_key, "quests": quests, "bonus_claimed": bonus_claimed}


func _flush_queued_save() -> void:
	if not _save_queued:
		return
	if not async_saves or not is_inside_tree():
		_save_now()
		return
	_save_queued = false
	_save_writer().write(SAVE_PATH, _save_payload())
	if not get_tree().process_frame.is_connected(_poll_save_writer):
		get_tree().process_frame.connect(_poll_save_writer)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE:
		if _writer != null:
			_writer.join()
		if _save_queued:
			_save_now()


## Hemen yazar (testler ve kritik anlar için).
func _save_now() -> void:
	if _writer != null:
		_writer.join()
	_save_queued = false
	var save_ok: bool = SafeSave.write_json(SAVE_PATH, _save_payload())
	last_save_ok = save_ok
	if not save_ok:
		_on_save_failed()


func _load() -> void:
	if _writer != null:
		_writer.join()
	var parsed: Variant = SafeSave.read_json(SAVE_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	_apply_save_dict(parsed as Dictionary)


func export_cloud_payload() -> Dictionary:
	return _save_payload().duplicate(true)


func import_cloud_payload(data: Dictionary) -> void:
	if data.is_empty():
		return
	_apply_save_dict(data)
	_save_now()
	quests_updated.emit()


func _apply_save_dict(d: Dictionary) -> void:
	day_key = SafeSave.as_str(d, "day_key", "")
	bonus_claimed = SafeSave.as_bool(d, "bonus_claimed", false)
	quests = []
	var raw: Variant = d.get("quests", [])
	if typeof(raw) == TYPE_ARRAY:
		for q in raw:
			if typeof(q) == TYPE_DICTIONARY and (q as Dictionary).has("type"):  # bozuk kayıt: eksik görev atlanır, gün yeniden üretilir
				var qd: Dictionary = (q as Dictionary).duplicate()
				var q_type: String = SafeSave.as_str(qd, "type", "")
				if q_type == "":
					continue
				qd["type"] = q_type
				qd["text"] = SafeSave.as_str(qd, "text", "")
				qd["fmt"] = SafeSave.as_str(qd, "fmt", "")
				var raw_args: Variant = qd.get("args", [])
				var clean_args: Array = []
				if typeof(raw_args) == TYPE_ARRAY:
					for a in raw_args:
						if typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT:
							clean_args.append(int(a))
				qd["args"] = clean_args
				qd["claimed"] = SafeSave.as_bool(qd, "claimed", false)
				qd["target"] = maxi(1, SafeSave.as_int(qd, "target", 1))
				qd["progress"] = maxi(0, SafeSave.as_int(qd, "progress", 0))
				qd["xp"] = maxi(0, SafeSave.as_int(qd, "xp", 0))
				qd["coins"] = maxi(0, SafeSave.as_int(qd, "coins", 0))
				qd["max_type"] = SafeSave.as_bool(qd, "max_type", false)
				var alt_t: String = SafeSave.as_str(qd, "alt_type", "")
				if alt_t != "":
					qd["alt_type"] = alt_t
					qd["alt_target"] = maxi(1, SafeSave.as_int(qd, "alt_target", 1))
					qd["alt_progress"] = maxi(0, SafeSave.as_int(qd, "alt_progress", 0))
					qd["alt_max_type"] = SafeSave.as_bool(qd, "alt_max_type", false)
				quests.append(qd)


## Kayıt yazılamadıysa (ör. depolama dolu) veri bellekte kalır; 2 sn sonra ve uygulama
## arka plana atılınca/kapanınca yeniden denenir. Bekleyen bayrak açık kalır.
var last_save_ok: bool = true
var _save_retry_armed: bool = false


func _on_save_failed() -> void:
	_save_queued = true
	push_warning("Kayıt yazılamadı, yeniden denenecek: " + SAVE_PATH)
	if _save_retry_armed or not is_inside_tree():
		return
	_save_retry_armed = true
	get_tree().create_timer(SAVE_RETRY_SEC).timeout.connect(_retry_failed_save)


func _retry_failed_save() -> void:
	_save_retry_armed = false
	if _save_queued:
		_save_now()


## Görevin oyuncunun dilindeki cümlesi. Şablon ve sayı sayısı uyuşmazsa (eski kayıt) kayıtlı metin çevrilir.
func quest_text(q: Dictionary) -> String:
	var fmt: String = str(q.get("fmt", ""))
	var args: Array = q.get("args", []) if typeof(q.get("args", [])) == TYPE_ARRAY else []
	if fmt != "" and fmt.count("%d") == args.size():
		var loc: String = ThemeManager.localize(fmt)
		if loc.count("%d") == args.size():
			return loc % args if not args.is_empty() else loc
	return ThemeManager.localize(str(q.get("text", "")))
