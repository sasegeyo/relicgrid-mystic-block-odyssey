extends Node
## Cihaz testi ölçer (yalnızca DEBUG derlemede ve açıkça istenince çalışır; mağaza sürümünde hiçbir şey yapmaz).
## Açmak için: komut satırına --perf-probe ekleyin YA DA cihazda user://perf_probe.on dosyasını oluşturun:
##   adb shell run-as <paket_adı> touch files/perf_probe.on
## Her 20 sn'de ve sahne değişince logcat'e "[PERF]" satırı yazar ve user://perf_log.csv'ye ekler:
##   sahne, kare sayısı, kare süresi p50/p95/p99/maks (ms), 33 ms üstü takılma sayısı,
##   statik bellek (MB), video belleği (MB), nesne sayısı, son kayıt süresi (ms), dokunma halkası birimi.

const REPORT_SEC: float = 20.0
const JANK_MS: float = 33.4
const MAX_SAMPLES: int = 4000
const SavePaths := preload("res://scripts/SavePaths.gd")
var LOG_PATH: String = SavePaths.p("user://perf_log.csv")

var enabled: bool = false
var _samples: PackedFloat32Array = PackedFloat32Array()
var _scene_name: String = ""
var _elapsed: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = OS.is_debug_build() and (OS.get_cmdline_user_args().has("--perf-probe") or OS.get_cmdline_args().has("--perf-probe") or FileAccess.file_exists("user://perf_probe.on"))
	set_process(enabled)
	if not enabled:
		return
	var f := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE if FileAccess.file_exists(LOG_PATH) else FileAccess.WRITE)
	if f != null:
		f.seek_end()
		if f.get_position() == 0:
			f.store_line("unix,scene,frames,p50_ms,p95_ms,p99_ms,max_ms,jank,static_mb,video_mb,objects,last_save_ms,hit_units")
		f.close()
	print("[PERF] açık · cihaz=%s · dpi=%d · ekran=%s · pencere=%s · halka=%.0f birim" % [OS.get_model_name(), DisplayServer.screen_get_dpi(), str(DisplayServer.screen_get_size()), str(DisplayServer.window_get_size()), ThemeManager.hit_min_units()])


func _process(delta: float) -> void:
	var cs: Node = get_tree().current_scene
	var nm: String = cs.name if cs != null else "-"
	if nm != _scene_name:
		if _scene_name != "":
			report()
		_scene_name = nm
	if _samples.size() < MAX_SAMPLES:
		_samples.append(delta * 1000.0)
	_elapsed += delta
	if _elapsed >= REPORT_SEC:
		report()


static func percentile(sorted_vals: PackedFloat32Array, q: float) -> float:
	if sorted_vals.is_empty():
		return 0.0
	var idx: int = clampi(int(ceil(q * sorted_vals.size())) - 1, 0, sorted_vals.size() - 1)
	return sorted_vals[idx]


## Biriken kareleri özetler, yazar ve sıfırlar. Özet sözlüğü döner (test için).
func report() -> Dictionary:
	_elapsed = 0.0
	if _samples.size() < 2:
		_samples.clear()
		return {}
	var s: PackedFloat32Array = _samples.duplicate()
	s.sort()
	var jank: int = 0
	for v in s:
		if v > JANK_MS:
			jank += 1
	var r: Dictionary = {
		"scene": _scene_name, "frames": s.size(),
		"p50": percentile(s, 0.50), "p95": percentile(s, 0.95), "p99": percentile(s, 0.99), "max": s[s.size() - 1],
		"jank": jank,
		"static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"save_ms": float(BoardSaveManager.last_save_usec) / 1000.0,
		"hit": ThemeManager.hit_min_units(),
	}
	_samples.clear()
	print("[PERF] %s kare=%d p50=%.1f p95=%.1f p99=%.1f maks=%.1f takılma=%d bellek=%.0fMB video=%.0fMB nesne=%d kayıt=%.1fms" % [r["scene"], r["frames"], r["p50"], r["p95"], r["p99"], r["max"], r["jank"], r["static_mb"], r["video_mb"], r["objects"], r["save_ms"]])
	var f := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
	if f != null:
		f.seek_end()
		f.store_line("%d,%s,%d,%.2f,%.2f,%.2f,%.2f,%d,%.1f,%.1f,%d,%.2f,%.0f" % [int(Time.get_unix_time_from_system()), r["scene"], r["frames"], r["p50"], r["p95"], r["p99"], r["max"], r["jank"], r["static_mb"], r["video_mb"], r["objects"], r["save_ms"], r["hit"]])
		f.close()
	return r
