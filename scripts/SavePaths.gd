extends RefCounted
## Yayında sabit kayıt yolları. Test yalıtımını yalnızca geliştirme sürümü yükler.

static func dir() -> String:
	if OS.is_debug_build() and ResourceLoader.exists("res://scripts/TestMode.gd"):
		return load("res://scripts/TestMode.gd").dir()
	return "user://"


static func p(path: String) -> String:
	return dir() + path.trim_prefix("user://") if path.begins_with("user://") else path
