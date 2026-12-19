extends Node
const SafeSave := preload("res://scripts/SafeSave.gd")
const AdMobBackendScript := preload("res://scripts/platform/AdMobBackend.gd")
## Reklam yöneticisi (yer tutucu). Gerçek reklam SDK'sı (AdMob, AppLovin vb.)
## eklendiğinde sadece _play_test_ad() değişir; oyunun geri kalanı aynı kalır.
##
## - Ödüllü reklam (rewarded): oyuncu kendi seçer, karşılığında ödül alır.
## - Geçiş reklamı (interstitial): SABİT ARALIK YOK. "Reklam baskısı" sayacı oyun
##   içi olaylarla (aktif süre, biten tepsiler, temizlenen satırlar) dolar. Sayaç,
##   her seferinde rastgele seçilen ve oyuncuya göre ayarlanan eşiği geçince reklam
##   ilk uygun doğal arada çıkar (tepsi yenilenince ya da oyun bitince).
##   Eşiği belirleyenler:
##     * Oyuncunun kaç gündür oynadığı (yeni oyuncuya seyrek, eskiye daha sık)
##     * Bugün çok ödüllü reklam izlediyse daha seyrek
##     * Premium sezon kartı aldıysa daha seyrek; NO ADS aldıysa hiç
##     * Reklamdan hemen sonra oyunu kapatma (kaçma belirtisi) varsa geri çekilir
##   Korunan anlar: oyuncu ödüllü reklam teklifini REDDETTİĞİ an zorunlu reklam
##   çıkmaz; Rekor Bölgesi'nde ve büyük kombodan hemen sonra çıkmaz.
##   HEDİYELİ REKLAM: Geçiş reklamı Google'ın "rewarded interstitial" kuralına uygun çalışır.
##   Reklamdan ÖNCE "Hediyeli reklam: izlersen Hediye Çarkı" ekranı çıkar, geri sayım biter ve
##   reklam başlar; oyuncu "Hayır, teşekkürler" diyerek geçebilir (o zaman ne reklam ne hediye).
##   Bu ekran olmadan reklam karşılığı ödül vermek AdMob politikasına aykırı (hesap kapanabilir).
##   Gerçek SDK bağlanınca geçiş reklamı birimi "Rewarded interstitial" türünde açılmalı.
## - REKLAM YOLU (kalıcı ödüller): İzlenen tüm reklamlar (ödüllü + hediyeli) sayılır; belli
##   sayılarda kalıcı ödül açılır (AD_MILESTONES). Proje sahibinin kararı.
## - Günlük ödüllü reklam hakları (mağazada güçlendirici) günde sınırlıdır.

signal rewarded_ad_finished(placement: String, completed: bool)
signal interstitial_finished(placement: String)

const SavePaths := preload("res://scripts/SavePaths.gd")
var SAVE_PATH: String = SavePaths.p("user://ads.json")
const TEST_AD_SECONDS: float = 1.5
const DAILY_SHOP_REWARDED_LIMIT: int = 4  # x60 altın

# Google AdMob Yayın Yapılandırması: gerçek kimlikler config/sdk_config.json dosyasından okunur;
# debug derlemede daima Google test kimlikleri kullanılır (scripts/platform/SdkConfig.gd).
var _admob_singleton: Object = null
var _admob_backend: Node = null

# ---------------- AYAR TABLOSU (A/B testinde buradan oynanır) ----------------
## Baskı kaynakları
const PRESSURE_PER_SECOND: float = 1.0
const PRESSURE_PER_TRAY: float = 8.0
const PRESSURE_PER_LINE: float = 3.0
## Oyuncunun oynadığı gün sayısına göre temel eşik: [en az gün, eşik]
const BASE_THRESHOLDS: Array = [[0, 420.0], [2, 340.0], [4, 290.0], [8, 250.0]]
## Her reklamda eşik bu aralıkta rastgele çarpılır (oyuncu düzen fark etmesin).
const THRESHOLD_JITTER_MIN: float = 0.75
const THRESHOLD_JITTER_MAX: float = 1.35
## Bugün bu kadar ödüllü reklam izleyene eşik çarpanı.
const HEAVY_REWARDED_COUNT: int = 3
const HEAVY_REWARDED_MULT: float = 1.25
## Premium sezon kartı sahibine eşik çarpanı.
const PREMIUM_MULT: float = 1.5
## Kaçma belirtisi: reklamdan sonra bu kadar saniye içinde oyunu kapatırsa geri çekil.
const QUICK_QUIT_SECONDS: float = 20.0
const BACKOFF_STEP: float = 0.35
const BACKOFF_MAX_LEVEL: int = 3
## Reklamdan sonra bu kadar oynarsa geri çekilme bir kademe azalır.
const BACKOFF_RECOVER_SECONDS: float = 120.0
## Güvenlik sınırları (sabit aralık değil, sadece alt sınırlar)
const NEW_PLAYER_SECONDS: float = 300.0     # ilk kez oynayana ilk 5 dk reklam yok
const SESSION_WARMUP_SECONDS: float = 60.0  # her oturumda ilk 1 dk reklam yok
const MIN_GAP_SECONDS: float = 75.0         # iki reklam arası en az (aktif oyun)
const AFTER_DECLINE_SECONDS: float = 45.0   # ödüllü teklif reddedilince en az bu kadar oyun
## Hediyeli reklam ön ekranı (rewarded interstitial). false yapılırsa eski düz geçiş reklamına döner
## AMA o zaman reklamdan sonra hediye çarkı da kapatılmalı (politika).
const GIFTED_INTERSTITIAL: bool = true
const GIFT_INTRO_SECONDS: int = 5
## Oyuncu hediyeli reklamı geçerse baskının bu kadarı kalır (sonraki teklif biraz daha erken gelir).
const SKIP_PRESSURE_KEEP: float = 0.5
## Reklam Yolu: toplam izlenen reklam sayısına göre KALICI ödüller (sırayla açılır).
##   coins: bir kerelik altın · coin_bonus: kalıcı +% altın · daily_booster: her gün bedava güçlendirici
const AD_MILESTONES: Array = [
	{"ads": 5, "type": "coins", "amount": 200, "text": "+200 Altın"},
	{"ads": 15, "type": "coin_bonus", "amount": 5, "text": "Kalıcı +%5 altın kazancı"},
	{"ads": 30, "type": "daily_booster", "id": "refresh", "text": "Her gün 1 bedava Yenile"},
	{"ads": 50, "type": "coins", "amount": 750, "text": "+750 Altın"},
	{"ads": 75, "type": "coin_bonus", "amount": 5, "text": "Kalıcı +%5 altın kazancı (toplam %10)"},
	{"ads": 100, "type": "daily_booster", "id": "hammer", "text": "Her gün 1 bedava Çekiç"},
	{"ads": 150, "type": "coin_bonus", "amount": 10, "text": "Kalıcı +%10 altın kazancı (toplam %20)"},
	{"ads": 200, "type": "daily_booster", "id": "bomb", "text": "Her gün 1 bedava Bomba"},
]
# ------------------------------------------------------------------------------

const GiftWheelScript := preload("res://scripts/GiftWheel.gd")
const NoticeModalScript := preload("res://scripts/NoticeModal.gd")

var _rng := RandomNumberGenerator.new()
var _showing: bool = false

var _pressure: float = 0.0
var _jitter: float = 0.0
var _total_play_seconds: float = 0.0
var _session_play_seconds: float = 0.0
var _play_seconds_since_ad: float = 99999.0
var _play_seconds_since_decline: float = 99999.0
var _unsaved_play_seconds: float = 0.0

var _days_played: int = 0
var _last_play_day: String = ""
var _backoff_level: int = 0
var _watching_for_quick_quit: bool = false
var _recover_pending: bool = false

var _daily_key: String = ""
var _daily_shop_rewarded_used: int = 0
var _rewarded_today: int = 0

var _ads_total: int = 0
var _milestones_claimed: int = 0
var _perk_day: String = ""
var _pending_notices: Array = []
## Ana menüde gösterilmeyi bekleyen günlük hediye pencereleri (oturum sınırı dolunca ertelenir).
## Bildirimler kalıcıdır: uygulama kapansa da bir sonraki açılışta gösterilir.
var gift_backlog: Array = []
## Reklam izlendi, Hediye Çarkı'nın sonucu belirlendi ama ödül henüz verilmedi: {"tx": String, "index": int}.
## Uygulama çark çevrilmeden kapanırsa ödül bir sonraki açılışta verilir.
var pending_wheel: Dictionary = {}
const MAX_GIFT_BACKLOG: int = 3


func _ready() -> void:
	_rng.randomize()
	_load()
	_grant_pending_wheel()
	if GameState.vip:
		grant_vip_road()
	if _jitter <= 0.0:
		_roll_jitter()
	_admob_backend = AdMobBackendScript.new()
	add_child(_admob_backend)
	_admob_backend.set_personalized_ads(AnalyticsManager.can_request_personalized_ads())
	if not AnalyticsManager.consent_changed.is_connected(_on_consent_changed):
		AnalyticsManager.consent_changed.connect(_on_consent_changed)
	if Engine.has_singleton("PoingGodotAdMob"):
		_admob_singleton = Engine.get_singleton("PoingGodotAdMob")
	elif Engine.has_singleton("GodotAdMob"):
		_admob_singleton = Engine.get_singleton("GodotAdMob")


func _on_consent_changed(granted: bool) -> void:
	if _admob_backend != null:
		_admob_backend.set_personalized_ads(granted and AnalyticsManager.has_consent_decision)


func has_live_admob() -> bool:
	return (_admob_backend != null and _admob_backend.is_available()) or _admob_singleton != null


# --- ÖDÜLLÜ REKLAM ---

func is_rewarded_ready(_placement: String) -> bool:
	return not _showing


## Ödüllü reklam gösterir. Bittiğinde on_done.call(completed) çağrılır.
## completed == false ise oyuncu reklamı yarıda kapatmıştır; ödül verilmez.
func show_rewarded(placement: String, on_done: Callable) -> void:
	if _showing:
		# Başka reklam açıkken: cevapsız bırakma, yoksa çağıran düğme kalıcı olarak kilitli kalıyordu
		if on_done.is_valid():
			on_done.call(false)
		return
	_showing = true
	if _admob_backend != null and _admob_backend.is_available():
		_admob_backend.set_personalized_ads(AnalyticsManager.can_request_personalized_ads())
		_admob_backend.show_rewarded(func(completed: bool) -> void:
			_finish_rewarded(placement, completed, on_done)
		)
		return
	# Yayın derlemesinde reklam eklentisi yoksa sahte "test reklamı" gösterilip ödül verilmez.
	if not OS.is_debug_build():
		_finish_rewarded(placement, false, on_done)
		return
	await _play_test_ad("REKLAM (TEST)")
	_finish_rewarded(placement, true, on_done)


func _finish_rewarded(placement: String, completed: bool, on_done: Callable) -> void:
	_showing = false
	if completed:
		# Oyuncu zaten reklam izledi; baskı sıfırlanır, hemen ardından geçiş reklamı gelmez.
		_sync_day()
		_rewarded_today += 1
		_count_ad()
		_pressure = 0.0
		_play_seconds_since_ad = 0.0
		_save()
		AnalyticsManager.log_event("ad_watched", {"type": "rewarded", "placement": placement})
	rewarded_ad_finished.emit(placement, completed)
	if on_done.is_valid():
		on_done.call(completed)


# --- GÜNLÜK ÖDÜLLÜ HAKLAR ---

func get_shop_rewarded_left() -> int:
	_sync_day()
	return maxi(0, DAILY_SHOP_REWARDED_LIMIT - _daily_shop_rewarded_used)


func consume_shop_rewarded() -> void:
	_sync_day()
	_daily_shop_rewarded_used += 1
	_save()


# --- GEÇİŞ REKLAMI: BASKI SAYACI ---

## Oyun ekranı aktif oynanan süreyi buraya bildirir (her karede delta).
func add_play_time(delta: float) -> void:
	if _showing:
		return
	_sync_day()
	_total_play_seconds += delta
	_session_play_seconds += delta
	_play_seconds_since_ad += delta
	_play_seconds_since_decline += delta
	_pressure += delta * PRESSURE_PER_SECOND
	if _watching_for_quick_quit and _play_seconds_since_ad > QUICK_QUIT_SECONDS:
		_watching_for_quick_quit = false
	if _recover_pending and _play_seconds_since_ad >= BACKOFF_RECOVER_SECONDS:
		_recover_pending = false
		_backoff_level = maxi(0, _backoff_level - 1)
	_unsaved_play_seconds += delta
	if _unsaved_play_seconds >= 15.0:
		_save()


## Tepsideki parçalar bitti (bir tur tamamlandı).
func note_tray_finished() -> void:
	_pressure += PRESSURE_PER_TRAY


func note_lines_cleared(lines: int) -> void:
	if lines > 0:
		_pressure += PRESSURE_PER_LINE * float(lines)


## Oyuncu uygulamayı kapattı / arka plana aldı. Reklamdan hemen sonraysa kaçma belirtisi.
func note_session_interrupted() -> void:
	if _watching_for_quick_quit and _play_seconds_since_ad <= QUICK_QUIT_SECONDS:
		_backoff_level = mini(BACKOFF_MAX_LEVEL, _backoff_level + 1)
		_recover_pending = false
	_watching_for_quick_quit = false
	_session_play_seconds = 0.0
	_save_now()
	if GameState._save_queued:
		GameState._save_now()


func is_showing() -> bool:
	return _showing


## Şu anki eşik (oyuncuya göre ayarlanmış + rastgele).
func get_current_threshold() -> float:
	var base: float = float(BASE_THRESHOLDS[0][1])
	for row in BASE_THRESHOLDS:
		if _days_played >= int(row[0]):
			base = float(row[1])
	var mult: float = _jitter if _jitter > 0.0 else 1.0
	if _rewarded_today >= HEAVY_REWARDED_COUNT:
		mult *= HEAVY_REWARDED_MULT
	if BattlePass.premium:
		mult *= PREMIUM_MULT
	mult *= 1.0 + BACKOFF_STEP * float(_backoff_level)
	mult *= float(AnalyticsManager.ab_value("ad_freq", 1.0))  # A/B testi
	return base * mult


# --- GEÇİŞ REKLAMI: GÖSTERİM NOKTALARI ---

## Oyun içi doğal ara (tepsi yenilendi). Sabit aralık yok: reklam baskısı eşiği geçince çıkar
## (bkz. AYAR TABLOSU). protected_moment: Rekor Bölgesi ya da büyük kombo gibi oyuncunun
## keyif aldığı an; o zaman reklam bir sonraki araya kalır.
## Reklam gösterildiyse true döner; then_do çark kapanınca çalışır.
## ÖNEMLİ (proje sahibinin kararı): Oyun ortası geçiş reklamları AÇIK kalacak. Kapatmayın.
## Sıklık sabit değil, reklam baskısına bağlı; ödüllü teklif reddedildikten hemen sonra,
## Rekor Bölgesi'nde ve büyük kombolarda zaten çıkmaz. Ayar için AYAR TABLOSU'na bakın.
func try_mid_game_break(then_do: Callable, protected_moment: bool = false) -> bool:
	if protected_moment or not _should_show_interstitial():
		return false
	_run_interstitial("mid_game", then_do)
	return true


## Oyun sonu ekranından ayrılırken (Tekrar / Ana Menü / Sonraki Bölüm) çağrılır.
## declined_rewarded: oyuncu o ekranda ödüllü reklam teklifini (devam et, 2x altın)
## geri çevirdiyse true. O zaman zorunlu reklam GÖSTERİLMEZ; baskı bir sonraki
## oyunun doğal arasına devreder.
func on_game_end_continue(then_do: Callable, declined_rewarded: bool = false) -> void:
	if declined_rewarded:
		_play_seconds_since_decline = 0.0
	if not _should_show_interstitial():
		_save()
		if then_do.is_valid():
			then_do.call()
		return
	_run_interstitial("game_end", then_do)


func _run_interstitial(placement: String, then_do: Callable) -> void:
	# _showing çark kapanana kadar açık kalır: o sırada oynama süresi sayılmaz.
	_showing = true
	if GIFTED_INTERSTITIAL:
		AnalyticsManager.log_event("gift_ad_offered", {"placement": placement})
		var accepted: bool = await _ask_gift_intro()
		if not accepted:
			# Oyuncu geçti: reklam yok, hediye yok. Arka arkaya sormamak için arada süre bırak.
			AnalyticsManager.log_event("gift_ad_skipped", {"placement": placement})
			_pressure *= SKIP_PRESSURE_KEEP
			_play_seconds_since_ad = 0.0
			_roll_jitter()
			_save()
			_showing = false
			if then_do.is_valid():
				then_do.call()
			return
	if _admob_backend != null and _admob_backend.is_available():
		_admob_backend.set_personalized_ads(AnalyticsManager.can_request_personalized_ads())
		_admob_backend.show_rewarded_interstitial(func(completed: bool) -> void:
			_finish_interstitial(placement, completed, then_do)
		)
		return
	if not OS.is_debug_build():
		_finish_interstitial(placement, false, then_do)
		return
	await _play_test_ad("REKLAM (TEST)")
	_finish_interstitial(placement, true, then_do)


func _finish_interstitial(placement: String, completed: bool, then_do: Callable) -> void:
	if completed:
		_count_ad()
		AnalyticsManager.log_event("ad_watched", {"type": "gifted_interstitial", "placement": placement})
		_pressure = 0.0
		_play_seconds_since_ad = 0.0
		_watching_for_quick_quit = true
		_recover_pending = _backoff_level > 0
		_roll_jitter()
		_save()
		AnalyticsManager.log_event("interstitial_shown", {"placement": placement})
		interstitial_finished.emit(placement)
		_show_gift_wheel(then_do)
	else:
		_showing = false
		interstitial_finished.emit(placement)
		if then_do.is_valid():
			then_do.call()


func _should_show_interstitial() -> bool:
	if GameState.no_ads or _showing:
		return false
	if _total_play_seconds < NEW_PLAYER_SECONDS:
		return false
	if _session_play_seconds < SESSION_WARMUP_SECONDS:
		return false
	if _play_seconds_since_ad < MIN_GAP_SECONDS:
		return false
	if _play_seconds_since_decline < AFTER_DECLINE_SECONDS:
		return false
	return _pressure >= get_current_threshold()


func _roll_jitter() -> void:
	_jitter = _rng.randf_range(THRESHOLD_JITTER_MIN, THRESHOLD_JITTER_MAX)


func _show_gift_wheel(then_do: Callable) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 91
	var wheel: Control = GiftWheelScript.new()
	wheel.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(wheel)
	get_tree().root.add_child(layer)
	wheel.closed.connect(func() -> void:
		layer.queue_free()
		_show_pending_notices(func() -> void:
			_showing = false
			if then_do.is_valid():
				then_do.call()
		)
	)


## Günlük VIP Çarkı'nı açar (reklam yok). Bugün hakkı yoksa false döner ve hiçbir şey açmaz.
func show_vip_wheel(then_do: Callable = Callable()) -> bool:
	if not GameState.is_vip_wheel_available() or _showing:
		return false
	_showing = true
	GameState.mark_vip_wheel_used()
	var layer := CanvasLayer.new()
	layer.layer = 91
	var wheel: Control = GiftWheelScript.new()
	wheel.vip_mode = true
	wheel.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(wheel)
	get_tree().root.add_child(layer)
	wheel.closed.connect(func() -> void:
		layer.queue_free()
		_showing = false
		if then_do.is_valid():
			then_do.call()
	)
	AnalyticsManager.log_event("vip_wheel_open", {})
	return true


## Herkese açık günlük ücretsiz çark (reklam yok, VIP Çarkı'ndan çok daha düşük ödüllü).
func show_daily_wheel(then_do: Callable = Callable()) -> bool:
	if not GameState.is_daily_wheel_available() or _showing:
		return false
	_showing = true
	GameState.mark_daily_wheel_used()
	var layer := CanvasLayer.new()
	layer.layer = 91
	var wheel: Control = GiftWheelScript.new()
	wheel.vip_mode = false
	wheel.daily_mode = true
	wheel.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(wheel)
	get_tree().root.add_child(layer)
	wheel.closed.connect(func() -> void:
		layer.queue_free()
		_showing = false
		if then_do.is_valid():
			then_do.call()
	)
	AnalyticsManager.log_event("daily_wheel_open", {})
	return true


# --- TEST REKLAM EKRANI ---

func _play_test_ad(text_val: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var lbl := Label.new()
	lbl.text = text_val
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.add_theme_font_size_override("font_size", 40)
	bg.add_child(lbl)
	layer.add_child(bg)
	get_tree().root.add_child(layer)
	await get_tree().create_timer(TEST_AD_SECONDS).timeout
	layer.queue_free()


# --- KAYIT ---

func _sync_day() -> void:
	var today: String = GameState.get_today_key()
	if today > _daily_key:  # saat geri alınırsa günlük reklam sayaçları sıfırlanmaz
		_daily_key = today
		_daily_shop_rewarded_used = 0
		_rewarded_today = 0
		_save()
	if today > _last_play_day and _total_play_seconds > 0.0:  # saat geri alınınca gün sayısı artmaz
		_last_play_day = today
		_days_played += 1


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


## 5. tur: ertelenmiş kayıt (oyun sırasında her 15 sn) GameState gibi arka planda yazılır; kare beklemez.
## Anlık kayıt (_save_now), okuma ve uygulama arka plana giderken önce yazmanın bitmesi beklenir.
const AsyncSaveWriter := preload("res://scripts/AsyncSaveWriter.gd")
var _writer: RefCounted = null


func _save_writer() -> RefCounted:
	if _writer == null:
		_writer = AsyncSaveWriter.new()
		_writer.on_done = func(ok: bool) -> void:
			last_save_ok = ok
			if not ok:
				_on_save_failed()
	return _writer


func _poll_save_writer() -> void:
	if not _save_writer().poll() and is_inside_tree() and get_tree().process_frame.is_connected(_poll_save_writer):
		get_tree().process_frame.disconnect(_poll_save_writer)


func _flush_queued_save() -> void:
	if not _save_queued:
		return
	if not is_inside_tree():
		_save_now()
		return
	_save_queued = false
	_unsaved_play_seconds = 0.0
	_save_writer().write(SAVE_PATH, _save_payload())
	if not get_tree().process_frame.is_connected(_poll_save_writer):
		get_tree().process_frame.connect(_poll_save_writer)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and _admob_backend != null:
		_admob_backend.on_app_paused()
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE:
		if _writer != null:
			_writer.join()
		if _save_queued:
			_save_now()


## Hemen yazar (testler ve kritik anlar için).
func _save_now() -> void:
	_save_queued = false
	_unsaved_play_seconds = 0.0
	if _writer != null:
		_writer.join()  # arka planda süren eski yazma yenisini ezmesin
	var save_ok: bool = SafeSave.write_json(SAVE_PATH, _save_payload())
	last_save_ok = save_ok
	if not save_ok:
		_on_save_failed()


func _save_payload() -> Dictionary:
	return {
		"pressure": _pressure,
		"jitter": _jitter,
		"total_play_seconds": _total_play_seconds,
		"play_seconds_since_ad": _play_seconds_since_ad,
		"days_played": _days_played,
		"last_play_day": _last_play_day,
		"backoff_level": _backoff_level,
		"daily_key": _daily_key,
		"daily_shop_rewarded_used": _daily_shop_rewarded_used,
		"rewarded_today": _rewarded_today,
		"ads_total": _ads_total,
		"milestones_claimed": _milestones_claimed,
		"perk_day": _perk_day,
		"pending_notices": _pending_notices,
		"gift_backlog": gift_backlog,
		"pending_wheel": pending_wheel
	}


func _load() -> void:
	if _writer != null:
		_writer.join()
	var parsed: Variant = SafeSave.read_json(SAVE_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	_pressure = maxf(0.0, SafeSave.as_float(d, "pressure", 0.0))
	var jv: Variant = d.get("jitter", 0.0)
	_jitter = float(jv) if (typeof(jv) in [TYPE_INT, TYPE_FLOAT] and not is_nan(float(jv)) and not is_inf(float(jv))) else 0.0
	if _jitter <= 0.0:
		_roll_jitter()
	_total_play_seconds = maxf(0.0, SafeSave.as_float(d, "total_play_seconds", 0.0))
	_play_seconds_since_ad = maxf(0.0, SafeSave.as_float(d, "play_seconds_since_ad", 99999.0))
	_days_played = maxi(0, SafeSave.as_int(d, "days_played", 0))
	_last_play_day = SafeSave.as_str(d, "last_play_day", "")
	_backoff_level = clampi(SafeSave.as_int(d, "backoff_level", 0), 0, BACKOFF_MAX_LEVEL)
	_daily_key = SafeSave.as_str(d, "daily_key", "")
	_daily_shop_rewarded_used = maxi(0, SafeSave.as_int(d, "daily_shop_rewarded_used", 0))
	_rewarded_today = maxi(0, SafeSave.as_int(d, "rewarded_today", 0))
	_ads_total = maxi(0, SafeSave.as_int(d, "ads_total", 0))
	_milestones_claimed = clampi(SafeSave.as_int(d, "milestones_claimed", 0), 0, AD_MILESTONES.size())
	_perk_day = SafeSave.as_str(d, "perk_day", "")
	_pending_notices = []
	var raw_notes: Variant = d.get("pending_notices", [])
	if typeof(raw_notes) == TYPE_ARRAY:
		for n in raw_notes:
			if typeof(n) == TYPE_STRING:
				_pending_notices.append(n)
	pending_wheel = {}
	var raw_pw: Variant = d.get("pending_wheel", {})
	if typeof(raw_pw) == TYPE_DICTIONARY and SafeSave.as_str(raw_pw, "tx", "") != "":
		pending_wheel = {"tx": SafeSave.as_str(raw_pw, "tx", ""), "index": SafeSave.as_int(raw_pw, "index", 0), "vip": SafeSave.as_bool(raw_pw, "vip", false)}
	gift_backlog = []
	var raw_gifts: Variant = d.get("gift_backlog", [])
	if typeof(raw_gifts) == TYPE_ARRAY:
		for g in raw_gifts:
			if typeof(g) == TYPE_DICTIONARY and typeof(g.get("lines", null)) == TYPE_ARRAY and typeof(g.get("title", null)) == TYPE_STRING:
				gift_backlog.append(g)
	while gift_backlog.size() > MAX_GIFT_BACKLOG:
		gift_backlog.pop_front()


# --- HEDİYELİ REKLAM ÖN EKRANI ---

## "Hediyeli reklam" ekranını gösterir. Geri sayım biterse ya da İZLE'ye basılırsa true,
## "Hayır, teşekkürler" denirse false döner.
func _ask_gift_intro() -> bool:
	var layer := CanvasLayer.new()
	layer.layer = 92
	var m: Control = NoticeModalScript.new()
	m.title_text = "REKLAM SONRASI HEDİYE"  # Proje sahibi: atlanabilir normal reklam + ardından hediye
	m.body_lines = ["Kısa bir reklam izle, ardından Hediye Çarkı'nı çevir!", "Kesin ödül: en az 25 altın ya da 1 güçlendirici.", _next_milestone_line()]
	m.primary_text = "İZLE"
	m.secondary_text = "Hayır, teşekkürler"
	m.countdown = int(AnalyticsManager.ab_value("gift_intro", GIFT_INTRO_SECONDS))  # A/B testi
	var result: Array = [false]
	m.primary_pressed.connect(func() -> void: result[0] = true)
	layer.add_child(m)
	get_tree().root.add_child(layer)
	await m.closed
	layer.queue_free()
	return bool(result[0])


# --- REKLAM YOLU (KALICI ÖDÜLLER) ---

func get_ads_total() -> int:
	return _ads_total


## Sıradaki kilometre taşı ({} = hepsi açıldı).
func get_next_milestone() -> Dictionary:
	if _milestones_claimed >= AD_MILESTONES.size():
		return {}
	return AD_MILESTONES[_milestones_claimed]


func get_unlocked_milestones() -> Array:
	return AD_MILESTONES.slice(0, _milestones_claimed)


## Açılmış kalıcı altın bonusu (yüzde).
func get_coin_bonus_pct() -> int:
	var pct: int = 0
	for i in range(_milestones_claimed):
		var m: Dictionary = AD_MILESTONES[i]
		if str(m["type"]) == "coin_bonus":
			pct += int(m["amount"])
	return pct


func _next_milestone_line() -> String:
	var m: Dictionary = get_next_milestone()
	if m.is_empty():
		return ThemeManager.localize("Reklam Yolu tamamlandı. Teşekkürler!")
	return ThemeManager.localize("Reklam Yolu: %d/%d · Sıradaki: %s") % [_ads_total, int(m["ads"]), ThemeManager.localize(str(m["text"]))]


func _count_ad() -> void:
	_ads_total += 1
	if _claim_milestones(false):
		_save_now()
	else:
		_save()


## VIP: Reklam Yolu'nun bütün kilometre taşlarını hemen açar (izlenen reklam sayısı değişmez).
## Tekrar çağrılabilir: her ödül kendi işlem kimliğiyle bir kez verilir.
func grant_vip_road() -> void:
	if _claim_milestones(true):
		_save_now()


## Hak edilen kilometre taşlarını açar. force_all: VIP için sayıya bakmadan hepsi. Açılan oldu mu?
func _claim_milestones(force_all: bool) -> bool:
	var milestone_unlocked: bool = false
	while _milestones_claimed < AD_MILESTONES.size() and (force_all or _ads_total >= int(AD_MILESTONES[_milestones_claimed]["ads"])):
		var m: Dictionary = AD_MILESTONES[_milestones_claimed]
		_milestones_claimed += 1
		milestone_unlocked = true
		var tx_id: String = "ad_milestone:%d" % int(m["ads"])
		var applied: bool = true
		match str(m["type"]):
			"coins":
				applied = GameState.apply_reward_once(tx_id, {"coins": int(m["amount"])}, true)
			"daily_booster":
				# Açıldığı gün de hemen bir tane ver
				applied = GameState.apply_reward_once(tx_id, {"booster": str(m["id"]), "booster_amount": 1}, true)
		if applied:
			_pending_notices.append(str(m["text"]))
			AnalyticsManager.log_event("ad_milestone", {"ads": int(m["ads"]), "type": str(m["type"]), "vip": force_all})
	return milestone_unlocked


## Günün ilk açılışında bedava güçlendiricileri verir. Verilenlerin açıklamalarını döndürür.
## (Açıldığı gün zaten verildiği için o gün ikinci kez verilmez.)
func claim_daily_perks() -> Array:
	var today: String = GameState.get_today_key()
	if _perk_day > GameState.tomorrow_key():  # saat bir kez ileri alınmış: kalıcı kilit olmasın
		_perk_day = today
	if today <= _perk_day:  # aynı gün ya da saat geri alınmış
		return []
	var first_time: bool = _perk_day == ""
	_perk_day = today
	var given: Array = []
	if not first_time:
		var names: Dictionary = {"hammer": "Çekiç", "rotate": "Döndür", "refresh": "Yenile", "bomb": "Bomba"}
		for i in range(_milestones_claimed):
			var m: Dictionary = AD_MILESTONES[i]
			if str(m["type"]) == "daily_booster":
				var tx_id: String = "ad_perk:%s:%s" % [today, str(m["id"])]
				if GameState.apply_reward_once(tx_id, {"booster": str(m["id"]), "booster_amount": 1}, false):
					given.append("+1 " + ThemeManager.localize(str(names.get(str(m["id"]), "Güçlendirici"))))
		if not given.is_empty():
			GameState.save_game_now()
	_save_now()
	return given


## Bekleyen "kalıcı ödül açıldı" bildirimlerini alır (ana menü gösterir).
func pop_notices() -> Array:
	var out: Array = _pending_notices.duplicate()
	_pending_notices.clear()
	if not out.is_empty():
		_save()
	return out


## Hediye Çarkı açılırken sonucu kaydeder (ödül kaybolmasın). İşlem kimliğini döndürür.
func begin_wheel_reward(index: int, vip: bool = false) -> String:
	var tx: String = "%s:%d:%d" % ["vipwheel" if vip else "wheel", int(Time.get_unix_time_from_system()), _rng.randi()]
	pending_wheel = {"tx": tx, "index": index, "vip": vip}
	_save_now()
	return tx


## Çark ödülü verildi: bekleyen kaydı temizler.
func finish_wheel_reward() -> void:
	pending_wheel = {}
	_save()


## Önceki oturumda çevrilmeden kalan çark ödülünü verir ve oyuncuya bildirir.
func _grant_pending_wheel() -> void:
	if pending_wheel.is_empty():
		return
	var tx: String = str(pending_wheel.get("tx", ""))
	var is_vip: bool = bool(pending_wheel.get("vip", false))
	var seg: Dictionary = GiftWheelScript.segment(int(pending_wheel.get("index", 0)), is_vip)
	if GameState.apply_reward_once(tx, GiftWheelScript.reward_of(seg), true):
		var note: String = ("VIP Çarkı ödülün verildi: " if is_vip else "Hediye Çarkı ödülün verildi: ") + GiftWheelScript.describe(seg)
		if GameState.last_overflow_coins > 0:
			note += " (" + ThemeManager.localize("En çok %d: +%d Altın") % [GameState.FREE_BOOSTER_CAP, GameState.last_overflow_coins] + ")"
		_pending_notices.append(note)
	pending_wheel = {}
	_save_now()


## Günlük hediye penceresini kalıcı sıraya ekler (en eski fazlalık düşer).
func push_gift_notice(item: Dictionary) -> void:
	gift_backlog.append(item)
	while gift_backlog.size() > MAX_GIFT_BACKLOG:
		gift_backlog.pop_front()
	_save()


## Sıradaki günlük hediye penceresini alır (yoksa boş sözlük).
func pop_gift_notice() -> Dictionary:
	if gift_backlog.is_empty():
		return {}
	var item: Dictionary = gift_backlog.pop_front()
	_save()
	return item


## Bekleyen bildirimleri sırayla gösterip sonra then_do'yu çağırır.
func _show_pending_notices(then_do: Callable) -> void:
	var notes: Array = pop_notices()
	if notes.is_empty():
		if then_do.is_valid():
			then_do.call()
		return
	var layer := CanvasLayer.new()
	layer.layer = 92
	var m: Control = NoticeModalScript.new()
	m.title_text = "KALICI ÖDÜL AÇILDI!"
	var lines: Array = []
	for n in notes:
		lines.append(ThemeManager.localize(str(n)))
	lines.append(_next_milestone_line())
	m.body_lines = lines
	m.primary_text = "HARİKA"
	m.icon_name = "star"
	layer.add_child(m)
	get_tree().root.add_child(layer)
	m.closed.connect(func() -> void:
		layer.queue_free()
		if then_do.is_valid():
			then_do.call()
	)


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
