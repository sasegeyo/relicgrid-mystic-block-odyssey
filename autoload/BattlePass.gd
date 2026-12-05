extends Node
const SafeSave := preload("res://scripts/SafeSave.gd")
## Sezonluk Battle Pass: 28 günlük sezonlar, 50 kademe, Ücretsiz + Premium ödül yolu.
## Her 5 kademede bir büyük ödül (kilometre taşı). Kademe ödülleri Sezon ekranından toplanır.
## Kayıt: user://battle_pass.json (sezon değişince ilerleme sıfırlanır).

signal pass_updated

const SAVE_PATH: String = "user://battle_pass.json"
const SEASON_LENGTH_DAYS: int = 28
const SEASON_EPOCH_DAY: int = 20780 # 2026-11-23 -> Sezon 1 başlangıcı
const TIER_COUNT: int = 50
# Kademe başına 650 XP: 28 günlük sezon dengeli bir tempoda tamamlanır.
const XP_PER_TIER: int = 650
const MILESTONE_EVERY: int = 5

## Kilometre taşı ödülleri (her 5 kademede bir). Tipler: "coins" (amount), "booster" (id, amount), "theme" (id)
const FREE_MILESTONES: Dictionary = {
	5: {"type": "booster", "id": "hammer", "amount": 1},
	10: {"type": "booster", "id": "refresh", "amount": 1},
	15: {"type": "booster", "id": "rotate", "amount": 1},
	20: {"type": "booster", "id": "bomb", "amount": 1},
	25: {"type": "coins", "amount": 400},
	30: {"type": "booster", "id": "hammer", "amount": 2},
	35: {"type": "booster", "id": "refresh", "amount": 2},
	40: {"type": "booster", "id": "bomb", "amount": 2},
	45: {"type": "booster", "id": "rotate", "amount": 2},
	50: {"type": "coins", "amount": 1000}
}
const PREMIUM_MILESTONES: Dictionary = {
	5: {"type": "booster", "id": "bomb", "amount": 2},
	10: {"type": "booster", "id": "hammer", "amount": 3},
	15: {"type": "theme", "id": "obsidian_gold"},
	20: {"type": "booster", "id": "rotate", "amount": 3},
	25: {"type": "coins", "amount": 1000},
	30: {"type": "booster", "id": "bomb", "amount": 3},
	35: {"type": "booster", "id": "refresh", "amount": 3},
	40: {"type": "booster", "id": "hammer", "amount": 4},
	45: {"type": "coins", "amount": 1500},
	50: {"type": "theme", "id": "glacier_rune"}
}

var season_id: int = -1
var xp: int = 0
var premium: bool = false
var claimed_free: Array = []
var claimed_premium: Array = []
## Görev gibi dış kaynaklardan gelen XP'nin işlem kimlikleri (aynı XP iki kez verilmesin, kaybolmasın).
var applied_xp_txs: Array = []
const MAX_APPLIED_XP_TXS: int = 200


func _ready() -> void:
	_load()
	_sync_season()


# --- SEZON ---

func get_current_season_id() -> int:
	var unix_now: int = int(Time.get_unix_time_from_system())
	var day_index: int = int(unix_now / 86400)
	return maxi(1, int((day_index - SEASON_EPOCH_DAY) / SEASON_LENGTH_DAYS) + 1)


func get_days_left() -> int:
	var unix_now: int = int(Time.get_unix_time_from_system())
	var day_index: int = int(unix_now / 86400)
	var elapsed: int = maxi(0, day_index - SEASON_EPOCH_DAY)
	return SEASON_LENGTH_DAYS - (elapsed % SEASON_LENGTH_DAYS)


func _sync_season() -> void:
	var cur: int = get_current_season_id()
	# Sadece yeni sezona GEÇERKEN sıfırla. Saat geri alınınca (season_id > cur) parası ödenmiş
	# premium ve kazanılan XP silinmesin.
	if season_id >= cur:
		return
	# Önceki sezondan kazanılıp alınmamış ödüller varsa kaybolmasın, otomatik dağıt
	# DİKKAT: claim_all() burada çağrılmaz; o da _sync_season() çağırır ve sonsuz döngü olur
	# (sezon değişince oyun çöküyordu). Sezon numarasına dokunmayan iç fonksiyon kullanılır.
	if season_id > 0 and xp > 0:
		_claim_all_no_sync()
	season_id = cur
	xp = 0
	premium = false
	claimed_free = []
	claimed_premium = []
	_save()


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
	var total_xp: int = _total_game_xp(total_score, won, stars, first_daily)
	var prev_xp: int = _total_game_xp(already_rewarded_score, false, 0, false) if already_rewarded_score > 0 else 0
	var gained: int = maxi(0, total_xp - prev_xp)
	if gained <= 0:
		return 0
	var before_tier: int = get_tier()
	xp = mini(xp + gained, TIER_COUNT * XP_PER_TIER)
	_save()
	pass_updated.emit()
	if get_tier() > before_tier:
		AudioManager.play_new_best()
		_log_tier_reached(before_tier)
	return gained


## Tek seferlik XP: aynı tx_id ikinci kez gelirse hiçbir şey vermez. Hemen diske yazar.
## Altın (GameState.apply_reward_once) ve XP ayrı dosyalarda olduğundan her biri kendi
## kimliğiyle korunur: arada uygulama kapanırsa tekrar almada eksik olan tamamlanır.
func add_bonus_xp_once(tx_id: String, amount: int) -> bool:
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
		return {"type": "coins", "amount": 60 + tier * 5}

	if FREE_MILESTONES.has(tier):
		return FREE_MILESTONES[tier]
	return {"type": "coins", "amount": 20 + tier * 2}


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
			return {"theme": str(reward.get("id", ""))}
	return {}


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


func _grant(reward: Dictionary) -> void:
	match str(reward.get("type", "")):
		"coins":
			GameState.add_coins(int(reward.get("amount", 0)), true)
		"booster":
			var bid: String = str(reward.get("id", ""))
			GameState.boosters[bid] = GameState.get_booster_count(bid) + int(reward.get("amount", 1))
			GameState.save_game()
			GameState.state_updated.emit()
		"theme":
			var tid: String = str(reward.get("id", ""))
			if not GameState.is_theme_unlocked(tid):
				GameState.unlocked_themes.append(tid)
				GameState.save_game()
				GameState.state_updated.emit()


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
	var save_ok: bool = SafeSave.write_json(SAVE_PATH, {
		"season_id": season_id,
		"xp": xp,
		"premium": premium,
		"claimed_free": claimed_free,
		"claimed_premium": claimed_premium,
		"applied_xp_txs": applied_xp_txs
	})
	last_save_ok = save_ok
	if not save_ok:
		_on_save_failed()


func _load() -> void:
	var parsed: Variant = SafeSave.read_json(SAVE_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	season_id = SafeSave.as_int(data, "season_id", -1)
	xp = maxi(0, SafeSave.as_int(data, "xp", 0))
	premium = SafeSave.as_bool(data, "premium", false)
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
	claimed_premium = []
	var raw_prem: Variant = data.get("claimed_premium", [])
	if typeof(raw_prem) == TYPE_ARRAY:
		for t in raw_prem:
			if typeof(t) in [TYPE_INT, TYPE_FLOAT] and not is_nan(float(t)) and not is_inf(float(t)):
				var ti: int = int(t)
				if ti >= 1 and ti <= TIER_COUNT and not claimed_premium.has(ti):
					claimed_premium.append(ti)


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
