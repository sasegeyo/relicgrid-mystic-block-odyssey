extends RefCounted
## Grup 13: oyun sahnesini (GameScene) açılışta arka planda önceden yükler. İlk yüklemede büyük betikler
## derlendiği için masaüstünde ~1,1 sn sürüyordu ve oyuncu "Oyna"ya bastığında ekran donuyordu.
## Arka planda yüklenen sahne önbelleğe girer; change_scene_to_file aynı yolu önbellekten alır, yükleme
## bitmemişse onu bekler (iki kez yüklenmez). Testlerde çalışmaz (her test kendi yükler, hızlı kapanır).

const SavePaths := preload("res://scripts/SavePaths.gd")
const SCENES: Array[String] = ["res://scenes/GameScene.tscn"]

static var _held: Array = []  # önbellekte kalsın diye yüklenen sahnelerin referansı
static var _started: bool = false


static func start() -> void:
	if _started:
		return
	_started = true
	if SavePaths.dir() == "user://_test/":
		return
	for path in SCENES:
		if ResourceLoader.has_cached(path):
			continue
		ResourceLoader.load_threaded_request(path, "", false)


## Başka bir sahne eşzamanlı yüklenmeden önce çağrılır: arka planda süren yükleme bitene kadar bekler.
## (GameScene, ShopScene'i de önceden yükler; ikisi aynı anda yüklenirse yavaş telefonda çökme riski.)
static func wait_done() -> void:
	for path in SCENES:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var res: Resource = ResourceLoader.load_threaded_get(path)
			if res != null and not _held.has(res):
				_held.append(res)


## Arka plan yüklemesi bittiyse sahneyi tutar (önbellekten düşmesin). Bitti mi döner.
static func poll() -> bool:
	var all_done: bool = true
	for path in SCENES:
		var st: int = ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var res: Resource = ResourceLoader.load_threaded_get(path)
			if res != null and not _held.has(res):
				_held.append(res)
		elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			all_done = false
	return all_done
