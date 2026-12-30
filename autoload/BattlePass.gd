extends Node
const SafeSave := preload("res://scripts/SafeSave.gd")
## Sezonluk Battle Pass: 28 günlük sezonlar, 50 kademe, Ücretsiz + Premium ödül yolu.
## Her 5 kademede bir büyük ödül (kilometre taşı). Kademe ödülleri Sezon ekranından toplanır.
## Kayıt: user://battle_pass.json (sezon değişince ilerleme sıfırlanır).

signal pass_updated

const SavePaths := preload("res://scripts/SavePaths.gd")
var SAVE_PATH: String = SavePaths.p("user://battle_pass.json")
const SEASON_LENGTH_DAYS: int = 28
const SEASON_EPOCH_DAY: int = 20780 # 2026-11-23 -> Sezon 1 başlangıcı
const TIER_COUNT: int = 50
# Kademe başına 650 XP: aktif oyuncu kartı ~13. günde bitirir. Proje sahibi (7 Aralık) kartın çabuk
# bitmesini istedi, yavaşlatılmadı. Model: tools/sezon_karti_modeli.py
const XP_PER_TIER: int = 650
const MILESTONE_EVERY: int = 5
## Sezonun 10. gününden sonra ilk kez başlayan oyuncuya ilk 7 gün 1,5x oyun XP telafisi.
const MID_SEASON_CATCHUP_MIN_DAY: int = 10
const MID_SEASON_CATCHUP_DAYS: int = 7
const MID_SEASON_CATCHUP_MULT: float = 1.5

## Kilometre taşı ödülleri (her 5 kademede bir). Tipler: "coins" (amount), "booster" (id, amount), "theme" (id)
const FREE_MILESTONES: Dictionary = {
	5: {"type": "booster", "id": "hammer", "amount": 1},
	10: {"type": "booster", "id": "refresh", "amount": 1},
	15: {"type": "booster", "id": "rotate", "amount": 1},
	20: {"type": "booster", "id": "bomb", "amount": 1},
	25: {"type": "coins", "amount": 100},
	30: {"type": "booster", "id": "hammer", "amount": 2},
	35: {"type": "booster", "id": "refresh", "amount": 2},
	40: {"type": "booster", "id": "bomb", "amount": 2},
	45: {"type": "booster", "id": "rotate", "amount": 2},
	50: {"type": "coins", "amount": 250}
}
const PREMIUM_MILESTONES: Dictionary = {
	5: {"type": "booster", "id": "bomb", "amount": 2},
	10: {"type": "booster", "id": "hammer", "amount": 3},
	15: {"type": "theme", "id": "obsidian_gold"},
	20: {"type": "booster", "id": "rotate", "amount": 3},
	25: {"type": "coins", "amount": 300},
	30: {"type": "booster", "id": "bomb", "amount": 3},
	35: {"type": "booster", "id": "refresh", "amount": 3},
	40: {"type": "booster", "id": "hammer", "amount": 4},
	45: {"type": "coins", "amount": 500},
	50: {"type": "theme", "id": "glacier_rune"}
}

var season_id: int = -1
var xp: int = 0
var purchase_receipts: Dictionary = {}
var premium: bool = false
var claimed_free: Array = []
var claimed_premium: Array = []
## Görev gibi dış kaynaklardan gelen XP'nin işlem kimlikleri (aynı XP iki kez verilmesin, kaybolmasın).
var applied_xp_txs: Array = []
const MAX_APPLIED_XP_TXS: int = 1000
var first_seen_epoch_day: int = -1
var catchup_until_epoch_day: int = -1
var _test_epoch_day_override: int = -1
var _loaded_once: bool = false


func _ensure_loaded() -> void:
	if not _loaded_once:
		_loaded_once = true
		_load()


func _ready() -> void:
	_ensure_loaded()
	_ensure_mid_season_catchup()
	_sync_season()


# --- SEZON ---

## Testlerde saatin ileri/geri alınmasını taklit etmek için gün kaydırması (oyunda hep 0).
var debug_day_offset: int = 0


func _current_epoch_day() -> int:
	if _test_epoch_day_override >= 0:
		return _test_epoch_day_override
	# Yerel gün (GameState ve günlük görevler gibi): sezon UTC'ye göre değil, oyuncunun gece yarısında döner.
	var local_unix: int = int(Time.get_unix_time_from_system()) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return int((local_unix + debug_day_offset * 86400) / 86400)


func get_season_day() -> int:
	var elapsed: int = maxi(0, _current_epoch_day() - SEASON_EPOCH_DAY)
	return (elapsed % SEASON_LENGTH_DAYS) + 1


func _ensure_mid_season_catchup() -> void:
	if first_seen_epoch_day >= 0:
		return
	var today: int = _current_epoch_day()
	first_seen_epoch_day = today
	if get_season_day() > MID_SEASON_CATCHUP_MIN_DAY:
		catchup_until_epoch_day = today + MID_SEASON_CATCHUP_DAYS
	else:
		catchup_until_epoch_day = -1
	_save()


func get_game_xp_multiplier() -> float:
	var today: int = _current_epoch_day()
	if catchup_until_epoch_day > 0 and today >= first_seen_epoch_day and today < catchup_until_epoch_day:
		return MID_SEASON_CATCHUP_MULT
	return 1.0


func _apply_xp_multiplier(base_xp: int) -> int:
	return int(round(float(base_xp) * get_game_xp_multiplier()))


func get_current_season_id() -> int:
	var day_index: int = _current_epoch_day()
	return maxi(1, int((day_index - SEASON_EPOCH_DAY) / SEASON_LENGTH_DAYS) + 1)


func get_days_left() -> int:
	var day_index: int = _current_epoch_day()
	var elapsed: int = maxi(0, day_index - SEASON_EPOCH_DAY)
	return SEASON_LENGTH_DAYS - (elapsed % SEASON_LENGTH_DAYS)


func _sync_season() -> void:
	var cur: int = get_current_season_id()
	# Sadece yeni sezona GEÇERKEN sıfırla. Saat geri alınınca (season_id > cur) parası ödenmiş
	# premium ve kazanılan XP silinmesin.
	if season_id == cur:
		return
	if season_id > cur:
		# Saat geri alındı. Daha önce oynanmış bu sezonun kaydı varsa onu geri getir
		# (ör. saat kazayla ileri gidip geri alındı: ücretli premium ve ilerleme geri gelir).
		# Kaydı yoksa mevcut sezon olduğu gibi kalır (premium ve XP silinmez).
		if season_archive.has(str(cur)):
			_archive_current()
			_restore_archived(cur)
			_save()
		return
	# Önceki sezondan kazanılıp alınmamış ödüller varsa kaybolmasın, otomatik dağıt
	# DİKKAT: claim_all() burada çağrılmaz; o da _sync_season() çağırır ve sonsuz döngü olur
	# (sezon değişince oyun çöküyordu). Sezon numarasına dokunmayan iç fonksiyon kullanılır.
	if season_id > 0 and xp > 0:
		_claim_all_no_sync()
	if season_id > 0:
		_archive_current()
	if season_archive.has(str(cur)):
		_restore_archived(cur)
	else:
		season_id = cur
		xp = 0
		premium = false
		claimed_free = []
		claimed_premium = []
	_save()


## Son oynanan sezonların durumu (en fazla SEASON_ARCHIVE_MAX). Saat ileri-geri oynarsa
## ücretli premium ve ilerleme kaybolmasın, alınmış ödüller ikinci kez alınamasın diye.
const SEASON_ARCHIVE_MAX: int = 3
var season_archive: Dictionary = {}


func _archive_current() -> void:
	if season_id <= 0:
		return
	season_archive[str(season_id)] = {
		"xp": xp, "premium": premium,
		"claimed_free": claimed_free.duplicate(), "claimed_premium": claimed_premium.duplicate(),
	}
	while season_archive.size() > SEASON_ARCHIVE_MAX:
		var oldest: String = ""
		for k in season_archive.keys():
			if oldest == "" or int(k) < int(oldest):
				oldest = k
		season_archive.erase(oldest)


func _restore_archived(sid: int) -> void:
	var a: Dictionary = season_archive.get(str(sid), {})
	season_archive.erase(str(sid))
	season_id = sid
	xp = maxi(0, SafeSave.as_int(a, "xp", 0))
	premium = SafeSave.as_bool(a, "premium", false)
	claimed_free = _tiers_from(a.get("claimed_free", []))
	claimed_premium = _tiers_from(a.get("claimed_premium", []))


static func _tiers_from(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) == TYPE_ARRAY:
		for t in raw:
			if typeof(t) in [TYPE_INT, TYPE_FLOAT] and not is_nan(float(t)) and not is_inf(float(t)):
				var ti: int = int(t)
				if ti >= 1 and ti <= TIER_COUNT and not out.has(ti):
					out.append(ti)
	return out


# --- İLERLEME ---

func get_tier() -> int:
	return mini(TIER_COUNT, int(xp / XP_PER_TIER))


func get_xp_into_tier() -> int:
	if get_tier() >= TIER_COUNT:
		return XP_PER_TIER
	return xp % XP_PER_TIER


static func _total_game_xp(score: int, won: bool = false, stars: int = 0, first_daily: bool = false) -> int:
	var total: int = clampi(int(maxi(0, score) / 20), 0, 200)
	if won:
		total += 80 + clampi(stars, 0, 3) * 25
	if first_daily:
		total += 150
	return maxi(total, 10)


## Oyun sonunda çağrılır. Döndürdüğü değer: kazanılan XP.
## already_rewarded_score > 0 (revive sonrası): toplam_hak(toplam_skor) - toplam_hak(daha_önce_ödenen_skor).
func award_game_xp(total_score: int, won: bool, stars: int = 0, first_daily: bool = false, already_rewarded_score: int = 0) -> int:
	_sync_season()
	if total_score <= already_rewarded_score and not won:
		return 0
	var total_xp: int = _apply_xp_multiplier(_total_game_xp(total_score, won, stars, first_daily))
	var prev_xp: int = _apply_xp_multiplier(_total_game_xp(already_rewarded_score, false, 0, false)) if already_rewarded_score > 0 else 0
	var gained: int = maxi(0, total_xp - prev_xp)
	if gained <= 0:
		return 0
	var before_tier: int = get_tier()
	var before_xp: int = xp
	xp = mini(xp + gained, TIER_COUNT * XP_PER_TIER)
	_save()
	pass_updated.emit()
	if get_tier() > before_tier:
		AudioManager.play_new_best()
		_log_tier_reached(before_tier)
	# Kart bittiyse (50. kademe) ekranda boşa giden XP gösterilmesin: yalnızca işleyen XP döner.
	return xp - before_xp


## Tek seferlik XP: aynı tx_id ikinci kez gelirse hiçbir şey vermez. Hemen diske yazar.
## Altın (GameState.apply_reward_once) ve XP ayrı dosyalarda olduğundan her biri kendi
## kimliğiyle korunur: arada uygulama kapanırsa tekrar almada eksik olan tamamlanır.
func add_bonus_xp_once(tx_id: String, amount: int) -> bool:
	_ensure_loaded()
	if tx_id == "" or applied_xp_txs.has(tx_id):
		return false
	applied_xp_txs.append(tx_id)
	while applied_xp_txs.size() > MAX_APPLIED_XP_TXS:
		applied_xp_txs.pop_front()
	add_bonus_xp(amount)
	_save_now()
	return true


## Görev gibi oyun dışı kaynaklardan gelen XP.
func add_bonus_xp(amount: int) -> void:
	if amount <= 0:
		return
	_sync_season()
	var before_tier: int = get_tier()
	xp = mini(xp + amount, TIER_COUNT * XP_PER_TIER)
	_save()
	pass_updated.emit()
	if get_tier() > before_tier:
		AudioManager.play_new_best()
		_log_tier_reached(before_tier)


# --- ÖDÜLLER ---

func is_milestone(tier: int) -> bool:
	return tier % MILESTONE_EVERY == 0


## Ücretsiz ve Premium yollarda 1..TIER_COUNT arası kademe ödüllerini döndürür.
func get_reward(tier: int, is_premium_track: bool) -> Dictionary:
	if is_premium_track:
		if PREMIUM_MILESTONES.has(tier):
			return PREMIUM_MILESTONES[tier]
		if tier % 3 == 0:
			var cycle_p: Array = ["bomb", "hammer", "rotate", "refresh"]
			var bid_p: String = str(cycle_p[(tier / 3) % cycle_p.size()])
			return {"type": "booster", "id": bid_p, "amount": 1 if tier < 25 else 2}
		return {"type": "coins", "amount": 15 + tier}

	if FREE_MILESTONES.has(tier):
		return FREE_MILESTONES[tier]
	return {"type": "coins", "amount": 5 + int(tier / 2)}


func is_claimed(tier: int, is_premium_track: bool) -> bool:
	return (claimed_premium if is_premium_track else claimed_free).has(tier)


func can_claim(tier: int, is_premium_track: bool) -> bool:
	if tier < 1 or tier > get_tier():
		return false
	if is_premium_track and not premium:
		return false
	return not is_claimed(tier, is_premium_track)


func _tx_id(tier: int, is_premium_track: bool) -> String:
	return "bp:S%d:%s:%d" % [season_id, "prem" if is_premium_track else "free", tier]


func _reward_to_grant_dict(reward: Dictionary) -> Dictionary:
	match str(reward.get("type", "")):
		"coins":
			return {"coins": int(reward.get("amount", 0))}
		"booster":
			return {"booster": str(reward.get("id", "")), "booster_amount": int(reward.get("amount", 1))}
		"theme":
			var tid: String = str(reward.get("id", ""))
			# Tema zaten alınmışsa ödül boşa gitmesin: temanın altın değeri iade edilir (Grup 15.7).
			if GameState.is_theme_unlocked(tid):
				return {"coins": theme_refund_coins(tid), "coins_apply_bonus": false}
			return {"theme": tid}
	return {}


## Zaten sahip olunan tema ödülü yerine verilecek altın (temanın mağaza fiyatı; bedava temada 1000).
static func theme_refund_coins(theme_id: String) -> int:
	var t: Dictionary = ThemeManager.THEMES.get(theme_id, {})
	var cost: int = int(t.get("cost", 0))
	return cost if cost > 0 else 1000


## Sezon hunisi: her yeni kademe için bir olay (aynı anda birkaç kademe atlanabilir).
func _log_tier_reached(before_tier: int) -> void:
	for t in range(before_tier + 1, get_tier() + 1):
		AnalyticsManager.log_event("bp_tier_reached", {"tier": t, "season": season_id, "premium": premium})


func claim(tier: int, is_premium_track: bool) -> bool:
	_sync_season()
	if not can_claim(tier, is_premium_track):
		return false
	AnalyticsManager.log_event("bp_claim", {"tier": tier, "track": "premium" if is_premium_track else "free", "season": season_id})
	var applied: bool = GameState.apply_reward_once(
		_tx_id(tier, is_premium_track),
		_reward_to_grant_dict(get_reward(tier, is_premium_track)),
		true
	)
	if is_premium_track:
		if not claimed_premium.has(tier):
			claimed_premium.append(tier)
	else:
		if not claimed_free.has(tier):
			claimed_free.append(tier)
	_save_now()
	pass_updated.emit()
	return applied


## Alınabilir tüm ödülleri tek seferde toplar. Döndürdüğü değer: toplanan ödül sayısı.
func claim_all() -> int:
	_sync_season()
	return _claim_all_no_sync()


## claim_all'ın sezon kontrolü yapmayan hali (_sync_season içinden güvenle çağrılır).
func _claim_all_no_sync() -> int:
	var n: int = 0
	var touched: bool = false
	for t in range(1, get_tier() + 1):
		for prem in [false, true]:
			if can_claim(t, prem):
				var applied: bool = GameState.apply_reward_once(
					_tx_id(t, prem),
					_reward_to_grant_dict(get_reward(t, prem)),
					false
				)
				var arr: Array = claimed_premium if prem else claimed_free
				if not arr.has(t):
					arr.append(t)
				touched = true
				AnalyticsManager.log_event("bp_claim", {"tier": t, "track": "premium" if prem else "free", "season": season_id, "all": true})
				if applied:
					n += 1
	if touched:
		GameState.save_game_now()
		_save_now()
		pass_updated.emit()
	return n


func get_claimable_count() -> int:
	var n: int = 0
	for t in range(1, get_tier() + 1):
		if can_claim(t, false):
			n += 1
		if can_claim(t, true):
			n += 1
	return n


## Gerçek mağaza IAP entegrasyonuna hazır Premium Pass satın alma (şimdilik ücretsiz test).
func purchase_premium() -> bool:
	_sync_season()
	if premium:
		return false
	premium = true
	_save()
	pass_updated.emit()
	return true


# --- KAYIT ---

## Kayıt birleştirme: aynı karede gelen kayıt istekleri tek yazmaya iner (eskiden satır temizleyen
## bir hamlede 3-4 ayrı güvenli kayıt yapılıyordu ve takılma yaratıyordu). Bekleyen kayıt
## uygulama arka plana atılınca / kapanınca / ağaçtan çıkarken hemen yazılır.
const AsyncSaveWriter := preload("res://scripts/AsyncSaveWriter.gd")
const SAVE_RETRY_SEC: float = 2.0
var _save_queued: bool = false
var _writer: RefCounted = null


func _ensure_writer() -> RefCounted:
	if _writer == null:
		_writer = AsyncSaveWriter.new()
		_writer.on_done = func(ok: bool) -> void:
			last_save_ok = ok
			if not ok:
				_on_save_failed()
	return _writer


func _process(_delta: float) -> void:
	if _writer != null:
		_writer.poll()


func _build_save_payload() -> Dictionary:
	return {
		"season_id": season_id,
		"xp": xp,
		"purchase_receipts": purchase_receipts,
		"premium": premium,
		"claimed_free": claimed_free,
		"claimed_premium": claimed_premium,
		"applied_xp_txs": applied_xp_txs,
		"season_archive": season_archive,
		"first_seen_epoch_day": first_seen_epoch_day,
		"catchup_until_epoch_day": catchup_until_epoch_day
	}


func _save() -> void:
	if _save_queued:
		return
	_save_queued = true
	_flush_queued_save.call_deferred()


func _flush_queued_save() -> void:
	if not _save_queued:
		return
	_save_queued = false
	if DisplayServer.get_name() == "headless":
		_save_now()
		return
	_ensure_writer().write(SAVE_PATH, _build_save_payload())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if _save_queued:
			_save_now()
		elif _writer != null:
			_writer.join()


## Hemen yazar (testler ve kritik anlar için).
func _save_now() -> void:
	_save_queued = false
	if _writer != null:
		_writer.join()
	var save_ok: bool = SafeSave.write_json(SAVE_PATH, _build_save_payload())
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
	return _build_save_payload().duplicate(true)


func import_cloud_payload(data: Dictionary) -> void:
	if data.is_empty():
		return
	var keep_premium: bool = premium
	_apply_save_dict(data)
	if keep_premium:
		premium = true
	_save_now()
	pass_updated.emit()


func _apply_save_dict(data: Dictionary) -> void:
	var receipts: Variant = data.get("purchase_receipts", {})
	purchase_receipts = receipts.duplicate() if receipts is Dictionary else {}
	season_id = SafeSave.as_int(data, "season_id", -1)
	xp = maxi(0, SafeSave.as_int(data, "xp", 0))
	premium = SafeSave.as_bool(data, "premium", false)
	first_seen_epoch_day = SafeSave.as_int(data, "first_seen_epoch_day", -1)
	catchup_until_epoch_day = SafeSave.as_int(data, "catchup_until_epoch_day", -1)
	claimed_free = []
	var raw_free: Variant = data.get("claimed_free", [])
	if typeof(raw_free) == TYPE_ARRAY:
		for t in raw_free:
			if typeof(t) in [TYPE_INT, TYPE_FLOAT] and not is_nan(float(t)) and not is_inf(float(t)):
				var ti: int = int(t)
				if ti >= 1 and ti <= TIER_COUNT and not claimed_free.has(ti):
					claimed_free.append(ti)
	applied_xp_txs = []
	var raw_tx: Variant = data.get("applied_xp_txs", [])
	if typeof(raw_tx) == TYPE_ARRAY:
		for v in raw_tx:
			if typeof(v) == TYPE_STRING and not applied_xp_txs.has(v):
				applied_xp_txs.append(v)
	claimed_premium = _tiers_from(data.get("claimed_premium", []))
	season_archive = {}
	var raw_arch: Variant = data.get("season_archive", {})
	if typeof(raw_arch) == TYPE_DICTIONARY:
		for k in (raw_arch as Dictionary).keys():
			var v: Variant = raw_arch[k]
			if typeof(k) == TYPE_STRING and str(k).is_valid_int() and int(k) > 0 and typeof(v) == TYPE_DICTIONARY:
				season_archive[str(k)] = v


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
