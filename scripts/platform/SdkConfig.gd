extends RefCounted
## Dış SDK yapılandırma okuyucusu (res://config/sdk_config.json).
## Gerçek AdMob kimlikleri GDScript koduna yazılmaz; debug derlemede daima Google test kimlikleri kullanılır.

const CONFIG_PATH: String = "res://config/sdk_config.json"

## Google AdMob resmi Android test kimlikleri (debug derlemelerde daima bunlar kullanılır)
const TEST_ADMOB_APP_ID: String = "ca-app-pub-3940256099942544~3347511713"
const TEST_ADMOB_REWARDED_ID: String = "ca-app-pub-3940256099942544/5224354917"
## Politika gereği oyun ortası hediyeli reklam "Rewarded interstitial" biriminde açılmalıdır.
const TEST_ADMOB_REWARDED_INTERSTITIAL_ID: String = "ca-app-pub-3940256099942544/5354046379"

static var _cache: Dictionary = {}
static var _loaded: bool = false


static func load_config(force_reload: bool = false) -> Dictionary:
	if _loaded and not force_reload:
		return _cache
	_loaded = true
	_cache = {}
	if FileAccess.file_exists(CONFIG_PATH):
		var raw: String = FileAccess.get_file_as_string(CONFIG_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if typeof(parsed) == TYPE_DICTIONARY:
			_cache = parsed
	return _cache


static func get_rewarded_unit_id(is_debug: bool = OS.is_debug_build()) -> String:
	if is_debug:
		return TEST_ADMOB_REWARDED_ID
	var cfg: Dictionary = load_config()
	return str(cfg.get("admob_rewarded_unit_id", "")).strip_edges()


static func get_rewarded_interstitial_unit_id(is_debug: bool = OS.is_debug_build()) -> String:
	if is_debug:
		return TEST_ADMOB_REWARDED_INTERSTITIAL_ID
	var cfg: Dictionary = load_config()
	return str(cfg.get("admob_rewarded_interstitial_unit_id", "")).strip_edges()


static func is_ump_enabled() -> bool:
	var cfg: Dictionary = load_config()
	return bool(cfg.get("ump_enabled", true))


static func is_play_games_enabled() -> bool:
	var cfg: Dictionary = load_config()
	return bool(cfg.get("play_games_enabled", true))


static func get_play_games_app_id() -> String:
	var cfg: Dictionary = load_config()
	return str(cfg.get("play_games_app_id", "")).strip_edges()


static func get_privacy_policy_url() -> String:
	var cfg: Dictionary = load_config()
	return str(cfg.get("privacy_policy_url", "")).strip_edges()
