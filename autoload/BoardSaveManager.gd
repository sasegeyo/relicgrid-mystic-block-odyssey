extends Node
const SafeSave := preload("res://scripts/SafeSave.gd")
const ScenePreloader := preload("res://scripts/ScenePreloader.gd")
## Otomatik oyun içi durum kaydı ve kaldığın yerden devam yöneticisi.
## Her oyun modunun kendi kayıt yuvası vardır (user://saved_run_<mod>.json),
## kampanyada ise her bölüm ayrı kaydedilir (user://saved_run_0_s<bolum>.json):
## başka bir bölüme veya moda başlamak yarım kalan kaydı silmez.

const SavePaths := preload("res://scripts/SavePaths.gd")
var SAVED_RUN_TEMPLATE: String = SavePaths.p("user://saved_run_%d.json")
var SAVED_CAMPAIGN_TEMPLATE: String = SavePaths.p("user://saved_run_0_s%d.json")
var LEGACY_SAVED_RUN_PATH: String = SavePaths.p("user://saved_run.json")


## Kayıt birleştirme: kare başına en fazla bir ertelenmiş yazma; PAUSED, WM_CLOSE_REQUEST ve EXIT_TREE'de hemen yazılır.
signal save_failed(path: String)

var _save_queued: bool = false
var _pending_saves: Dictionary = {}
var last_save_ok: bool = true

## Grup 13: her hamleden sonraki ertelenmiş kayıt dosyaya arka plan iş parçacığında yazılır; oyun karesi
## dosya işlemini (yeniden adlandırma, diske yazma) beklemez. Kurallar:
##   - Aynı anda en fazla bir yazma işi vardır; yenisi gelirse kuyrukta bekler, iş bitince yazılır.
##   - Dosyaya dokunan her ana iş parçacığı işlemi (anlık kayıt, silme, okuma, listeleme) önce işin
##     bitmesini bekler (_join_write). Böylece silinen kayıt geri gelmez, yarım dosya okunmaz.
##   - Uygulama arka plana giderken / kapanırken bekleyenler hemen ve eşzamanlı yazılır.
##   - Testler için async_writes = false ile eski eşzamanlı davranışa dönülebilir.
var async_writes: bool = true
var _write_task: int = -1
var _inflight: Dictionary = {}          # yol -> veri (yazılmakta olan)
var _thread_failed: Array = []          # iş parçacığının yazamadığı yollar
var _thread_usec: int = 0
var _thread_mutex := Mutex.new()


func _ready() -> void:
	_migrate_legacy_save()
	# Grup 13: oyun sahnesi menüdeyken arka planda yüklensin ("Oyna"ya basınca donma olmasın)
	ScenePreloader.start()
	get_tree().process_frame.connect(_poll_preload)


func _poll_preload() -> void:
	if ScenePreloader.poll() and get_tree().process_frame.is_connected(_poll_preload):
		get_tree().process_frame.disconnect(_poll_preload)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE:
		_join_write()  # arka planda süren yazma bitmeden uygulama kapanmasın
		if _save_queued or not _pending_saves.is_empty():
			_save_now()


func _path_for_mode(mode: int, stage: int = 0) -> String:
	if mode == int(GameState.PlayMode.CAMPAIGN) and stage > 0:
		return SAVED_CAMPAIGN_TEMPLATE % stage
	return SAVED_RUN_TEMPLATE % mode


## Eski tek yuvalı kayıtları yeni yuvaya (kampanyada bölüm bazlı yuvaya) taşır.
func _migrate_legacy_save() -> void:
	if FileAccess.file_exists(LEGACY_SAVED_RUN_PATH):
		var data: Dictionary = _read_json(LEGACY_SAVED_RUN_PATH)
		if not data.is_empty() and data.has("mode"):
			var target: String = _path_for_mode(int(data["mode"]), int(data.get("stage", 0)))
			if not FileAccess.file_exists(target) and not _write_json(target, data):
				return  # taşınamadı: eski kaydı silme, sonraki açılışta yeniden denenir
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LEGACY_SAVED_RUN_PATH))

	var legacy_campaign_path: String = SAVED_RUN_TEMPLATE % int(GameState.PlayMode.CAMPAIGN)
	if FileAccess.file_exists(legacy_campaign_path):
		var cdata: Dictionary = _read_json(legacy_campaign_path)
		if not cdata.is_empty():
			var st: int = int(cdata.get("stage", 0))
			if st > 0:
				var ctarget: String = _path_for_mode(int(GameState.PlayMode.CAMPAIGN), st)
				if not FileAccess.file_exists(ctarget) and not _write_json(ctarget, cdata):
					return
		DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy_campaign_path))


func has_saved_run(mode: int, stage: int = 0) -> bool:
	var path: String = _path_for_mode(mode, stage)
	if _pending_saves.has(path) or _inflight.has(path):
		return true
	_join_write()
	return SafeSave.exists(path)


func save_run(payload: Dictionary) -> void:
	if payload.is_empty() or not payload.has("mode"):
		return
	var data: Dictionary = payload.duplicate(true)
	data["saved_at"] = int(Time.get_unix_time_from_system())
	var mode: int = int(payload["mode"])
	var stage: int = int(payload.get("stage", 0))
	_pending_saves[_path_for_mode(mode, stage)] = data
	if not _save_queued:
		_save_queued = true
		_flush_queued_save.call_deferred()


func _flush_queued_save() -> void:
	if not (_save_queued or not _pending_saves.is_empty()):
		return
	if not async_writes or not is_inside_tree():
		_save_now()
		return
	if _write_task != -1 and not WorkerThreadPool.is_task_completed(_write_task):
		# Önceki yazma sürüyor: bir sonraki karede yeniden dene (kayıtlar kuyrukta birleşir).
		_save_queued = true
		if not get_tree().process_frame.is_connected(_flush_queued_save):
			get_tree().process_frame.connect(_flush_queued_save, CONNECT_ONE_SHOT)
		return
	_join_write()
	_save_queued = false
	if _pending_saves.is_empty():
		return
	_inflight = _pending_saves.duplicate(true)
	_pending_saves.clear()
	_write_task = WorkerThreadPool.add_task(_write_batch_in_thread.bind(_inflight.duplicate(true)), false, "RelicGrid kayıt")
	if not get_tree().process_frame.is_connected(_poll_write):
		get_tree().process_frame.connect(_poll_write)


## Her karede: yazma bittiyse sonucunu topla (süre, hata bildirimi, yeniden deneme).
func _poll_write() -> void:
	if _write_task == -1 or WorkerThreadPool.is_task_completed(_write_task):
		_join_write()
		if is_inside_tree() and get_tree().process_frame.is_connected(_poll_write):
			get_tree().process_frame.disconnect(_poll_write)


## Arka plan iş parçacığı: yalnızca dosya yazar. Sinyal, uyarı ve analitik ana iş parçacığında (_join_write).
func _write_batch_in_thread(batch: Dictionary) -> void:
	var t0: int = Time.get_ticks_usec()
	var failed: Array = []
	for path in batch.keys():
		if not SafeSave.write_json(str(path), batch[path]):
			failed.append(str(path))
	_thread_mutex.lock()
	_thread_failed = failed
	_thread_usec = Time.get_ticks_usec() - t0
	_thread_mutex.unlock()


## Süren yazma işini bekler ve sonucunu işler (başarısız kayıtlar kuyruğa döner, yeniden denenir).
func _join_write() -> void:
	if _write_task == -1:
		return
	WorkerThreadPool.wait_for_task_completion(_write_task)
	_write_task = -1
	_thread_mutex.lock()
	var failed: Array = _thread_failed.duplicate()
	_thread_failed.clear()
	last_save_usec = _thread_usec
	_thread_mutex.unlock()
	last_save_ok = failed.is_empty()
	for path in failed:
		_report_write_failure(str(path))
		if not _pending_saves.has(path) and _inflight.has(path):
			_pending_saves[path] = _inflight[path]
	_inflight.clear()
	if not failed.is_empty():
		_arm_save_retry()


## Bekleyen tüm oyun içi kayıtları hemen diske yazar. Tümü başarılıysa true döner.
func _save_now() -> bool:
	_join_write()
	_save_queued = false
	if _pending_saves.is_empty():
		return true
	var t0: int = Time.get_ticks_usec()
	var batch: Dictionary = _pending_saves.duplicate()
	_pending_saves.clear()
	var all_ok: bool = true
	for path in batch.keys():
		if not _write_json(str(path), batch[path]):
			all_ok = false
			# Yazılamayan kayıt kuyruğa geri döner (bu arada daha yenisi geldiyse o kalır).
			if not _pending_saves.has(path):
				_pending_saves[path] = batch[path]
	last_save_usec = Time.get_ticks_usec() - t0
	if not all_ok:
		_arm_save_retry()
	return all_ok


## Son toplu kaydın dosyaya yazma süresi (mikrosaniye). Cihaz ölçümü (PerfProbe) için.
## Grup 13'ten beri ertelenmiş kayıtlar arka planda yazıldığından bu süre oyun karesine yansımaz.
var last_save_usec: int = 0


const SAVE_RETRY_SEC: float = 2.0
var _save_retry_armed: bool = false


func _arm_save_retry() -> void:
	if _save_retry_armed or not is_inside_tree():
		return
	_save_retry_armed = true
	get_tree().create_timer(SAVE_RETRY_SEC).timeout.connect(_retry_failed_save)


func _retry_failed_save() -> void:
	_save_retry_armed = false
	if not _pending_saves.is_empty():
		_save_now()


func load_run(mode: int, stage: int = 0) -> Dictionary:
	var path: String = _path_for_mode(mode, stage)
	if _pending_saves.has(path):
		return (_pending_saves[path] as Dictionary).duplicate(true)
	if _inflight.has(path):
		return (_inflight[path] as Dictionary).duplicate(true)
	_join_write()
	return _read_json(path)


## Ana menüdeki "DEVAM ET" butonu için en son kaydedilen yarım oyunu döndürür.
func get_latest_run() -> Dictionary:
	_join_write()
	var latest: Dictionary = {}
	var seen: Dictionary = {}
	var dir := DirAccess.open(SavePaths.dir())
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			# Asıl .json yoksa (yazma sırasında kapanma) sağlam .tmp/.bak da bulunur.
			var base_name: String = fname
			for suffix in [".tmp", ".bak"]:
				if base_name.ends_with(".json" + suffix):
					base_name = base_name.substr(0, base_name.length() - suffix.length())
			if not dir.current_is_dir() and base_name.begins_with("saved_run_") and base_name.ends_with(".json") and not seen.has(base_name):
				seen[base_name] = true
				var full_p: String = SavePaths.dir() + base_name
				var data: Dictionary = (_pending_saves[full_p] as Dictionary).duplicate(true) if _pending_saves.has(full_p) else _read_json(full_p)
				if not data.is_empty():
					if latest.is_empty() or SafeSave.as_int(data, "saved_at", 0) > SafeSave.as_int(latest, "saved_at", 0):
						latest = data
			fname = dir.get_next()
		dir.list_dir_end()
	for path in _pending_saves.keys():
		var pdata: Dictionary = _pending_saves[path]
		if not pdata.is_empty():
			if latest.is_empty() or SafeSave.as_int(pdata, "saved_at", 0) > SafeSave.as_int(latest, "saved_at", 0):
				latest = pdata.duplicate(true)
	return latest


func clear_saved_run(mode: int, stage: int = 0) -> void:
	var path: String = _path_for_mode(mode, stage)
	_join_write()  # yazılmakta olan kayıt silindikten sonra geri gelmesin
	_pending_saves.erase(path)
	if _pending_saves.is_empty():
		_save_queued = false
	SafeSave.remove(path)  # .bak/.tmp de silinir, yoksa biten oyun geri gelir


func _write_json(path: String, data: Dictionary) -> bool:
	var ok: bool = SafeSave.write_json(path, data)
	last_save_ok = ok
	if not ok:
		_report_write_failure(path)
	return ok


func _report_write_failure(path: String) -> void:
	push_warning("BoardSaveManager: kayıt yazılamadı: %s" % path)
	save_failed.emit(path)
	if AnalyticsManager != null:
		AnalyticsManager.log_event("save_failed", {"path": path.get_file()})


func _read_json(path: String) -> Dictionary:
	var parsed: Variant = SafeSave.read_json(path)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed
