extends Node
const SafeSave := preload("res://scripts/SafeSave.gd")
## Kalıcı oyun durumu, kayıt/yükleme (user://relicgrid_save.json),
## 500 bölümlük kampanya, Günlük Mozaik, Normal/Özel Sonsuz modlar,
## Altın (coins), No Ads, Güçlendiriciler (boosters) ve Temalar yöneticisi.

signal state_updated

const SAVE_PATH: String = "user://relicgrid_save.json"
const MAX_CAMPAIGN_STAGE: int = 200

enum PlayMode {
	CAMPAIGN = 0,
	DAILY_MOSAIC = 1,
	MODE_NORMAL_ENDLESS = 2,
	MODE_SPECIAL_ENDLESS = 3
}

## Günlük ortalama kazanç ~500-600 altın (sıradan oyuncu): günde 3-4 güçlendirici alınabilir.
const BOOSTER_COSTS: Dictionary = {
	"hammer": 150,
	"rotate": 120,
	"refresh": 110,
	"bomb": 220
}

const LEAGUE_TIERS: Array = [
	{"id": "bronze", "name": "Bronz", "min_pts": 0, "accent": Color("#CD7F32"), "rival_base": 1000, "rival_span": 4200},
	{"id": "silver", "name": "Gümüş", "min_pts": 2200, "accent": Color("#C0C8D4"), "rival_base": 4200, "rival_span": 7200},
	{"id": "gold", "name": "Altın", "min_pts": 5500, "accent": Color("#F59E0B"), "rival_base": 10500, "rival_span": 11500},
	{"id": "emerald", "name": "Zümrüt", "min_pts": 11000, "accent": Color("#10B981"), "rival_base": 21000, "rival_span": 19000},
	{"id": "mystic", "name": "Mistik", "min_pts": 20000, "accent": Color("#C084FC"), "rival_base": 38500, "rival_span": 35000}
]

## TODO: Haftalık lig rakipleri şu an yerel simülasyondur — ileride sunucuya taşınacak.
## İsimler gerçek oyuncu izlenimi vermemesi için tematik tapınak muhafızı unvanlarından oluşur.
const RIVAL_NAMES: Array = [
	"Tapınak Golemi", "Zümrüt Muhafız", "Kaya Bekçisi", "Altın Sfenks", "Lapis Heykel",
	"Obsidyen Nöbetçi", "Kadim Dikilitaş", "Mistik Çekiç", "Mozaik Ruhu", "Safir Gölge",
	"Kehribar Anıt", "Yakut Sütun", "Orman Muhafızı", "Sessiz Heykel", "Ametist Kule",
	"Güneş Mührü", "Ay Tapınağı", "Rün Muhafızı", "Taş Nöbetçi"
]

## TODO: Klan verileri şu an yerel simülasyondur — ileride sunucuya taşınacak.
const PRESET_CLANS: Array = [
	{"id": "emerald_order", "name": "Zümrüt Muhafızlar", "palette": "jade", "rune": 0, "base_pts": 6400},
	{"id": "golden_sphinx", "name": "Altın Sfenksler", "palette": "amber", "rune": 1, "base_pts": 9200},
	{"id": "glacier_runes", "name": "Buzul Rünleri", "palette": "sapphire", "rune": 2, "base_pts": 5100},
	{"id": "obsidian_oath", "name": "Obsidyen Kardeşliği", "palette": "amethyst", "rune": 3, "base_pts": 11800},
	{"id": "ruby_masons", "name": "Yakut Mimarlar", "palette": "ruby", "rune": 4, "base_pts": 7800},
	{"id": "temple_council", "name": "Tapınak Konseyi", "palette": "jade", "rune": 5, "base_pts": 4300}
]

## Hafta sonu lig ödülü (altın), sıraya göre. Lig başına +%25. Hafta hiç oynanmadıysa ödül yok.
const LEAGUE_WEEK_REWARDS: Array = [
	{"max_rank": 1, "coins": 250},
	{"max_rank": 3, "coins": 180},
	{"max_rank": 5, "coins": 120},
	{"max_rank": 12, "coins": 60},
	{"max_rank": 99, "coins": 20},
]

const CLAN_CHEST_GOALS: Array = [
	{"pts": 3000, "own": 300, "coins": 60, "booster": "", "label": "3K"},
	{"pts": 8000, "own": 800, "coins": 120, "booster": "hammer", "label": "8K"},
	{"pts": 15000, "own": 1500, "coins": 220, "booster": "bomb", "label": "15K"}
]

const LOGIN_REWARDS: Array = [
	{"type": "coins", "amount": 50, "art": "icon_coin", "label": "50 Altın"},
	{"type": "coins", "amount": 80, "art": "coin_stack", "label": "80 Altın"},
	{"type": "booster", "id": "hammer", "amount": 1, "art": "icon_hammer", "label": "Çekiç x1"},
	{"type": "coins", "amount": 120, "art": "coin_stack", "label": "120 Altın"},
	{"type": "booster", "id": "rotate", "amount": 2, "art": "icon_rotate", "label": "Döndür x2"},
	{"type": "coins", "amount": 180, "art": "coin_bag", "label": "180 Altın"},
	{"type": "chest", "coins": 300, "booster": "bomb", "amount": 1, "art": "coin_chest", "label": "300 Altın + Bomba"}
]

# Çalışma zamanı oturum seçimi
var active_mode: PlayMode = PlayMode.CAMPAIGN
var selected_stage: int = 1
var campaign_page: int = 0

# Kalıcı oyuncu verileri
var unlocked_stage: int = 1
var stage_stars: Dictionary = {} # "1": 1..3
var stage_best_scores: Dictionary = {} # "1": int
var best_normal_endless: int = 0
var best_special_endless: int = 0
var endless_high_score: int = 0 # Geriye dönük uyumluluk özeti
var sound_enabled: bool = true

# Ekonomi, No Ads, Güçlendiriciler ve Temalar
var coins: int = 300
var no_ads: bool = false
## Başlangıç paketi: kurulumdan sonraki ilk STARTER_PACK_DAYS gün içinde, bir kez alınabilir.
const STARTER_PACK_DAYS: int = 3
const STARTER_PACK_COINS: int = 1500
const STARTER_PACK_BOOSTERS: int = 3
var install_day_key: String = ""
var starter_pack_bought: bool = false
var starter_last_shown_key: String = ""
var boosters: Dictionary = {
	"hammer": 2,
	"rotate": 2,
	"refresh": 2,
	"bomb": 1
}
var unlocked_themes: Array = ["emerald_temple"]
var active_theme: String = "emerald_temple"

# Günlük Mozaik verileri
const STREAK_FREEZE_COST: int = 400
const MAX_STREAK_FREEZES: int = 3
var daily_streak: int = 0
var best_daily_streak: int = 0
var streak_freezes: int = 0
var last_daily_completed_key: String = "" # "YYYY-MM-DD"
var mosaic_week_id: String = ""
var mosaic_week_days: Array[bool] = [false, false, false, false, false, false, false] # Pzt..Paz (0..6)

# Haftalık, Aylık ve Top Lig verileri
var weekly_key: String = ""
var weekly_points: int = 0
var monthly_key: String = ""
var monthly_points: int = 0
var all_time_points: int = 0
var cohort_tier_index: int = 0 # 0: Bronz .. 4: Mistik
## Biten haftanın özeti (lig sırası, terfi/düşme, ödüller). Ana menü bir kez gösterir, sonra silinir.
var week_summary: Dictionary = {}
var player_callsign: String = "Mistik Mimar"

# Klan Sistemi verileri
var clan_id: String = ""
var clan_name: String = ""
var clan_palette: String = "jade"
var clan_rune: int = 0
var clan_weekly_key: String = ""
var clan_weekly_contribution: int = 0
var clan_claimed_chests: Array = []

# 7 Günlük Giriş Ödülü verileri
var login_streak_day: int = 0 # 0..6
var last_login_reward_key: String = ""

# Sonsuz mod ilk açılış el rehberi + Ömür boyu istatistikler & Başarımlar
var first_launch_done: bool = false
var endless_tutorial_done: bool = false
var tutorial_coins_claimed: bool = false
var stat_games_played: int = 0
var stat_lines_cleared: int = 0
var stat_max_combo: int = 0
var stat_total_score: int = 0
var claimed_achievements: Array = []

## Tek seferlik ödül işlemlerinin (günlük görev, sezon kartı, reklam yolu) tekrar uygulanmasını engeller.
const MAX_APPLIED_REWARD_TXS: int = 200
var applied_reward_txs: Array = []

const ACHIEVEMENTS: Array = [
	{"id": "lines_10", "title": "10 satır temizle", "stat": "lines", "target": 10, "coins": 50},
	{"id": "lines_100", "title": "100 satır temizle", "stat": "lines", "target": 100, "coins": 150},
	{"id": "lines_500", "title": "500 satır temizle", "stat": "lines", "target": 500, "coins": 300},
	{"id": "lines_2000", "title": "2000 satır temizle", "stat": "lines", "target": 2000, "coins": 600},
	{"id": "combo_3", "title": "3x KOMBO", "stat": "combo", "target": 3, "coins": 80},
	{"id": "combo_5", "title": "5x KOMBO", "stat": "combo", "target": 5, "coins": 180},
	{"id": "combo_10", "title": "10x KOMBO", "stat": "combo", "target": 10, "coins": 320},
	{"id": "combo_25", "title": "25x KOMBO", "stat": "combo", "target": 25, "coins": 550},
	{"id": "score_1000", "title": "1.000 puan yap", "stat": "best", "target": 1000, "coins": 100},
	{"id": "score_5000", "title": "5.000 puan yap", "stat": "best", "target": 5000, "coins": 220},
	{"id": "score_15000", "title": "15.000 puan yap", "stat": "best", "target": 15000, "coins": 400},
	{"id": "score_50000", "title": "50.000 puan yap", "stat": "best", "target": 50000, "coins": 750},
	{"id": "games_10", "title": "10 oyun bitir", "stat": "games", "target": 10, "coins": 100},
	{"id": "games_50", "title": "50 oyun bitir", "stat": "games", "target": 50, "coins": 350},
	{"id": "stage_25", "title": "MACERA 25", "stat": "stage", "target": 25, "coins": 250},
	{"id": "stage_100", "title": "MACERA 100", "stat": "stage", "target": 100, "coins": 650}
]


func can_claim_daily_login() -> bool:
	# Sadece ileri giden gün sayılır (saat geri alınarak ikinci kez alınamaz)
	return get_today_key() > last_login_reward_key


func claim_daily_login() -> Dictionary:
	if not can_claim_daily_login():
		return {}
	var idx: int = posmod(login_streak_day, LOGIN_REWARDS.size())
	var rew: Dictionary = LOGIN_REWARDS[idx]
	match str(rew.get("type", "")):
		"coins":
			coins += int(rew.get("amount", 0))
		"booster":
			var bid: String = str(rew.get("id", ""))
			boosters[bid] = get_booster_count(bid) + int(rew.get("amount", 1))
		"chest":
			coins += int(rew.get("coins", 0))
			var cbid: String = str(rew.get("booster", ""))
			if cbid != "":
				boosters[cbid] = get_booster_count(cbid) + int(rew.get("amount", 1))
	last_login_reward_key = get_today_key()
	login_streak_day = (idx + 1) % LOGIN_REWARDS.size()
	save_game()
	state_updated.emit()
	return rew


func _ready() -> void:
	load_save()
	_sync_calendar_states()


func get_today_dict() -> Dictionary:
	return Time.get_date_dict_from_system()


func get_date_key(d: Dictionary) -> String:
	return "%04d-%02d-%02d" % [int(d.get("year", 2026)), int(d.get("month", 1)), int(d.get("day", 1))]


func get_today_key() -> String:
	return get_date_key(get_today_dict())


func get_today_seed() -> int:
	var d: Dictionary = get_today_dict()
	return int(d.get("year", 2026)) * 10000 + int(d.get("month", 1)) * 100 + int(d.get("day", 1))


func _date_to_epoch_day(d: Dictionary) -> int:
	var unix_val: int = int(Time.get_unix_time_from_datetime_dict({
		"year": int(d.get("year", 2026)),
		"month": int(d.get("month", 1)),
		"day": int(d.get("day", 1)),
		"hour": 12,
		"minute": 0,
		"second": 0
	}))
	return int(unix_val / 86400)


func _epoch_day_to_date_key(epoch_day: int) -> String:
	var dt: Dictionary = Time.get_date_dict_from_unix_time(epoch_day * 86400 + 43200)
	return get_date_key(dt)


func _parse_date_key(key: String) -> Dictionary:
	var parts: PackedStringArray = key.split("-")
	if parts.size() != 3:
		return {}
	return {
		"year": int(parts[0]),
		"month": int(parts[1]),
		"day": int(parts[2])
	}


func get_current_week_id() -> String:
	var d: Dictionary = get_today_dict()
	var epoch_day: int = _date_to_epoch_day(d)
	var week_index: int = int(floor(float(epoch_day + 3) / 7.0))
	return "W-%d" % week_index


## "W-<sayı>" hafta kimliklerini sayı olarak karşılaştırır. Eski/boş/tanımsız kimlik her zaman "önce" sayılır.
func is_week_after(cur: String, stored: String) -> bool:
	return _week_number(cur) > _week_number(stored)


func _week_number(key: String) -> int:
	if key.begins_with("W-") and key.substr(2).is_valid_int():
		return int(key.substr(2))
	return -1


func get_current_month_id() -> String:
	var d: Dictionary = get_today_dict()
	return "%04d-%02d" % [int(d.get("year", 2026)), int(d.get("month", 1))]


func get_today_weekday_index() -> int:
	var d: Dictionary = get_today_dict()
	var wd: int = int(d.get("weekday", 1))
	if wd == 0:
		return 6
	return clampi(wd - 1, 0, 6)


func _sync_calendar_states() -> void:
	var changed: bool = false
	var cur_week: String = get_current_week_id()

	# Hafta/ay yalnızca İLERİ giderken kapanır. Saat geri alınınca kapanış tetiklenirse haftada iki
	# terfi alınabiliyor ve klan sandıkları yeniden açılabiliyordu.
	# Kazanılmış ama açılmamış klan sandıkları hafta bitince kaybolmasın: otomatik verilir.
	# Lig kapanışından ÖNCE yapılır, çünkü klan üyeleri eski haftanın kimliğiyle hesaplanır.
	var clan_auto: Dictionary = {}
	if is_week_after(cur_week, clan_weekly_key) and is_in_clan() and clan_weekly_key == weekly_key and clan_weekly_key != "":
		clan_auto = _auto_claim_clan_chests()

	if is_week_after(cur_week, weekly_key):
		# Hafta kapanışı: rakipler haftanın sonundaki puanlarıyla karşılaştırılır (day_progress=1.0).
		# Eskiden bugünün (Pazartesi) düşük ilerlemesi kullanılıyordu: tek oyunla lig atlanıyordu.
		# 0 puanla kapatan oyuncu da sıralamaya girer, yani düşebilir.
		if weekly_key != "":
			var old_tier: int = cohort_tier_index
			var prev_rank: int = compute_player_rank_in_cohort(weekly_key, cohort_tier_index, weekly_points, 1.0)
			if prev_rank <= 5 and cohort_tier_index < LEAGUE_TIERS.size() - 1:
				cohort_tier_index += 1
			elif prev_rank >= 13 and cohort_tier_index > 0:
				cohort_tier_index -= 1
			var reward: int = league_week_reward(prev_rank, old_tier) if weekly_points > 0 else 0
			coins += reward
			week_summary = {"rank": prev_rank, "from": old_tier, "to": cohort_tier_index, "coins": reward, "points": weekly_points}
			AnalyticsManager.log_event("league_week_closed", {"rank": prev_rank, "from": old_tier, "to": cohort_tier_index, "points": weekly_points})
		weekly_key = cur_week
		weekly_points = 0
		changed = true

	var cur_month: String = get_current_month_id()
	if cur_month > monthly_key:
		monthly_key = cur_month
		monthly_points = 0
		changed = true

	if all_time_points < maxi(weekly_points, monthly_points):
		all_time_points = maxi(weekly_points, monthly_points)
		changed = true

	if is_week_after(cur_week, clan_weekly_key):
		clan_weekly_key = cur_week
		clan_weekly_contribution = 0
		clan_claimed_chests = []
		changed = true
	if not clan_auto.is_empty():
		week_summary["clan_coins"] = int(clan_auto.get("coins", 0))
		week_summary["clan_boosters"] = clan_auto.get("boosters", [])

	if is_week_after(cur_week, mosaic_week_id):
		mosaic_week_id = cur_week
		mosaic_week_days = [false, false, false, false, false, false, false]
		changed = true

	if last_daily_completed_key != "":
		var prev_dict: Dictionary = _parse_date_key(last_daily_completed_key)
		if not prev_dict.is_empty():
			var today_epoch: int = _date_to_epoch_day(get_today_dict())
			var diff_days: int = today_epoch - _date_to_epoch_day(prev_dict)
			if diff_days > 1 and daily_streak > 0:
				var missed_days: int = diff_days - 1
				if streak_freezes >= missed_days:
					streak_freezes -= missed_days
					last_daily_completed_key = _epoch_day_to_date_key(today_epoch - 1)
				else:
					streak_freezes = 0
					daily_streak = 0
				changed = true

	# Eskiden haftalık puan bir üst ligin eşiğini geçince hafta ortasında anında (birkaç lig birden)
	# terfi ediliyordu; hafta sonu sıralaması anlamsızlaşıyordu. Lig artık yalnızca hafta sonunda değişir.

	if changed:
		save_game()


func league_week_reward(rank: int, tier_idx: int) -> int:
	var base: int = 0
	for r in LEAGUE_WEEK_REWARDS:
		if rank <= int(r["max_rank"]):
			base = int(r["coins"])
			break
	return int(round(float(base) * (1.0 + 0.25 * float(clampi(tier_idx, 0, LEAGUE_TIERS.size() - 1)))))


## Ana menü için: biten haftanın özetini verir ve siler.
func pop_week_summary() -> Dictionary:
	var w: Dictionary = week_summary
	if not w.is_empty():
		week_summary = {}
		save_game()
	return w


## Hafta kapanışında: koşulu sağlanmış (klan toplamı haftanın sonundaki haliyle) ama açılmamış sandıkları verir.
func _auto_claim_clan_chests() -> Dictionary:
	var total: int = get_clan_total_weekly_points(1.0)
	var got_coins: int = 0
	var got_boosters: Array = []
	for i in range(CLAN_CHEST_GOALS.size()):
		if clan_claimed_chests.has(i):
			continue
		var goal: Dictionary = CLAN_CHEST_GOALS[i]
		if total >= int(goal["pts"]) and clan_weekly_contribution >= int(goal.get("own", 0)):
			clan_claimed_chests.append(i)
			got_coins += int(goal["coins"])
			coins += int(goal["coins"])
			var b_id: String = str(goal.get("booster", ""))
			if b_id != "":
				boosters[b_id] = get_booster_count(b_id) + 1
				got_boosters.append(b_id)
	if got_coins == 0:
		return {}
	return {"coins": got_coins, "boosters": got_boosters}


func _tier_for_points(pts: int) -> int:
	var best: int = 0
	for i in range(LEAGUE_TIERS.size()):
		if pts >= int(LEAGUE_TIERS[i]["min_pts"]):
			best = i
	return best


func is_daily_completed_today() -> bool:
	return last_daily_completed_key == get_today_key()


func get_total_stars() -> int:
	var total: int = 0
	for k in stage_stars.keys():
		total += int(stage_stars[k])
	return total


func get_stage_stars(stage: int) -> int:
	return int(stage_stars.get(str(stage), 0))


func get_stage_best_score(stage: int) -> int:
	return int(stage_best_scores.get(str(stage), 0))


# --- EKONOMİ, NO ADS, GÜÇLENDİRİCİ VE TEMA API ---

## apply_bonus=false: satın alınan altına Reklam Yolu bonusu eklenmez (ne aldıysa o).
## Bonus dahil gerçekten eklenen altın miktarını döndürür.
func add_coins(amount: int, should_save: bool = true, apply_bonus: bool = true) -> int:
	if amount <= 0:
		return 0
	# Reklam Yolu'ndan açılan kalıcı altın bonusu (oyun içi kazançlar)
	var bonus_pct: int = AdManager.get_coin_bonus_pct() if (apply_bonus and AdManager != null) else 0
	if bonus_pct > 0:
		amount = int(round(float(amount) * (1.0 + float(bonus_pct) / 100.0)))
	coins += amount
	if should_save:
		save_game()
		state_updated.emit()
	return amount


## Gerçek mağaza IAP entegrasyonuna hazır No Ads satın alma fonksiyonu.
func purchase_no_ads() -> bool:
	if no_ads:
		return false
	no_ads = true
	save_game()
	state_updated.emit()
	return true


func get_booster_count(booster_id: String) -> int:
	return maxi(0, int(boosters.get(booster_id, 0)))


func buy_booster(booster_id: String) -> bool:
	if not BOOSTER_COSTS.has(booster_id):
		return false
	var cost: int = int(BOOSTER_COSTS[booster_id])
	if coins < cost:
		return false
	coins -= cost
	boosters[booster_id] = get_booster_count(booster_id) + 1
	save_game()
	state_updated.emit()
	return true


func consume_booster(booster_id: String) -> bool:
	var cur: int = get_booster_count(booster_id)
	if cur <= 0:
		return false
	boosters[booster_id] = cur - 1
	save_game()
	state_updated.emit()
	DailyQuests.report("booster", 1)
	return true


func grant_lowest_booster(cap: int = 3) -> String:
	var candidates: Array[String] = ["hammer", "rotate", "refresh"]
	var best_id: String = ""
	var min_val: int = cap
	for bid in candidates:
		var c: int = get_booster_count(bid)
		if c < min_val:
			min_val = c
			best_id = bid
	if best_id == "":
		return ""
	boosters[best_id] = mini(cap, get_booster_count(best_id) + 1)
	save_game()
	state_updated.emit()
	return best_id


func buy_streak_freeze() -> bool:
	if streak_freezes >= MAX_STREAK_FREEZES or coins < STREAK_FREEZE_COST:
		return false
	coins -= STREAK_FREEZE_COST
	streak_freezes += 1
	AnalyticsManager.log_event("streak_freeze_bought", {"owned": streak_freezes})
	save_game()
	state_updated.emit()
	return true


func is_theme_unlocked(theme_id: String) -> bool:
	# Ücretsiz temalar (pastel) herkese açık
	if ThemeManager.FREE_THEME_IDS.has(theme_id):
		return true
	return unlocked_themes.has(theme_id)


func unlock_and_equip_theme(theme_id: String, cost: int) -> bool:
	if is_theme_unlocked(theme_id):
		active_theme = theme_id
		save_game()
		state_updated.emit()
		return true
	if coins < cost:
		return false
	coins -= cost
	unlocked_themes.append(theme_id)
	active_theme = theme_id
	save_game()
	state_updated.emit()
	return true


## Tek seferlik ödül işlemi daha önce uygulanmış mı?
func has_applied_reward(tx_id: String) -> bool:
	return tx_id != "" and applied_reward_txs.has(tx_id)


## Ödülü ve benzersiz işlem kimliğini (tx_id) AYNI kayıtta birlikte uygular.
## Aynı tx_id ikinci kez gelirse hiçbir şey vermez ve false döndürür.
## reward: {"coins": int, "coins_apply_bonus": bool, "booster": String, "booster_amount": int, "theme": String}
func apply_reward_once(tx_id: String, reward: Dictionary, save_immediately: bool = true) -> bool:
	if tx_id == "" or applied_reward_txs.has(tx_id):
		return false
	var coin_amt: int = int(reward.get("coins", 0))
	if coin_amt > 0:
		var apply_bonus: bool = bool(reward.get("coins_apply_bonus", true))
		add_coins(coin_amt, false, apply_bonus)
	var bid: String = str(reward.get("booster", ""))
	var bamt: int = int(reward.get("booster_amount", 1))
	if bid != "" and bamt > 0:
		boosters[bid] = get_booster_count(bid) + bamt
	var tid: String = str(reward.get("theme", ""))
	if tid != "" and not is_theme_unlocked(tid):
		unlocked_themes.append(tid)
	applied_reward_txs.append(tx_id)
	while applied_reward_txs.size() > MAX_APPLIED_REWARD_TXS:
		applied_reward_txs.pop_front()
	if save_immediately:
		save_game_now()
	else:
		save_game()
	state_updated.emit()
	return true


# --- OYUN SONU KAYITLARI ---

func record_campaign_victory(stage: int, score: int, stars: int, already_paid_coins: int = 0, already_paid_lp: int = 0) -> Dictionary:
	_sync_calendar_states()
	var key: String = str(stage)
	var prev_stars: int = int(stage_stars.get(key, 0))
	var prev_best: int = int(stage_best_scores.get(key, 0))
	stage_stars[key] = maxi(prev_stars, clampi(stars, 1, 3))
	stage_best_scores[key] = maxi(prev_best, score)
	if stage >= unlocked_stage and stage < MAX_CAMPAIGN_STAGE:
		unlocked_stage = stage + 1

	# İlk geçiş tam ödül; tekrar oynamada sadece kazanılan YENİ yıldızlar altın verir,
	# lig puanı da %20'ye düşer (eskiden 1. bölümü tekrar tekrar oynayarak altın/lig kasılıyordu).
	# Canlanma öncesi başarısız denemede ödenen altın/LP varsa toplam haktan düşülür.
	var first_clear: bool = prev_stars <= 0
	var new_stars: int = maxi(0, clampi(stars, 1, 3) - prev_stars)
	var base_coin_gain: int = (25 + stars * 15) if first_clear else new_stars * 15
	var full_coin_gain: int = base_coin_gain
	if full_coin_gain > 0 and AdManager != null:
		var bonus_pct: int = AdManager.get_coin_bonus_pct()
		if bonus_pct > 0:
			full_coin_gain = int(round(float(full_coin_gain) * (1.0 + float(bonus_pct) / 100.0)))
	var coin_gain: int = maxi(0, full_coin_gain - maxi(0, already_paid_coins))
	if coin_gain > 0:
		coin_gain = add_coins(coin_gain, false, false)
	var league_full: int = maxi(40, int(round(float(score) * 0.25)) + stars * 35)
	var league_target: int = league_full if (first_clear or new_stars > 0) else maxi(5, int(round(float(league_full) * 0.2)))
	var league_gain: int = maxi(0, league_target - maxi(0, already_paid_lp))
	add_weekly_points(league_gain, false)
	AnalyticsManager.log_event("campaign_stage_result", {"stage": stage, "won": true, "stars": stars, "score": score})
	save_game()
	state_updated.emit()
	return {
		"league_gain": league_gain,
		"coin_gain": coin_gain,
		"first_clear": first_clear,
		"improved": new_stars > 0,
		"new_best": score > prev_best,
		"stars_earned": clampi(stars, 1, 3)
	}


## already_paid_*: canlanma öncesi başarısız denemede ödenen altın/LP (Macera'daki gibi toplam haktan düşülür).
func record_daily_victory(score: int, already_paid_coins: int = 0, already_paid_lp: int = 0) -> Dictionary:
	_sync_calendar_states()
	var today_key: String = get_today_key()
	var already_done: bool = (last_daily_completed_key >= today_key)

	if not already_done:
		if last_daily_completed_key != "":
			var prev_dict: Dictionary = _parse_date_key(last_daily_completed_key)
			var diff_days: int = _date_to_epoch_day(get_today_dict()) - _date_to_epoch_day(prev_dict)
			if diff_days == 1:
				daily_streak += 1
			else:
				daily_streak = 1
		else:
			daily_streak = 1
		last_daily_completed_key = today_key
		best_daily_streak = maxi(best_daily_streak, daily_streak)

	var wd_idx: int = get_today_weekday_index()
	if wd_idx >= 0 and wd_idx < mosaic_week_days.size():
		mosaic_week_days[wd_idx] = true

	var coin_gain: int = 0
	var league_gain: int = 0
	if not already_done:
		var full_coin_gain: int = 80
		if AdManager != null:
			var bonus_pct: int = AdManager.get_coin_bonus_pct()
			if bonus_pct > 0:
				full_coin_gain = int(round(float(full_coin_gain) * (1.0 + float(bonus_pct) / 100.0)))
		coin_gain = maxi(0, full_coin_gain - maxi(0, already_paid_coins))
		if coin_gain > 0:
			coin_gain = add_coins(coin_gain, false, false)
		var league_full: int = maxi(80, int(round(float(score) * 0.35)) + 150)
		league_gain = maxi(0, league_full - maxi(0, already_paid_lp))
		add_weekly_points(league_gain, false)
		AnalyticsManager.log_event("economy_flow", {"source": "daily", "coins": coin_gain, "lp": league_gain})
	save_game()
	state_updated.emit()
	return {
		"league_gain": league_gain,
		"coin_gain": coin_gain,
		"streak": daily_streak,
		"first_clear_today": not already_done,
		"weekday_index": wd_idx
	}


static func _endless_total_coins(score: int) -> int:
	var s: int = maxi(0, score)
	var lin_s: float = minf(float(s), 3000.0)
	var tail_s: float = maxf(0.0, float(s) - 3000.0)
	var raw_coins: int = int(floor(lin_s / 50.0 + sqrt(tail_s / 15.0)))
	return clampi(raw_coins, 10, 180)


static func _endless_total_lp(score: int, is_special: bool) -> int:
	var s: int = maxi(0, score)
	var lin_s: float = minf(float(s), 3000.0)
	var tail_s: float = maxf(0.0, float(s) - 3000.0)
	var lp_mult: float = 0.12 if is_special else 0.10
	var raw_lp: int = int(round(lin_s * lp_mult + sqrt(tail_s * (7.5 if is_special else 5.5))))
	return clampi(raw_lp, 15, 700)


## already_rewarded_score: Revive sonrası ikinci Game Over'da, ilk seferde ödülü
## verilmiş skor. Toplam hak(toplam_skor) - toplam_hak(daha_önce_ödenen_skor) ile hesaplanır;
## böylece canlanma azalan getirili eğriyi baştan başlatmaz ve tavanlar oyunun toplamına uygulanır.
func record_endless_run(score: int, is_special: bool = false, already_rewarded_score: int = 0) -> Dictionary:
	_sync_calendar_states()
	var is_record: bool = false
	if is_special:
		is_record = score > best_special_endless
		if is_record:
			best_special_endless = score
	else:
		is_record = score > best_normal_endless
		if is_record:
			best_normal_endless = score

	endless_high_score = maxi(best_normal_endless, best_special_endless)
	var prev_coins: int = _endless_total_coins(already_rewarded_score) if already_rewarded_score > 0 else 0
	var prev_lp: int = _endless_total_lp(already_rewarded_score, is_special) if already_rewarded_score > 0 else 0
	var coin_gain: int = maxi(0, _endless_total_coins(score) - prev_coins)
	var league_gain: int = maxi(0, _endless_total_lp(score, is_special) - prev_lp)
	coin_gain = add_coins(coin_gain, false)
	add_weekly_points(league_gain, false)
	AnalyticsManager.log_event("economy_flow", {"source": "endless", "coins": coin_gain, "lp": league_gain})
	save_game()
	state_updated.emit()
	return {
		"league_gain": league_gain,
		"coin_gain": coin_gain,
		"new_best": is_record
	}


static func _failed_attempt_total_coins(score: int) -> int:
	return clampi(int(floor(float(maxi(0, score)) / 60.0)), 5, 60)


static func _failed_attempt_total_lp(score: int) -> int:
	return clampi(int(round(float(maxi(0, score)) * 0.10)), 10, 220)


func record_failed_attempt_points(score: int, already_rewarded_score: int = 0) -> Dictionary:
	_sync_calendar_states()
	if score <= already_rewarded_score and already_rewarded_score > 0:
		return {"league_gain": 0, "coin_gain": 0}
	var prev_coins: int = _failed_attempt_total_coins(already_rewarded_score) if already_rewarded_score > 0 else 0
	var prev_lp: int = _failed_attempt_total_lp(already_rewarded_score) if already_rewarded_score > 0 else 0
	var coin_gain: int = maxi(0, _failed_attempt_total_coins(score) - prev_coins)
	var league_gain: int = maxi(0, _failed_attempt_total_lp(score) - prev_lp)
	coin_gain = add_coins(coin_gain, false)
	add_weekly_points(league_gain, false)
	AnalyticsManager.log_event("economy_flow", {"source": "failed_attempt", "coins": coin_gain, "lp": league_gain})
	save_game()
	state_updated.emit()
	return {"league_gain": league_gain, "coin_gain": coin_gain}


func add_weekly_points(amount: int, should_save: bool = true) -> void:
	if amount <= 0:
		return
	weekly_points += amount
	monthly_points += amount
	all_time_points += amount
	if is_in_clan():
		clan_weekly_contribution += amount
	if should_save:
		save_game()
		state_updated.emit()


func get_current_league_info() -> Dictionary:
	return LEAGUE_TIERS[clampi(cohort_tier_index, 0, LEAGUE_TIERS.size() - 1)]


func get_cohort_standings(tier_idx: int = -1) -> Array[Dictionary]:
	_sync_calendar_states()
	var use_tier: int = cohort_tier_index if tier_idx < 0 else clampi(tier_idx, 0, LEAGUE_TIERS.size() - 1)
	var entries: Array[Dictionary] = _generate_simulated_rivals(weekly_key, use_tier)

	if use_tier == cohort_tier_index:
		entries.append({
			"member_id": "local_player",
			"name": player_callsign + " (Sen)",
			"points": weekly_points,
			"is_player": true,
			"badge_seed": 777
		})
	else:
		var extra_rng := RandomNumberGenerator.new()
		extra_rng.seed = int(abs(weekly_key.hash()) + use_tier * 9137 + 99)
		var tier_cfg: Dictionary = LEAGUE_TIERS[use_tier]
		var extra_prog: float = _current_week_progress()
		var extra_raw: float = float(int(tier_cfg["rival_base"]) + extra_rng.randi_range(80, int(tier_cfg["rival_span"]))) * extra_prog
		entries.append({
			"member_id": "rival_extra",
			"name": "Tapınak Muhafızı",
			"points": maxi(50, int(round(extra_raw))),
			"is_player": false,
			"is_simulated": true,
			"badge_seed": 512
		})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) == int(b["points"]):
			return bool(a["is_player"]) and not bool(b["is_player"])
		return int(a["points"]) > int(b["points"])
	)

	for i in range(entries.size()):
		entries[i]["rank"] = i + 1
		entries[i]["zone"] = "promote" if (i + 1) <= 5 else ("demote" if (i + 1) >= 13 and use_tier > 0 else "safe")

	return entries


func compute_player_rank_in_cohort(week_id: String, tier_idx: int, pts: int, progress_override: float = -1.0) -> int:
	var rivals: Array[Dictionary] = _generate_simulated_rivals(week_id, tier_idx, progress_override)
	var rank: int = 1
	for r in rivals:
		if int(r["points"]) > pts:
			rank += 1
	return rank


func _current_week_progress() -> float:
	var t_now: Dictionary = Time.get_time_dict_from_system()
	var hour_frac: float = clampf((float(int(t_now.get("hour", 12))) + float(int(t_now.get("minute", 0))) / 60.0) / 24.0, 0.0, 1.0)
	return clampf((float(get_today_weekday_index()) + maxf(0.35, hour_frac)) / 7.0, 0.08, 1.0)


## TODO: İleride sunucuya taşınacak — şimdilik haftalık deterministik simülasyon rakipleri üretir.
func _generate_simulated_rivals(week_id: String, tier_idx: int, progress_override: float = -1.0) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(week_id.hash())) + (tier_idx + 1) * 7919
	var tier_cfg: Dictionary = LEAGUE_TIERS[clampi(tier_idx, 0, LEAGUE_TIERS.size() - 1)]
	var base_pts: int = int(tier_cfg["rival_base"])
	var span_pts: int = int(tier_cfg["rival_span"])
	var day_progress: float = _current_week_progress()
	if progress_override > 0.0:
		day_progress = clampf(progress_override, 0.08, 1.0)

	var pool: Array = RIVAL_NAMES.duplicate()
	var results: Array[Dictionary] = []
	for i in range(14):
		var pick_idx: int = rng.randi_range(0, pool.size() - 1)
		var r_name: String = str(pool[pick_idx])
		pool.remove_at(pick_idx)

		var skill_factor: float = pow(float(i + 1) / 14.0, 1.35)
		# Her rakip hafta boyunca kendi temposunda (erken başlayan / hafta sonu hızlanan) puan toplar
		var pace_exp: float = rng.randf_range(0.75, 1.25)
		var rival_progress: float = pow(day_progress, pace_exp)
		var raw_pts: float = (float(base_pts) + float(span_pts) * skill_factor) * rival_progress
		var jitter: int = int(round(float(rng.randi_range(-65, 95)) * day_progress))
		var final_pts: int = maxi(50, int(round(raw_pts)) + jitter)

		results.append({
			"member_id": "sim_%d_%d" % [tier_idx, i],
			"name": r_name,
			"points": final_pts,
			"is_player": false,
			"is_simulated": true,
			"badge_seed": rng.randi_range(1, 999)
		})
	return results


func get_week_remaining_label() -> String:
	var wd: int = get_today_weekday_index()
	var days_left: int = maxi(0, 6 - wd)
	var t: Dictionary = Time.get_time_dict_from_system()
	var hours_left: int = maxi(0, 23 - int(t.get("hour", 12)))
	if days_left > 0:
		return "%dG %dS" % [days_left, hours_left]
	return "%dS" % maxi(1, hours_left)


func get_month_remaining_label() -> String:
	var d: Dictionary = get_today_dict()
	var day_num: int = clampi(int(d.get("day", 1)), 1, 31)
	var days_left: int = maxi(1, 31 - day_num)
	return "%dG" % days_left


## TODO: Aylık lig sıralaması şu an yerel simülasyondur — ileride sunucuya taşınacak.
func get_monthly_standings() -> Array[Dictionary]:
	_sync_calendar_states()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(monthly_key.hash())) + 44123
	var d: Dictionary = get_today_dict()
	var month_progress: float = clampf(float(int(d.get("day", 1))) / 30.0, 0.12, 1.0)
	var pool: Array = RIVAL_NAMES.duplicate()
	var entries: Array[Dictionary] = []
	for i in range(14):
		var pick_idx: int = rng.randi_range(0, pool.size() - 1)
		var r_name: String = str(pool[pick_idx])
		pool.remove_at(pick_idx)
		var factor: float = pow(float(i + 1) / 14.0, 1.4)
		var pts: int = maxi(120, int(round((1200.0 + 18500.0 * factor) * month_progress)) + rng.randi_range(-180, 240))
		entries.append({
			"member_id": "month_sim_%d" % i,
			"name": r_name,
			"points": pts,
			"is_player": false,
			"is_simulated": true,
			"badge_seed": rng.randi_range(1, 999)
		})
	entries.append({
		"member_id": "local_player",
		"name": player_callsign + " (Sen)",
		"points": monthly_points,
		"is_player": true,
		"badge_seed": 777
	})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) == int(b["points"]):
			return bool(a["is_player"]) and not bool(b["is_player"])
		return int(a["points"]) > int(b["points"])
	)
	for i in range(entries.size()):
		entries[i]["rank"] = i + 1
		entries[i]["zone"] = "promote" if (i + 1) <= 5 else "safe"
	return entries


## TODO: Top Lig (Tüm Zamanlar) şu an yerel simülasyondur — ileride sunucuya taşınacak.
func get_top_league_standings() -> Array[Dictionary]:
	_sync_calendar_states()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261128
	var pool: Array = RIVAL_NAMES.duplicate()
	var entries: Array[Dictionary] = []
	for i in range(mini(19, pool.size())):
		var pick_idx: int = rng.randi_range(0, pool.size() - 1)
		var r_name: String = str(pool[pick_idx])
		pool.remove_at(pick_idx)
		var factor: float = pow(float(i + 1) / 19.0, 1.55)
		var pts: int = int(round(3500.0 + 92000.0 * factor)) + rng.randi_range(-400, 500)
		entries.append({
			"member_id": "top_sim_%d" % i,
			"name": r_name,
			"points": maxi(500, pts),
			"is_player": false,
			"is_simulated": true,
			"badge_seed": rng.randi_range(1, 999)
		})
	entries.append({
		"member_id": "local_player",
		"name": player_callsign + " (Sen)",
		"points": all_time_points,
		"is_player": true,
		"badge_seed": 777
	})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) == int(b["points"]):
			return bool(a["is_player"]) and not bool(b["is_player"])
		return int(a["points"]) > int(b["points"])
	)
	for i in range(entries.size()):
		entries[i]["rank"] = i + 1
		entries[i]["zone"] = "promote" if (i + 1) <= 3 else "safe"
	return entries


# --- KLAN SİSTEMİ API ---
## TODO: Klan verileri ve üye puanları şu an yerel simülasyondur — ileride sunucuya taşınacak.

func is_in_clan() -> bool:
	return clan_id != "" and clan_name != ""


func create_clan(new_name: String, pal: String = "jade", rune: int = 0) -> bool:
	var clean: String = new_name.strip_edges()
	if clean.length() < 2:
		return false
	if clean.length() > 22:
		clean = clean.substr(0, 22)
	_sync_calendar_states()
	clan_id = "custom"
	clan_name = clean
	clan_palette = pal
	clan_rune = posmod(rune, 6)
	clan_weekly_key = get_current_week_id()
	clan_weekly_contribution = maxi(clan_weekly_contribution, weekly_points)
	save_game()
	state_updated.emit()
	return true


func join_preset_clan(cid: String) -> bool:
	for c in PRESET_CLANS:
		if str(c["id"]) == cid:
			_sync_calendar_states()
			clan_id = cid
			clan_name = str(c["name"])
			clan_palette = str(c["palette"])
			clan_rune = int(c["rune"])
			clan_weekly_key = get_current_week_id()
			clan_weekly_contribution = maxi(clan_weekly_contribution, weekly_points)
			save_game()
			state_updated.emit()
			return true
	return false


func leave_clan() -> void:
	clan_id = ""
	clan_name = ""
	clan_weekly_contribution = 0
	save_game()
	state_updated.emit()


func get_clan_members(progress_override: float = -1.0) -> Array[Dictionary]:
	if not is_in_clan():
		return []
	if progress_override < 0.0:
		_sync_calendar_states()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs((clan_id + "_" + weekly_key).hash())) + 8821
	var day_progress: float = clampf((float(get_today_weekday_index()) + 0.7) / 7.0, 0.18, 1.0)
	if progress_override >= 0.0:
		day_progress = clampf(progress_override, 0.18, 1.0)
	var base_scale: float = 1.0
	for c in PRESET_CLANS:
		if str(c["id"]) == clan_id:
			base_scale = float(c["base_pts"]) / 7000.0
			break
	var pool: Array = RIVAL_NAMES.duplicate()
	var members: Array[Dictionary] = []
	var bot_count: int = 9 if clan_id != "custom" else 5
	for i in range(bot_count):
		var pick: int = rng.randi_range(0, pool.size() - 1)
		var m_name: String = str(pool[pick])
		pool.remove_at(pick)
		var pts: int = maxi(80, int(round(float(rng.randi_range(280, 1450)) * base_scale * day_progress)))
		members.append({
			"name": m_name,
			"points": pts,
			"is_player": false,
			"is_simulated": true,
			"badge_seed": rng.randi_range(1, 999)
		})
	members.append({
		"name": player_callsign + " (Sen)",
		"points": clan_weekly_contribution,
		"is_player": true,
		"badge_seed": 777
	})
	members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) == int(b["points"]):
			return bool(a["is_player"]) and not bool(b["is_player"])
		return int(a["points"]) > int(b["points"])
	)
	for i in range(members.size()):
		members[i]["rank"] = i + 1
	return members


func get_clan_total_weekly_points(progress_override: float = -1.0) -> int:
	var total: int = 0
	for m in get_clan_members(progress_override):
		total += int(m["points"])
	return total


func is_clan_chest_claimed(tier_idx: int) -> bool:
	return clan_claimed_chests.has(tier_idx)


## Sandık için hem klan toplamı hem de oyuncunun kendi haftalık katkısı ("own") gerekir;
## yoksa hiç oynamayan oyuncu da sandıkları açabiliyordu.
func can_claim_clan_chest(tier_idx: int) -> bool:
	if not is_in_clan() or tier_idx < 0 or tier_idx >= CLAN_CHEST_GOALS.size():
		return false
	if is_clan_chest_claimed(tier_idx):
		return false
	var goal: Dictionary = CLAN_CHEST_GOALS[tier_idx]
	return get_clan_total_weekly_points() >= int(goal["pts"]) and clan_weekly_contribution >= int(goal.get("own", 0))


func claim_clan_chest(tier_idx: int) -> Dictionary:
	if not is_in_clan() or tier_idx < 0 or tier_idx >= CLAN_CHEST_GOALS.size():
		return {}
	if is_clan_chest_claimed(tier_idx):
		return {}
	var goal: Dictionary = CLAN_CHEST_GOALS[tier_idx]
	if not can_claim_clan_chest(tier_idx):
		return {}
	clan_claimed_chests.append(tier_idx)
	var coin_amt: int = int(goal["coins"])
	coins += coin_amt
	var b_id: String = str(goal.get("booster", ""))
	if b_id != "":
		boosters[b_id] = get_booster_count(b_id) + 1
	save_game()
	state_updated.emit()
	return {"coins": coin_amt, "booster": b_id}


func get_top_clans_leaderboard() -> Array[Dictionary]:
	_sync_calendar_states()
	var day_progress: float = clampf((float(get_today_weekday_index()) + 0.7) / 7.0, 0.20, 1.0)
	var list: Array[Dictionary] = []
	for c in PRESET_CLANS:
		var cid: String = str(c["id"])
		var is_mine: bool = (cid == clan_id)
		var pts: int = get_clan_total_weekly_points() if is_mine else int(round(float(c["base_pts"]) * day_progress))
		list.append({
			"id": cid,
			"name": str(c["name"]),
			"palette": str(c["palette"]),
			"rune": int(c["rune"]),
			"points": pts,
			"members": 10 if is_mine else 9,
			"is_mine": is_mine
		})
	if clan_id == "custom":
		list.append({
			"id": "custom",
			"name": clan_name,
			"palette": clan_palette,
			"rune": clan_rune,
			"points": get_clan_total_weekly_points(),
			"members": 6,
			"is_mine": true
		})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["points"]) > int(b["points"])
	)
	for i in range(list.size()):
		list[i]["rank"] = i + 1
	return list


## Kayıt birleştirme: aynı karede gelen kayıt istekleri tek yazmaya iner (eskiden satır temizleyen
## bir hamlede 3-4 ayrı güvenli kayıt yapılıyordu ve takılma yaratıyordu). Bekleyen kayıt
## uygulama arka plana atılınca / kapanınca / ağaçtan çıkarken hemen yazılır.
const SAVE_RETRY_SEC: float = 2.0
var _save_queued: bool = false


func save_game() -> void:
	if _save_queued:
		return
	_save_queued = true
	_flush_queued_save.call_deferred()


func _flush_queued_save() -> void:
	if _save_queued:
		save_game_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if _save_queued:
			save_game_now()


func _save_now() -> void:
	save_game_now()


## Hemen yazar (testler ve kritik anlar için).
func save_game_now() -> void:
	_save_queued = false
	var payload: Dictionary = {
		"version": 2,
		"unlocked_stage": unlocked_stage,
		"stage_stars": stage_stars,
		"stage_best_scores": stage_best_scores,
		"best_normal_endless": best_normal_endless,
		"best_special_endless": best_special_endless,
		"endless_high_score": maxi(best_normal_endless, best_special_endless),
		"coins": coins,
		"no_ads": no_ads,
		"install_day_key": install_day_key,
		"starter_pack_bought": starter_pack_bought,
		"starter_last_shown_key": starter_last_shown_key,
		"boosters": boosters,
		"unlocked_themes": unlocked_themes,
		"active_theme": active_theme,
		"sound_enabled": sound_enabled,
		"daily_streak": daily_streak,
		"best_daily_streak": best_daily_streak,
		"streak_freezes": streak_freezes,
		"last_daily_completed_key": last_daily_completed_key,
		"mosaic_week_id": mosaic_week_id,
		"mosaic_week_days": mosaic_week_days,
		"weekly_key": weekly_key,
		"weekly_points": weekly_points,
		"monthly_key": monthly_key,
		"monthly_points": monthly_points,
		"all_time_points": all_time_points,
		"cohort_tier_index": cohort_tier_index,
		"week_summary": week_summary,
		"player_callsign": player_callsign,
		"clan_id": clan_id,
		"clan_name": clan_name,
		"clan_palette": clan_palette,
		"clan_rune": clan_rune,
		"clan_weekly_key": clan_weekly_key,
		"clan_weekly_contribution": clan_weekly_contribution,
		"clan_claimed_chests": clan_claimed_chests,
		"login_streak_day": login_streak_day,
		"last_login_reward_key": last_login_reward_key,
		"first_launch_done": first_launch_done,
		"endless_tutorial_done": endless_tutorial_done,
		"tutorial_coins_claimed": tutorial_coins_claimed,
		"stat_games_played": stat_games_played,
		"stat_lines_cleared": stat_lines_cleared,
		"stat_max_combo": stat_max_combo,
		"stat_total_score": stat_total_score,
		"claimed_achievements": claimed_achievements,
		"applied_reward_txs": applied_reward_txs
	}
	var save_ok: bool = SafeSave.write_json(SAVE_PATH, payload)
	last_save_ok = save_ok
	if not save_ok:
		_on_save_failed()


func load_save() -> void:
	var parsed: Variant = SafeSave.read_json(SAVE_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed

	unlocked_stage = clampi(SafeSave.as_int(data, "unlocked_stage", 1), 1, MAX_CAMPAIGN_STAGE)
	var legacy_endless: int = maxi(0, SafeSave.as_int(data, "endless_high_score", 0))
	best_normal_endless = maxi(0, SafeSave.as_int(data, "best_normal_endless", legacy_endless))
	best_special_endless = maxi(0, SafeSave.as_int(data, "best_special_endless", 0))
	endless_high_score = maxi(best_normal_endless, best_special_endless)

	coins = maxi(0, SafeSave.as_int(data, "coins", 300))
	no_ads = SafeSave.as_bool(data, "no_ads", false)
	install_day_key = SafeSave.as_str(data, "install_day_key", "")
	starter_pack_bought = SafeSave.as_bool(data, "starter_pack_bought", false)
	starter_last_shown_key = SafeSave.as_str(data, "starter_last_shown_key", "")

	var default_boosters: Dictionary = {"hammer": 2, "rotate": 2, "refresh": 2, "bomb": 1}
	var raw_boosters: Variant = data.get("boosters", {})
	if typeof(raw_boosters) == TYPE_DICTIONARY:
		var bd: Dictionary = raw_boosters
		boosters = {
			"hammer": maxi(0, SafeSave.as_int(bd, "hammer", 2)),
			"rotate": maxi(0, SafeSave.as_int(bd, "rotate", 2)),
			"refresh": maxi(0, SafeSave.as_int(bd, "refresh", 2)),
			"bomb": maxi(0, SafeSave.as_int(bd, "bomb", 1))
		}
	else:
		boosters = default_boosters.duplicate()

	unlocked_themes = ["emerald_temple"]
	var raw_themes: Variant = data.get("unlocked_themes", ["emerald_temple"])
	if typeof(raw_themes) == TYPE_ARRAY:
		for t in raw_themes:
			if typeof(t) == TYPE_STRING:
				var ts: String = str(t)
				if ts != "" and not unlocked_themes.has(ts):
					unlocked_themes.append(ts)

	var saved_theme: String = SafeSave.as_str(data, "active_theme", "emerald_temple")
	active_theme = saved_theme if (unlocked_themes.has(saved_theme) or ThemeManager.FREE_THEME_IDS.has(saved_theme)) else "emerald_temple"

	sound_enabled = SafeSave.as_bool(data, "sound_enabled", true)
	daily_streak = maxi(0, SafeSave.as_int(data, "daily_streak", 0))
	best_daily_streak = maxi(daily_streak, SafeSave.as_int(data, "best_daily_streak", 0))
	streak_freezes = clampi(SafeSave.as_int(data, "streak_freezes", 0), 0, MAX_STREAK_FREEZES)
	last_daily_completed_key = SafeSave.as_str(data, "last_daily_completed_key", "")
	mosaic_week_id = SafeSave.as_str(data, "mosaic_week_id", "")
	weekly_key = SafeSave.as_str(data, "weekly_key", "")
	weekly_points = maxi(0, SafeSave.as_int(data, "weekly_points", 0))
	monthly_key = SafeSave.as_str(data, "monthly_key", "")
	monthly_points = maxi(0, SafeSave.as_int(data, "monthly_points", 0))
	all_time_points = maxi(maxi(weekly_points, monthly_points), SafeSave.as_int(data, "all_time_points", 0))
	cohort_tier_index = clampi(SafeSave.as_int(data, "cohort_tier_index", 0), 0, LEAGUE_TIERS.size() - 1)
	var ws: Variant = data.get("week_summary", {})
	week_summary = ws if ws is Dictionary else {}
	player_callsign = SafeSave.as_str(data, "player_callsign", "Mistik Mimar")
	clan_id = SafeSave.as_str(data, "clan_id", "")
	clan_name = SafeSave.as_str(data, "clan_name", "")
	clan_palette = SafeSave.as_str(data, "clan_palette", "jade")
	clan_rune = posmod(SafeSave.as_int(data, "clan_rune", 0), 6)
	clan_weekly_key = SafeSave.as_str(data, "clan_weekly_key", "")
	clan_weekly_contribution = maxi(0, SafeSave.as_int(data, "clan_weekly_contribution", 0))
	clan_claimed_chests.clear()
	var raw_chests: Variant = data.get("clan_claimed_chests", [])
	if typeof(raw_chests) == TYPE_ARRAY:
		for ci in raw_chests:
			if typeof(ci) in [TYPE_INT, TYPE_FLOAT] and not is_nan(float(ci)) and not is_inf(float(ci)):
				clan_claimed_chests.append(int(ci))
	login_streak_day = posmod(SafeSave.as_int(data, "login_streak_day", 0), LOGIN_REWARDS.size())
	last_login_reward_key = SafeSave.as_str(data, "last_login_reward_key", "")
	stat_games_played = maxi(0, SafeSave.as_int(data, "stat_games_played", 0))
	var has_prior_progress: bool = (unlocked_stage > 1 or best_normal_endless > 0 or best_special_endless > 0 or stat_games_played > 0)
	first_launch_done = SafeSave.as_bool(data, "first_launch_done", has_prior_progress)
	endless_tutorial_done = SafeSave.as_bool(data, "endless_tutorial_done", false)
	stat_lines_cleared = maxi(0, SafeSave.as_int(data, "stat_lines_cleared", 0))
	stat_max_combo = maxi(0, SafeSave.as_int(data, "stat_max_combo", 0))
	stat_total_score = maxi(0, SafeSave.as_int(data, "stat_total_score", 0))
	claimed_achievements.clear()
	var raw_ach: Variant = data.get("claimed_achievements", [])
	if typeof(raw_ach) == TYPE_ARRAY:
		for aid in raw_ach:
			if typeof(aid) == TYPE_STRING:
				var s: String = str(aid)
				if s != "" and not claimed_achievements.has(s):
					claimed_achievements.append(s)
	applied_reward_txs.clear()
	var raw_txs: Variant = data.get("applied_reward_txs", [])
	if typeof(raw_txs) == TYPE_ARRAY:
		for tx in raw_txs:
			if typeof(tx) == TYPE_STRING:
				var ts_tx: String = str(tx)
				if ts_tx != "" and not applied_reward_txs.has(ts_tx):
					applied_reward_txs.append(ts_tx)
		while applied_reward_txs.size() > MAX_APPLIED_REWARD_TXS:
			applied_reward_txs.pop_front()

	stage_stars.clear()
	var raw_stars: Variant = data.get("stage_stars", {})
	if typeof(raw_stars) == TYPE_DICTIONARY:
		var sd: Dictionary = raw_stars
		for k in sd.keys():
			stage_stars[str(k)] = clampi(SafeSave.as_int(sd, str(k), 0), 0, 3)
	tutorial_coins_claimed = SafeSave.as_bool(data, "tutorial_coins_claimed", unlocked_stage > 1 or int(stage_stars.get("1", 0)) > 0)

	stage_best_scores.clear()
	var raw_scores: Variant = data.get("stage_best_scores", {})
	if typeof(raw_scores) == TYPE_DICTIONARY:
		var scd: Dictionary = raw_scores
		for k in scd.keys():
			stage_best_scores[str(k)] = maxi(0, SafeSave.as_int(scd, str(k), 0))

	var raw_days: Variant = data.get("mosaic_week_days", [])
	if typeof(raw_days) == TYPE_ARRAY and raw_days.size() == 7:
		mosaic_week_days = [
			bool(raw_days[0]) if typeof(raw_days[0]) == TYPE_BOOL else false,
			bool(raw_days[1]) if typeof(raw_days[1]) == TYPE_BOOL else false,
			bool(raw_days[2]) if typeof(raw_days[2]) == TYPE_BOOL else false,
			bool(raw_days[3]) if typeof(raw_days[3]) == TYPE_BOOL else false,
			bool(raw_days[4]) if typeof(raw_days[4]) == TYPE_BOOL else false,
			bool(raw_days[5]) if typeof(raw_days[5]) == TYPE_BOOL else false,
			bool(raw_days[6]) if typeof(raw_days[6]) == TYPE_BOOL else false
		]


# --- ÖMÜR BOYU İSTATİSTİKLER & BAŞARIMLAR ---

func record_line_clear_stat(lines: int, combo: int) -> void:
	var changed: bool = false
	if lines > 0:
		stat_lines_cleared += lines
		changed = true
	if combo > stat_max_combo:
		stat_max_combo = combo
		changed = true
	if changed:
		save_game()


func record_game_finished_stat(final_score: int, is_revive_continuation: bool = false, prev_score: int = 0) -> void:
	if not is_revive_continuation:
		stat_games_played += 1
		stat_total_score += maxi(0, final_score)
	else:
		stat_total_score += maxi(0, final_score - maxi(0, prev_score))
	save_game()
	state_updated.emit()


func get_achievement_progress(ach: Dictionary) -> int:
	match str(ach.get("stat", "")):
		"lines": return stat_lines_cleared
		"combo": return stat_max_combo
		"best": return maxi(best_normal_endless, best_special_endless)
		"games": return stat_games_played
		"stage": return unlocked_stage
		_: return 0


func is_achievement_claimed(ach_id: String) -> bool:
	return claimed_achievements.has(ach_id)


func can_claim_achievement(ach: Dictionary) -> bool:
	var aid: String = str(ach.get("id", ""))
	if aid == "" or is_achievement_claimed(aid):
		return false
	return get_achievement_progress(ach) >= int(ach.get("target", 1))


func claim_achievement(ach_id: String) -> int:
	for ach in ACHIEVEMENTS:
		if str(ach["id"]) == ach_id:
			if not can_claim_achievement(ach):
				return 0
			claimed_achievements.append(ach_id)
			var reward: int = int(ach["coins"])
			coins += reward
			save_game()
			state_updated.emit()
			return reward
	return 0


func get_unclaimed_achievement_count() -> int:
	var count: int = 0
	for ach in ACHIEVEMENTS:
		if can_claim_achievement(ach):
			count += 1
	return count


# --- BAŞLANGIÇ PAKETİ ---

func _ensure_install_day() -> void:
	if install_day_key == "":
		install_day_key = get_today_key()
		save_game()


## Kalan gün (0 = süresi doldu).
func starter_pack_days_left() -> int:
	_ensure_install_day()
	var start: int = _date_to_epoch_day(_parse_date_key(install_day_key))
	var now: int = _date_to_epoch_day(get_today_dict())
	return maxi(0, STARTER_PACK_DAYS - (now - start))


func is_starter_pack_available() -> bool:
	return not starter_pack_bought and starter_pack_days_left() > 0


## Ana menüde kendiliğinden gösterilsin mi? Günde en fazla bir kez, ilk 2 oyundan sonra.
func should_auto_show_starter_pack() -> bool:
	return is_starter_pack_available() and stat_games_played >= 2 and starter_last_shown_key != get_today_key()


func mark_starter_pack_shown() -> void:
	starter_last_shown_key = get_today_key()
	save_game()


## Satın alma onaylanınca çağrılır. Bir kez verilir (geri yüklemede tekrar vermez).
func grant_starter_pack() -> bool:
	if starter_pack_bought:
		return false
	starter_pack_bought = true
	coins += STARTER_PACK_COINS
	for bid in ["hammer", "rotate", "refresh", "bomb"]:
		boosters[bid] = get_booster_count(bid) + STARTER_PACK_BOOSTERS
	save_game()
	state_updated.emit()
	return true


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
		save_game_now()
