extends RefCounted
## Google Play Games Services v2 Android arka ucu (Oturum Açma + Bulut Kayıt / Snapshots).
## Gerçek Android eklentisi (GodotPlayGameServices / PlayGamesServices) yüklüyse doğrudan onu kullanır.
## Masaüstü veya eklentisiz debug derlemelerinde test amaçlı yerel bulut simülasyonu sunar;
## yayın (release) derlemelerinde eklenti yoksa sahte oturum açmaz.

const SafeSave := preload("res://scripts/SafeSave.gd")
const SavePaths := preload("res://scripts/SavePaths.gd")

const SNAPSHOT_NAME: String = "relicgrid_cloud_v1"
const SIM_CLOUD_PATH: String = "user://cloud_snapshot_sim.json"

signal auth_completed(ok: bool, player_id: String, display_name: String, error_msg: String)
signal snapshot_loaded(ok: bool, data_str: String, error_msg: String)
signal snapshot_saved(ok: bool, error_msg: String)

var _plugin: Object = null
var _plugin_name: String = ""
var _signals_wired: bool = false
var _sim_cloud_path: String = SavePaths.p(SIM_CLOUD_PATH)
## Testlerde release davranışını simüle etmek için.
var force_release_mode: bool = false


func _init() -> void:
	for candidate in ["GodotPlayGameServices", "PlayGamesServices", "GodotPlayGamesServices"]:
		if Engine.has_singleton(candidate):
			_plugin = Engine.get_singleton(candidate)
			_plugin_name = candidate
			_wire_plugin_signals()
			break


func set_plugin_for_test(plugin: Object, name_tag: String = "MockPlayGames") -> void:
	_plugin = plugin
	_plugin_name = name_tag
	_signals_wired = false
	if _plugin != null:
		_wire_plugin_signals()


func has_native_plugin() -> bool:
	return _plugin != null


func is_simulation_allowed() -> bool:
	if force_release_mode:
		return false
	return OS.is_debug_build()


func get_backend_mode() -> String:
	if _plugin != null:
		return "native"
	if is_simulation_allowed():
		return "debug_sim"
	return "unavailable"


func sign_in(interactive: bool = true) -> void:
	if _plugin != null:
		if not interactive and _plugin.has_method("isAuthenticated"):
			_plugin.call("isAuthenticated")
			return
		if _plugin.has_method("signIn"):
			_plugin.call("signIn")
			return
		if _plugin.has_method("sign_in"):
			_plugin.call("sign_in")
			return
		auth_completed.emit(false, "", "", "Play Games eklentisi signIn yöntemini desteklemiyor.")
		return

	if is_simulation_allowed():
		var dev_hash: String = OS.get_unique_id()
		if dev_hash == "":
			dev_hash = "local_dev"
		var pid: String = "pgs_debug_" + dev_hash.sha256_text().substr(0, 12)
		var gname: String = "Play Oyuncu"
		auth_completed.emit(true, pid, gname, "")
		return

	auth_completed.emit(false, "", "", "Google Play Oyunlar eklentisi bu derlemede kurulu değil.")


func load_snapshot(snapshot_name: String = SNAPSHOT_NAME) -> void:
	if _plugin != null:
		if _plugin.has_method("loadGame"):
			_plugin.call("loadGame", snapshot_name)
			return
		if _plugin.has_method("loadSnapshot"):
			_plugin.call("loadSnapshot", snapshot_name)
			return
		if _plugin.has_method("load_snapshot"):
			_plugin.call("load_snapshot", snapshot_name)
			return
		snapshot_loaded.emit(false, "", "Play Games eklentisi bulut yüklemeyi desteklemiyor.")
		return

	if is_simulation_allowed():
		if not FileAccess.file_exists(_sim_cloud_path):
			snapshot_loaded.emit(true, "", "")
			return
		var raw: String = FileAccess.get_file_as_string(_sim_cloud_path)
		snapshot_loaded.emit(true, raw, "")
		return

	snapshot_loaded.emit(false, "", "Google Play Oyunlar bulut servisi kullanılamıyor.")


func save_snapshot(data_str: String, description: String = "RelicGrid Cloud Save", snapshot_name: String = SNAPSHOT_NAME) -> void:
	if _plugin != null:
		if _plugin.has_method("saveGame"):
			_plugin.call("saveGame", snapshot_name, description, data_str.to_utf8_buffer(), 0)
			return
		if _plugin.has_method("saveSnapshot"):
			_plugin.call("saveSnapshot", snapshot_name, data_str, description)
			return
		if _plugin.has_method("save_snapshot"):
			_plugin.call("save_snapshot", snapshot_name, data_str, description)
			return
		snapshot_saved.emit(false, "Play Games eklentisi bulut kaydını desteklemiyor.")
		return

	if is_simulation_allowed():
		var f := FileAccess.open(_sim_cloud_path, FileAccess.WRITE)
		if f == null:
			snapshot_saved.emit(false, "Yerel bulut dosyası yazılamadı.")
			return
		f.store_string(data_str)
		f.flush()
		f.close()
		snapshot_saved.emit(true, "")
		return

	snapshot_saved.emit(false, "Google Play Oyunlar bulut servisi kullanılamıyor.")


func clear_sim_cloud() -> void:
	if FileAccess.file_exists(_sim_cloud_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_sim_cloud_path))


func _wire_plugin_signals() -> void:
	if _plugin == null or _signals_wired:
		return
	_signals_wired = true
	for sig in ["userAuthenticated", "user_authenticated", "sign_in_success"]:
		if _plugin.has_signal(sig) and not _plugin.is_connected(sig, _on_native_auth):
			_plugin.connect(sig, _on_native_auth)
	for sig in ["sign_in_failed", "authentication_failed"]:
		if _plugin.has_signal(sig) and not _plugin.is_connected(sig, _on_native_auth_failed):
			_plugin.connect(sig, _on_native_auth_failed)
	for sig in ["gameLoaded", "snapshot_loaded", "on_snapshot_loaded"]:
		if _plugin.has_signal(sig) and not _plugin.is_connected(sig, _on_native_loaded):
			_plugin.connect(sig, _on_native_loaded)
	for sig in ["gameSaved", "snapshot_saved", "on_snapshot_saved"]:
		if _plugin.has_signal(sig) and not _plugin.is_connected(sig, _on_native_saved):
			_plugin.connect(sig, _on_native_saved)


func _on_native_auth(arg1: Variant = true, arg2: Variant = "", arg3: Variant = "") -> void:
	if typeof(arg1) == TYPE_BOOL:
		if not bool(arg1):
			auth_completed.emit(false, "", "", "Google Play Oyunlar oturumu açılamadı.")
			return
		var pid: String = str(arg2).strip_edges()
		var dname: String = str(arg3).strip_edges()
		if pid == "" and _plugin != null and _plugin.has_method("getCurrentPlayerId"):
			pid = str(_plugin.call("getCurrentPlayerId"))
		if dname == "" and _plugin != null and _plugin.has_method("getCurrentPlayerName"):
			dname = str(_plugin.call("getCurrentPlayerName"))
		auth_completed.emit(true, pid, dname if dname != "" else "Play Oyuncu", "")
	elif typeof(arg1) == TYPE_DICTIONARY:
		var d: Dictionary = arg1
		var pid_d: String = str(d.get("player_id", d.get("id", ""))).strip_edges()
		var name_d: String = str(d.get("display_name", d.get("name", "Play Oyuncu"))).strip_edges()
		auth_completed.emit(pid_d != "", pid_d, name_d, "" if pid_d != "" else "Oyuncu kimliği alınamadı.")
	elif typeof(arg1) == TYPE_STRING:
		var pid_s: String = str(arg1).strip_edges()
		var name_s: String = str(arg2).strip_edges()
		auth_completed.emit(pid_s != "", pid_s, name_s if name_s != "" else "Play Oyuncu", "")


func _on_native_auth_failed(err: Variant = "") -> void:
	auth_completed.emit(false, "", "", str(err) if str(err) != "" else "Google Play Oyunlar girişi başarısız.")


func _on_native_loaded(data: Variant) -> void:
	if typeof(data) == TYPE_PACKED_BYTE_ARRAY:
		snapshot_loaded.emit(true, (data as PackedByteArray).get_string_from_utf8(), "")
	elif typeof(data) == TYPE_STRING:
		snapshot_loaded.emit(true, str(data), "")
	elif typeof(data) == TYPE_DICTIONARY:
		var d: Dictionary = data
		var ok: bool = bool(d.get("ok", true))
		var raw: Variant = d.get("data", "")
		var s: String = (raw as PackedByteArray).get_string_from_utf8() if typeof(raw) == TYPE_PACKED_BYTE_ARRAY else str(raw)
		snapshot_loaded.emit(ok, s, str(d.get("error", "")))
	else:
		snapshot_loaded.emit(false, "", "Bulut kaydı çözümlenemedi.")


func _on_native_saved(ok: Variant = true, err: Variant = "") -> void:
	snapshot_saved.emit(bool(ok), str(err))
