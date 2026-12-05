extends Node
const SafeSave := preload("res://scripts/SafeSave.gd")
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

const SAVE_PATH: String = "user://ads.json"
const TEST_AD_SECONDS: float = 1.5
const DAILY_SHOP_REWARDED_LIMIT: int = 4  # x60 altın

# Google AdMob Yayın Yapılandırması (Android eklentisi kurulduğunda otomatik devreye girer)
# Canlıya çıkarken kendi AdMob birim kimliklerinizle değiştirin:
const ADMOB_REWARDED_UNIT_ID: String = "ca-app-pub-3940256099942544/5224354917"
const ADMOB_INTERSTITIAL_UNIT_ID: String = "ca-app-pub-3940256099942544/1033173712"
var _admob_singleton: Object = null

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
const MAX_GIFT_BACKLOG: int = 3


func _ready() -> void:
	_rng.randomize()
	_load()
	if _jitter <= 0.0:
		_roll_jitter()
	if Engine.has_singleton("PoingGodotAdMob"):
		_admob_singleton = Engine.get_singleton("PoingGodotAdMob")
	elif Engine.has_singleton("GodotAdMob"):
		_admob_singleton = Engine.get_singleton("GodotAdMob")


func has_live_admob() -> bool:
	return _admob_singleton != null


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
	await _play_test_ad("REKLAM (TEST)")
	_showing = false
	# Oyuncu zaten reklam izledi; baskı sıfırlanır, hemen ardından geçiş reklamı gelmez.
	_sync_day()
	_rewarded_today += 1
	_count_ad()
	_pressure = 0.0
	_play_seconds_since_ad = 0.0
	_save()
	rewarded_ad_finished.emit(placement, true)
	AnalyticsManager.log_event("ad_watched", {"type": "rewarded", "placement": placement})
	if on_done.is_valid():
		on_done.call(true)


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
			then_do.call()
			return
	await _play_test_ad("REKLAM (TEST)")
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
			then_do.call()
		)
	)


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


func _flush_queued_save() -> void:
	if _save_queued:
		_save_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if _save_queued:
			_save_now()


## Hemen yazar (testler ve kritik anlar için).
func _save_now() -> void:
	_save_queued = false
	_unsaved_play_seconds = 0.0
	var save_ok: bool = SafeSave.write_json(SAVE_PATH, {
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
		"gift_backlog": gift_backlog
	})
	last_save_ok = save_ok
	if not save_ok:
		_on_save_failed()


func _load() -> void:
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
	m.title_text = "HEDİYELİ REKLAM"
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
	var milestone_unlocked: bool = false
	while _milestones_claimed < AD_MILESTONES.size() and _ads_total >= int(AD_MILESTONES[_milestones_claimed]["ads"]):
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
			AnalyticsManager.log_event("ad_milestone", {"ads": int(m["ads"]), "type": str(m["type"])})
	if milestone_unlocked:
		_save_now()
	else:
		_save()


func _grant_booster(bid: String, amount: int) -> void:
	GameState.boosters[bid] = GameState.get_booster_count(bid) + amount
	GameState.save_game()
	GameState.state_updated.emit()


## Günün ilk açılışında bedava güçlendiricileri verir. Verilenlerin açıklamalarını döndürür.
## (Açıldığı gün zaten verildiği için o gün ikinci kez verilmez.)
func claim_daily_perks() -> Array:
	var today: String = GameState.get_today_key()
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
