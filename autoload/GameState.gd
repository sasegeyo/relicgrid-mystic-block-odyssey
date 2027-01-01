extends Node
const SafeSave := preload("res://scripts/SafeSave.gd")
## Kalıcı oyun durumu, kayıt/yükleme (user://relicgrid_save.json),
## 200 bölümlük kampanya, Günlük Mozaik, Normal/Özel Sonsuz modlar,
## Altın (coins), No Ads, Güçlendiriciler (boosters) ve Temalar yöneticisi.

signal state_updated

const SavePaths := preload("res://scripts/SavePaths.gd")
var SAVE_PATH: String = SavePaths.p("user://relicgrid_save.json")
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
	{"max_rank": 1, "coins": 50},
	{"max_rank": 3, "coins": 35},
	{"max_rank": 5, "coins": 20},
	{"max_rank": 12, "coins": 10},
	{"max_rank": 99, "coins": 5},
]

const CLAN_CREATE_MIN_RECORD := 100_000
const CLAN_CREATE_MIN_COINS := 3_000

const CLAN_CHEST_GOALS: Array = [
	{"pts": 3000, "own": 300, "coins": 10, "booster": "", "label": "3K"},
	{"pts": 8000, "own": 800, "coins": 25, "booster": "hammer", "label": "8K"},
	{"pts": 15000, "own": 1500, "coins": 45, "booster": "bomb", "label": "15K"}
]

const LOGIN_REWARDS: Array = [
	{"type": "coins", "amount": 5, "art": "icon_coin", "label": "5 Altın"},
	{"type": "coins", "amount": 10, "art": "coin_stack", "label": "10 Altın"},
	{"type": "booster", "id": "hammer", "amount": 1, "art": "icon_hammer", "label": "Çekiç x1"},
	{"type": "coins", "amount": 15, "art": "coin_stack", "label": "15 Altın"},
	{"type": "booster", "id": "rotate", "amount": 1, "art": "icon_rotate", "label": "Döndür x1"},
	{"type": "coins", "amount": 20, "art": "coin_bag", "label": "20 Altın"},
	{"type": "chest", "coins": 40, "booster": "bomb", "amount": 1, "art": "coin_chest", "label": "40 Altın + Bomba"}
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

# Ekonomi, No Ads, Güçlendiriciler ve Temalar (RAM gölge kasa + üst sınır korumalı)
const MAX_COINS: int = 999999
const MAX_SINGLE_COIN_GRANT: int = 25000
const MAX_BOOSTER_COUNT: int = 999
var _coins_salt: int = 0x5A3C91F2
var _coins_raw: int = 50
var _coins_vault: int = 50 ^ 0x5A3C91F2
var _coins_chk: int = (50 * 31 + 17) ^ (0x5A3C91F2 >> 3)
var memory_tamper_detected: bool = false
var last_seen_unix: int = 0

var coins: int:
	get:
		var expected_from_vault: int = _coins_vault ^ _coins_salt
		var expected_chk: int = (_coins_raw * 31 + 17) ^ (_coins_salt >> 3)
		if _coins_raw != expected_from_vault or _coins_chk != expected_chk:
			memory_tamper_detected = true
			push_warning("GameState: RAM altın bütünlüğü bozuldu (anti-tamper tetiklendi)!")
			if _coins_chk == ((expected_from_vault * 31 + 17) ^ (_coins_salt >> 3)):
				_coins_raw = clampi(expected_from_vault, 0, MAX_COINS)
			else:
				_coins_raw = 0
				_coins_vault = _coins_raw ^ _coins_salt
				_coins_chk = (_coins_raw * 31 + 17) ^ (_coins_salt >> 3)
		return _coins_raw
	set(v):
		var clamped: int = clampi(v, 0, MAX_COINS)
		_coins_raw = clamped
		_coins_vault = clamped ^ _coins_salt
		_coins_chk = (clamped * 31 + 17) ^ (_coins_salt >> 3)


func _rekey_coin_vault() -> void:
	var cur: int = coins
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_coins_salt = int(rng.randi()) | 0x10203040
	coins = cur
var no_ads: bool = false
## VIP (tek seferlik satın alma): reklamsız + Reklam Yolu'nun bütün ödülleri hemen açık + günde 1 VIP Çarkı.
var vip: bool = false
var vip_wheel_day: String = ""
## Günlük Çark (herkese açık, günde 1 kez, VIP Çarkı'ndan çok daha düşük ödüllü).
var daily_wheel_day: String = ""
## Bedava kaynaklardan (giriş, çark, görev, sezon kartı, Reklam Yolu, klan) gelen güçlendiriciler için
## tür başına elde tutma tavanı. Tavandayken gelen her güçlendirici yerine FREE_BOOSTER_OVERFLOW_COINS altın verilir.
## Satın alınan güçlendiriciler (altınla ya da paketle) tavana takılmaz.
const FREE_BOOSTER_CAP: int = 5
const FREE_BOOSTER_OVERFLOW_COINS: int = 5
## Başlangıç paketi: kurulumdan sonraki ilk STARTER_PACK_DAYS gün içinde, bir kez alınabilir.
const STARTER_PACK_DAYS: int = 3
const STARTER_PACK_COINS: int = 1500
const STARTER_PACK_BOOSTERS: int = 3
var install_day_key: String = ""
var purchase_receipts: Dictionary = {}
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
var unlocked_skins: Array = ["faceted"]
var active_skin: String = "faceted"

# Günlük Mozaik verileri
const STREAK_FREEZE_COST: int = 400
const MAX_STREAK_FREEZES: int = 3
var daily_streak: int = 0
var best_daily_streak: int = 0
var streak_freezes: int = 0
var last_daily_completed_key: String = "" # "YYYY-MM-DD"
var mosaic_week_id: String = ""
var mosaic_week_days: Array[bool] = [false, false, false, false, false, false, false] # Pzt..Paz (0..6)

const LEAGUE_PROMOTION_BP_XP: int = 150
const MYSTIC_TITLE_ID: String = "Mistik Usta"

# Haftalık, Aylık ve Top Lig verileri
var weekly_key: String = ""
var weekly_points: int = 0
var monthly_key: String = ""
var monthly_points: int = 0
var all_time_points: int = 0
var cohort_tier_index: int = 0 # 0: Bronz .. 4: Mistik
## Terfi sonrası 1 haftalık düşme koruması (yalnızca bu hafta kimliğinde geçerli, art arda kazanılmaz).
var cohort_demotion_shield_week: String = ""
## Cuma–Pazar ilk kez başlayan oyuncunun deneme haftası kimliği (o hafta düşme yok).
var cohort_trial_week: String = ""
## Mistik lige ilk kez ulaşınca açılan kalıcı unvan ("Mistik Usta").
var player_title: String = ""
## Testler için hafta günü geçersiz kılma (-1 = sistem saati, 0=Pzt .. 6=Paz).
var _test_weekday_override: int = -1
## Biten haftanın özeti (lig sırası, terfi/düşme, ödüller). Ana menü bir kez gösterir, sonra silinir.
var week_summary: Dictionary = {}
var player_callsign: String = "Mistik Mimar"
const NAME_CHANGE_COOLDOWN_DAYS: int = 30
var player_name_last_changed_day: String = ""
var taken_callsigns: Array = []

# Arkadaşlık Sistemi (yerel kalıcı liste; benzersiz #kod ile eşleşme)
const MAX_FRIENDS: int = 30
var friends: Array = []  # [{"name": String, "code": String, "added_day": String}]

# VIP Özel Paylaşım Bayrağı (VIP'ye dahil, 7 günde 1 değiştirilebilir, haftalık temalı vitrin)
const VIP_BANNER_CHANGE_DAYS: int = 7
var active_vip_banner: String = "default"
var vip_banner_last_changed_day: String = ""

const VIP_BANNERS: Dictionary = {
	"default": {"name": "KLASİK SANCAK", "theme": "Standart", "bg1": Color("#1E293B"), "bg2": Color("#0F172A"), "accent": Color("#F59E0B"), "emblem": "star"},
	"emerald_crest": {"name": "ZÜMRÜT SANCAK", "theme": "Zümrüt Tapınak", "bg1": Color("#064E3B"), "bg2": Color("#022C22"), "accent": Color("#34D399"), "emblem": "diamond"},
	"obsidian_crown": {"name": "OBSIDYEN TAÇ", "theme": "Obsidyen Altın", "bg1": Color("#1C1917"), "bg2": Color("#0C0A09"), "accent": Color("#FACC15"), "emblem": "crown"},
	"glacier_pennant": {"name": "BUZUL FLAMASI", "theme": "Buzul Rünü", "bg1": Color("#0C4A6E"), "bg2": Color("#082F49"), "accent": Color("#38BDF8"), "emblem": "crystal"},
	"ruby_flame": {"name": "YAKUT ALEV", "theme": "Yakut Saray", "bg1": Color("#7F1D1D"), "bg2": Color("#450A0A"), "accent": Color("#FB7185"), "emblem": "flame"},
	"amethyst_star": {"name": "AMETİST YILDIZ", "theme": "Göksel Ametist", "bg1": Color("#4C1D95"), "bg2": Color("#2E1065"), "accent": Color("#C084FC"), "emblem": "star"},
	"golden_sphinx": {"name": "ALTIN SFENKS", "theme": "Kehribar Çöl", "bg1": Color("#78350F"), "bg2": Color("#451A03"), "accent": Color("#FDE047"), "emblem": "sun"},
	"cappadocia_dawn": {"name": "KAPADOKYA ŞAFAĞI", "theme": "Gün Doğumu", "bg1": Color("#9A3412"), "bg2": Color("#431407"), "accent": Color("#FDBA74"), "emblem": "sun"},
	"night_lantern": {"name": "GECE FENERİ", "theme": "Gece Çarşısı", "bg1": Color("#1E1B4B"), "bg2": Color("#0F172A"), "accent": Color("#FBBF24"), "emblem": "diamond"}
}

const VIP_BANNER_POOL: Array = [
	"emerald_crest", "obsidian_crown", "glacier_pennant", "ruby_flame",
	"amethyst_star", "golden_sphinx", "cappadocia_dawn", "night_lantern"
]

const RESERVED_NAME_WORDS: Array = [
	"admin", "administrator", "moderator", "mod", "yonetici", "staff", "support",
	"destek", "gm", "gamemaster", "developer", "dev", "gelistirici", "relicgrid",
	"official", "resmi", "system", "sistem", "owner", "sahip", "kurucu", "yetkili"
]

const PROFANITY_WORDS: Array = [
	"amk", "aq", "orospu", "sik", "siktir", "pic", "piç", "yarrak", "yarak",
	"got", "göt", "ibne", "kahpe", "pezevenk", "oc", "oç", "mal", "aptal",
	"gerizekali", "salak", "fuck", "shit", "bitch", "asshole", "cunt", "dick",
	"slut", "whore", "nigger", "faggot", "retard", "nazi", "hitler"
]

# Klan Sistemi verileri
var clan_id: String = ""
var clan_name: String = ""
var clan_palette: String = "jade"
const CLAN_LOGO_NAMES := ["Kristal", "Kanat", "Şimşek", "Zirve", "Hilal", "Kutup Yıldızı", "Bozkurt", "Anka", "Hükümdar"]
const FREE_CLAN_LOGOS := 6
const CLAN_LOGO_PRICE := 500
var owned_clan_logos: Array[int] = []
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
const MAX_APPLIED_REWARD_TXS: int = 1000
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


## Sistem saati daha önce kaydedilmiş en yüksek zamandan >1 saat geriye alındıysa true döner.
## Saat geri-ileri hilesiyle günlük giriş / VIP çarkı / günlük çark sömürüsünü engeller.
func is_clock_rolled_back() -> bool:
	if last_seen_unix <= 0:
		return false
	return int(Time.get_unix_time_from_system()) < (last_seen_unix - 3600)


func can_claim_daily_login() -> bool:
	if is_clock_rolled_back():
		return false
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
			add_free_booster(bid, int(rew.get("amount", 1)))
		"chest":
			coins += int(rew.get("coins", 0))
			var cbid: String = str(rew.get("booster", ""))
			if cbid != "":
				add_free_booster(cbid, int(rew.get("amount", 1)))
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
	if _test_weekday_override >= 0:
		return clampi(_test_weekday_override, 0, 6)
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
		# 0 puanla kapatan oyuncu da sıralamaya girer, yani düşebilir (koruma veya deneme haftası yoksa).
		if weekly_key == "":
			# İlk kez haftaya giren oyuncu: Cuma-Pazar (4..6) ise deneme haftası sayılır.
			if get_today_weekday_index() >= 4:
				cohort_trial_week = cur_week
		else:
			var closed_week: String = weekly_key
			var old_tier: int = cohort_tier_index
			var prev_rank: int = compute_player_rank_in_cohort(closed_week, cohort_tier_index, weekly_points, 1.0)
			var was_shielded: bool = (cohort_demotion_shield_week != "" and cohort_demotion_shield_week == closed_week)
			var was_trial: bool = (cohort_trial_week != "" and cohort_trial_week == closed_week)
			var shield_saved: bool = false
			var shield_granted: bool = false
			var bp_xp_granted: int = 0
			var title_unlocked: String = ""
			if prev_rank <= 5 and cohort_tier_index < LEAGUE_TIERS.size() - 1:
				cohort_tier_index += 1
				# Düşme koruması: yeni terfi eden oyuncu terfi ettiği ilk hafta düşmez, art arda kazanılamaz.
				if not was_shielded:
					cohort_demotion_shield_week = cur_week
					shield_granted = true
				else:
					cohort_demotion_shield_week = ""
				if BattlePass.add_bonus_xp_once("league:" + closed_week, LEAGUE_PROMOTION_BP_XP):
					bp_xp_granted = LEAGUE_PROMOTION_BP_XP
				if cohort_tier_index >= LEAGUE_TIERS.size() - 1 and player_title == "":
					player_title = MYSTIC_TITLE_ID
					title_unlocked = MYSTIC_TITLE_ID
			elif prev_rank >= 13 and cohort_tier_index > 0:
				if was_shielded:
					shield_saved = true
				elif not was_trial:
					cohort_tier_index -= 1
				cohort_demotion_shield_week = ""
			else:
				cohort_demotion_shield_week = ""
			if was_trial:
				cohort_trial_week = ""
			var reward: int = league_week_reward(prev_rank, old_tier) if weekly_points > 0 else 0
			coins += reward
			week_summary = {
				"rank": prev_rank,
				"from": old_tier,
				"to": cohort_tier_index,
				"coins": reward,
				"points": weekly_points,
				"shield_granted": shield_granted,
				"shield_saved": shield_saved,
				"trial_week": was_trial,
				"bp_xp": bp_xp_granted,
				"title_unlocked": title_unlocked
			}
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


func has_demotion_shield() -> bool:
	return cohort_demotion_shield_week != "" and cohort_demotion_shield_week == get_current_week_id()


func is_in_trial_week() -> bool:
	return cohort_trial_week != "" and cohort_trial_week == get_current_week_id()


func is_player_in_promotion_zone() -> bool:
	if weekly_points <= 0 or cohort_tier_index >= LEAGUE_TIERS.size() - 1:
		return false
	for e in get_cohort_standings():
		if bool(e.get("is_player", false)):
			return int(e.get("rank", 99)) <= 5
	return false


func get_league_badge_info() -> Dictionary:
	if not week_summary.is_empty():
		return {"count": 1, "text": ""}
	if is_player_in_promotion_zone():
		return {"count": 0, "text": "!"}
	return {"count": 0, "text": ""}


func get_claimable_clan_chest_count() -> int:
	if not is_in_clan():
		return 0
	var count: int = 0
	for i in range(CLAN_CHEST_GOALS.size()):
		if can_claim_clan_chest(i):
			count += 1
	return count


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
				add_free_booster(b_id, 1)
				got_boosters.append(b_id)
	if got_coins == 0:
		return {}
	return {"coins": got_coins, "boosters": got_boosters}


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
	var safe_amt: int = mini(amount, MAX_SINGLE_COIN_GRANT)
	# Reklam Yolu'ndan açılan kalıcı altın bonusu (oyun içi kazançlar)
	var bonus_pct: int = AdManager.get_coin_bonus_pct() if (apply_bonus and AdManager != null) else 0
	if bonus_pct > 0:
		safe_amt = int(round(float(safe_amt) * (1.0 + float(bonus_pct) / 100.0)))
	coins = mini(MAX_COINS, coins + safe_amt)
	if should_save:
		save_game()
		state_updated.emit()
	return safe_amt


## Gerçek mağaza IAP entegrasyonuna hazır No Ads satın alma fonksiyonu.
## VIP satın alındı: reklamsız da açılır, Reklam Yolu'nun bütün ödülleri verilir.
## Geri yüklemede tekrar çağrılabilir; Reklam Yolu ödülleri işlem kimliğiyle bir kez verilir.
func purchase_vip() -> bool:
	var was_vip: bool = vip
	vip = true
	no_ads = true
	save_game_now()
	AdManager.grant_vip_road()
	state_updated.emit()
	return not was_vip


func is_vip_wheel_available() -> bool:
	if is_clock_rolled_back():
		return false
	# Sadece ileri giden gün sayılır: saat geri alınarak ikinci kez çevrilmez.
	# Saat bir kez ileri alınıp geri getirildiyse ücretli VIP çarkı o tarihe kadar kilitli kalmasın:
	# kayıtlı gün yarından da ileriyse bugüne çekilir (en kötü ihtimalle bir gün kaybedilir).
	if vip_wheel_day > tomorrow_key():
		vip_wheel_day = get_today_key()
	return vip and get_today_key() > vip_wheel_day


## Yarının gün anahtarı (yerel saat).
func tomorrow_key() -> String:
	var t: int = int(Time.get_unix_time_from_datetime_dict(get_today_dict())) + 86400
	return get_date_key(Time.get_date_dict_from_unix_time(t))


## VIP çarkı çevrilmeye başlarken çağrılır: aynı gün ikinci kez çevrilmez (sonuç AdManager'da saklanır).
func mark_vip_wheel_used() -> void:
	vip_wheel_day = get_today_key()
	save_game_now()


func is_daily_wheel_available() -> bool:
	if is_clock_rolled_back():
		return false
	if daily_wheel_day > tomorrow_key():
		daily_wheel_day = get_today_key()
	return get_today_key() > daily_wheel_day


func mark_daily_wheel_used() -> void:
	daily_wheel_day = get_today_key()
	save_game_now()


# --- OYUNCU ADI KURALLARI (AYDA 1, BENZERSİZ, HAKARET/YETKİLİ FİLTRESİ) ---

static func _normalize_name_key(raw: String) -> String:
	var s: String = raw.strip_edges().to_lower()
	var rep: Dictionary = {
		"ç": "c", "ğ": "g", "ı": "i", "İ": "i", "ö": "o", "ş": "s", "ü": "u",
		"0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s"
	}
	var out: String = ""
	for i in range(s.length()):
		var ch: String = s.substr(i, 1)
		if rep.has(ch):
			out += str(rep[ch])
		elif (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out


func get_player_tag() -> String:
	var src: String = str(AnalyticsManager.player_uuid) if AnalyticsManager != null and AnalyticsManager.player_uuid != "" else "RG0001"
	var h: int = absi(hash(src)) % 9000 + 1000
	return "#%04d" % h


func get_display_callsign() -> String:
	var base: String = ThemeManager.localize(player_callsign) if player_callsign == "Mistik Mimar" else player_callsign
	return "%s%s" % [base, get_player_tag()]


func _days_between_keys(older_key: String, newer_key: String) -> int:
	if older_key == "" or newer_key == "":
		return 9999
	var u1: int = int(Time.get_unix_time_from_datetime_string(older_key + "T00:00:00"))
	var u2: int = int(Time.get_unix_time_from_datetime_string(newer_key + "T00:00:00"))
	return int(floor(float(u2 - u1) / 86400.0))


func days_until_name_change() -> int:
	if player_name_last_changed_day == "":
		return 0
	var today: String = get_today_key()
	if player_name_last_changed_day > tomorrow_key():
		player_name_last_changed_day = today
	var elapsed: int = _days_between_keys(player_name_last_changed_day, today)
	return maxi(0, NAME_CHANGE_COOLDOWN_DAYS - elapsed)


func can_change_player_name() -> bool:
	return days_until_name_change() <= 0


func is_callsign_taken(candidate: String) -> bool:
	var key: String = _normalize_name_key(candidate)
	if key == "":
		return true
	if key == _normalize_name_key(player_callsign):
		return false
	for bn in RIVAL_NAMES:
		if _normalize_name_key(str(bn)) == key:
			return true
	for f in friends:
		if typeof(f) == TYPE_DICTIONARY and _normalize_name_key(str((f as Dictionary).get("name", ""))) == key:
			return true
	for tk in taken_callsigns:
		if _normalize_name_key(str(tk)) == key:
			return true
	return false


func validate_and_set_callsign(raw_name: String) -> Dictionary:
	var clean: String = raw_name.strip_edges()
	if clean.length() < 3 or clean.length() > 16:
		return {"ok": false, "error": "İsim 3–16 karakter olmalı."}
	if clean == player_callsign:
		return {"ok": false, "error": "Zaten bu ismi kullanıyorsun."}
	var left: int = days_until_name_change()
	if left > 0:
		return {"ok": false, "error": "İsmini %d gün sonra değiştirebilirsin.", "days_left": left}
	var norm: String = _normalize_name_key(clean)
	if norm.length() < 3:
		return {"ok": false, "error": "İsim en az 3 harf veya rakam içermeli."}
	for rw in RESERVED_NAME_WORDS:
		if norm.find(str(rw)) != -1:
			return {"ok": false, "error": "Yetkili veya sistem isimleri kullanılamaz."}
	for pw in PROFANITY_WORDS:
		if norm.find(str(pw)) != -1:
			return {"ok": false, "error": "Uygunsuz veya hakaret içeren isim kullanılamaz."}
	if is_callsign_taken(clean):
		return {"ok": false, "error": "Bu isim başka bir oyuncu tarafından kullanılıyor."}
	if player_callsign != "Mistik Mimar" and not taken_callsigns.has(player_callsign):
		taken_callsigns.append(player_callsign)
	player_callsign = clean
	player_name_last_changed_day = get_today_key()
	save_game_now()
	state_updated.emit()
	return {"ok": true, "error": ""}


# --- ARKADAŞLIK SİSTEMİ ---

func add_friend(raw_input: String) -> Dictionary:
	var clean: String = raw_input.strip_edges()
	if clean.length() < 3:
		return {"ok": false, "error": "Geçerli bir isim veya kod gir."}
	if friends.size() >= MAX_FRIENDS:
		return {"ok": false, "error": "Arkadaş listesi dolu."}
	var my_tag: String = get_player_tag()
	var fname: String = clean
	var fcode: String = ""
	var hash_pos: int = clean.find("#")
	if hash_pos >= 0:
		fname = clean.substr(0, hash_pos).strip_edges()
		fcode = "#" + clean.substr(hash_pos + 1).strip_edges().left(4)
		if fname == "":
			fname = "Oyuncu"
	else:
		var h: int = absi(hash(_normalize_name_key(clean))) % 9000 + 1000
		fcode = "#%04d" % h
	if fcode == my_tag or _normalize_name_key(fname) == _normalize_name_key(player_callsign):
		return {"ok": false, "error": "Kendini arkadaş olarak ekleyemezsin."}
	for f in friends:
		if typeof(f) == TYPE_DICTIONARY and str((f as Dictionary).get("code", "")) == fcode:
			return {"ok": false, "error": "Bu oyuncu zaten arkadaş listende."}
	friends.append({"name": fname.left(16), "code": fcode, "added_day": get_today_key()})
	save_game()
	state_updated.emit()
	return {"ok": true, "error": ""}


func remove_friend(code: String) -> void:
	for i in range(friends.size() - 1, -1, -1):
		if typeof(friends[i]) == TYPE_DICTIONARY and str((friends[i] as Dictionary).get("code", "")) == code:
			friends.remove_at(i)
	save_game()
	state_updated.emit()


# --- VIP HAFTALIK PAYLAŞIM BAYRAĞI (VIP'YE DAHİL, 7 GÜNDE 1 DEĞİŞTİRME) ---

func get_vip_banner_data(banner_id: String = "") -> Dictionary:
	var bid: String = active_vip_banner if banner_id == "" else banner_id
	return VIP_BANNERS.get(bid, VIP_BANNERS["default"])


func get_weekly_vip_banners() -> Array:
	var wk: String = get_current_week_id()
	var seed_idx: int = absi(hash("vip_banners:" + wk)) % VIP_BANNER_POOL.size()
	var out: Array = []
	for i in range(3):
		out.append(str(VIP_BANNER_POOL[(seed_idx + i * 3) % VIP_BANNER_POOL.size()]))
	return out


func days_until_vip_banner_change() -> int:
	if vip_banner_last_changed_day == "":
		return 0
	var today: String = get_today_key()
	if vip_banner_last_changed_day > tomorrow_key():
		vip_banner_last_changed_day = today
	var elapsed: int = _days_between_keys(vip_banner_last_changed_day, today)
	return maxi(0, VIP_BANNER_CHANGE_DAYS - elapsed)


func can_change_vip_banner() -> bool:
	return vip and days_until_vip_banner_change() <= 0


func equip_vip_banner(banner_id: String) -> Dictionary:
	if not vip:
		return {"ok": false, "error": "Bu özellik VIP üyeliğe dahildir."}
	if not VIP_BANNERS.has(banner_id):
		return {"ok": false, "error": "Geçersiz bayrak."}
	if banner_id == active_vip_banner:
		return {"ok": false, "error": "Bu bayrak zaten aktif."}
	var left: int = days_until_vip_banner_change()
	if left > 0:
		return {"ok": false, "error": "Bayrağını %d gün sonra değiştirebilirsin.", "days_left": left}
	active_vip_banner = banner_id
	vip_banner_last_changed_day = get_today_key()
	save_game_now()
	state_updated.emit()
	return {"ok": true, "error": ""}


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


## Bedava kaynaktan güçlendirici verir; tür başına FREE_BOOSTER_CAP tavanını aşan kısım altına döner.
## Kaydetmez (çağıran kaydeder). Tavan yüzünden altına dönen miktarı döndürür.
func add_free_booster(booster_id: String, amount: int) -> int:
	if booster_id == "" or amount <= 0:
		return 0
	var cur: int = get_booster_count(booster_id)
	var room: int = maxi(0, FREE_BOOSTER_CAP - cur)
	var given: int = mini(room, amount)
	boosters[booster_id] = cur + given
	var overflow_coins: int = (amount - given) * FREE_BOOSTER_OVERFLOW_COINS
	if overflow_coins > 0:
		coins += overflow_coins
		AnalyticsManager.log_event("economy_flow", {"source": "booster_cap_overflow", "coins": overflow_coins, "booster": booster_id})
	return overflow_coins


func consume_booster(booster_id: String) -> bool:
	var cur: int = get_booster_count(booster_id)
	if cur <= 0:
		return false
	boosters[booster_id] = cur - 1
	save_game()
	state_updated.emit()
	DailyQuests.report("booster", 1)
	return true


## Bedava (reklam) ödülü: en azı olan güçlendiriciden 1 verir, tavan (FREE_BOOSTER_CAP) kurallarına uyar.
## Hepsi tavandaysa taşan kısım altına döner (add_free_booster).
func grant_free_lowest_booster() -> String:
	var best_id: String = "hammer"
	for bid in ["rotate", "refresh"]:
		if get_booster_count(bid) < get_booster_count(best_id):
			best_id = bid
	add_free_booster(best_id, 1)
	save_game()
	state_updated.emit()
	return best_id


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
	if cost < 0 or coins < cost:
		return false
	coins -= cost
	unlocked_themes.append(theme_id)
	active_theme = theme_id
	save_game()
	state_updated.emit()
	return true


func is_skin_unlocked(skin_id: String) -> bool:
	if skin_id == "faceted":
		return true
	return unlocked_skins.has(skin_id)


func unlock_and_equip_skin(skin_id: String, cost: int) -> bool:
	var PL = load("res://scripts/PieceLibrary.gd")
	if is_skin_unlocked(skin_id):
		active_skin = skin_id
		PL.apply_skin(skin_id)
		save_game()
		state_updated.emit()
		return true
	if cost < 0 or coins < cost:
		return false
	coins -= cost
	unlocked_skins.append(skin_id)
	active_skin = skin_id
	PL.apply_skin(skin_id)
	save_game()
	state_updated.emit()
	return true


## Tek seferlik ödül işlemi daha önce uygulanmış mı?
func has_applied_reward(tx_id: String) -> bool:
	return tx_id != "" and applied_reward_txs.has(tx_id)


## Ödülü ve benzersiz işlem kimliğini (tx_id) AYNI kayıtta birlikte uygular.
## Aynı tx_id ikinci kez gelirse hiçbir şey vermez ve false döndürür.
## reward: {"coins": int, "coins_apply_bonus": bool, "booster": String, "booster_amount": int, "theme": String}
## Son apply_reward_once çağrısında tavan yüzünden altına dönen güçlendirici miktarı (ekranda göstermek için).
var last_overflow_coins: int = 0


func apply_reward_once(tx_id: String, reward: Dictionary, save_immediately: bool = true) -> bool:
	last_overflow_coins = 0
	if tx_id == "" or applied_reward_txs.has(tx_id):
		return false
	var coin_amt: int = int(reward.get("coins", 0))
	if coin_amt > 0:
		var apply_bonus: bool = bool(reward.get("coins_apply_bonus", true))
		add_coins(coin_amt, false, apply_bonus)
	var bid: String = str(reward.get("booster", ""))
	var bamt: int = int(reward.get("booster_amount", 1))
	if bid != "" and bamt > 0:
		last_overflow_coins = add_free_booster(bid, bamt)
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
	var base_coin_gain: int = (3 + stars * 2) if first_clear else new_stars * 2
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
			var diff_days: int = (_date_to_epoch_day(get_today_dict()) - _date_to_epoch_day(prev_dict)) if not prev_dict.is_empty() else 0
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
		var full_coin_gain: int = 10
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
	var raw_coins: int = int(floor(lin_s / 500.0 + sqrt(tail_s / 400.0)))
	return clampi(raw_coins, 1, 20)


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
	return clampi(int(floor(float(maxi(0, score)) / 600.0)), 1, 6)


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
	# "10S" gibi kısaltmalar anlaşılmıyordu (Grup 14): gün ve saat açık yazılır.
	if days_left > 0:
		return ThemeManager.localize("%d gün %d sa") % [days_left, hours_left]
	return ThemeManager.localize("%d sa") % maxi(1, hours_left)


func get_month_remaining_label() -> String:
	var d: Dictionary = get_today_dict()
	var day_num: int = clampi(int(d.get("day", 1)), 1, 31)
	var days_left: int = maxi(1, 31 - day_num)
	return ThemeManager.localize("%d gün") % days_left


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


func clan_creation_record() -> int:
	return maxi(best_normal_endless, best_special_endless)


func meets_clan_creation_requirements() -> bool:
	return clan_creation_record() >= CLAN_CREATE_MIN_RECORD and coins >= CLAN_CREATE_MIN_COINS


func owns_clan_logo(id: int) -> bool:
	return id >= 0 and id < CLAN_LOGO_NAMES.size() and (id < FREE_CLAN_LOGOS or owned_clan_logos.has(id))


func buy_clan_logo(id: int) -> bool:
	if id < FREE_CLAN_LOGOS or id >= CLAN_LOGO_NAMES.size() or owns_clan_logo(id) or coins < CLAN_LOGO_PRICE:
		return false
	coins -= CLAN_LOGO_PRICE
	owned_clan_logos.append(id)
	save_game_now()
	state_updated.emit()
	return true


func equip_clan_logo(id: int) -> bool:
	if clan_id != "custom" or not owns_clan_logo(id):
		return false
	clan_rune = id
	save_game_now()
	state_updated.emit()
	return true


func create_clan(new_name: String, pal: String = "jade", rune: int = 0) -> bool:
	if is_in_clan() or not meets_clan_creation_requirements() or not owns_clan_logo(rune):
		return false
	var clean: String = new_name.strip_edges()
	if clean.length() < 2:
		return false
	if clean.length() > 22:
		clean = clean.substr(0, 22)
	_sync_calendar_states()
	coins -= CLAN_CREATE_MIN_COINS
	clan_id = "custom"
	clan_name = clean
	clan_palette = pal
	clan_rune = rune
	clan_weekly_key = get_current_week_id()
	clan_weekly_contribution = maxi(clan_weekly_contribution, weekly_points)
	save_game_now()
	state_updated.emit()
	return true


func join_preset_clan(cid: String) -> bool:
	if is_in_clan():
		return false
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
	_sync_calendar_states()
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
		add_free_booster(b_id, 1)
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


## Grup 13: ertelenmiş kayıt arka plan iş parçacığında yazılır (scripts/AsyncSaveWriter.gd); oyun karesi
## dosya işlemini beklemez. Anlık kayıt (save_game_now), okuma ve uygulama kapanışı önce yazmanın bitmesini bekler.
const AsyncSaveWriter := preload("res://scripts/AsyncSaveWriter.gd")
var async_saves: bool = true
var _writer: RefCounted = null


func _save_writer() -> RefCounted:
	if _writer == null:
		_writer = AsyncSaveWriter.new()
		_writer.on_done = _on_async_save_done
	return _writer


func _on_async_save_done(ok: bool) -> void:
	last_save_ok = ok
	if not ok:
		_on_save_failed()


func _poll_save_writer() -> void:
	if not _save_writer().poll() and is_inside_tree() and get_tree().process_frame.is_connected(_poll_save_writer):
		get_tree().process_frame.disconnect(_poll_save_writer)


func _flush_queued_save() -> void:
	if not _save_queued:
		return
	if not async_saves or not is_inside_tree():
		save_game_now()
		return
	_save_queued = false
	_save_writer().write(SAVE_PATH, _build_save_payload())
	if not get_tree().process_frame.is_connected(_poll_save_writer):
		get_tree().process_frame.connect(_poll_save_writer)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE:
		if _writer != null:
			_writer.join()
		if _save_queued:
			save_game_now()


func _save_now() -> void:
	save_game_now()


## Hemen yazar (testler ve kritik anlar için).
func save_game_now() -> void:
	if _writer != null:
		_writer.join()  # arka planda süren yazma önce bitsin (eski veri yeniyi ezmesin)
	_save_queued = false
	var payload: Dictionary = _build_save_payload()
	var save_ok: bool = SafeSave.write_json(SAVE_PATH, payload)
	last_save_ok = save_ok
	if not save_ok:
		_on_save_failed()


func _build_save_payload() -> Dictionary:
	var payload: Dictionary = {
		"version": 2,
		"unlocked_stage": unlocked_stage,
		"stage_stars": stage_stars,
		"stage_best_scores": stage_best_scores,
		"best_normal_endless": best_normal_endless,
		"best_special_endless": best_special_endless,
		"endless_high_score": maxi(best_normal_endless, best_special_endless),
		"coins": coins,
		"last_seen_unix": maxi(last_seen_unix, int(Time.get_unix_time_from_system())),
		"no_ads": no_ads,
		"vip": vip,
		"vip_wheel_day": vip_wheel_day,
		"daily_wheel_day": daily_wheel_day,
		"install_day_key": install_day_key,
		"purchase_receipts": purchase_receipts,
		"starter_pack_bought": starter_pack_bought,
		"starter_last_shown_key": starter_last_shown_key,
		"boosters": boosters,
		"unlocked_themes": unlocked_themes,
		"active_theme": active_theme,
		"unlocked_skins": unlocked_skins,
		"active_skin": active_skin,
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
		"cohort_demotion_shield_week": cohort_demotion_shield_week,
		"cohort_trial_week": cohort_trial_week,
		"player_title": player_title,
		"week_summary": week_summary,
		"player_callsign": player_callsign,
		"player_name_last_changed_day": player_name_last_changed_day,
		"taken_callsigns": taken_callsigns,
		"friends": friends,
		"active_vip_banner": active_vip_banner,
		"vip_banner_last_changed_day": vip_banner_last_changed_day,
		"clan_id": clan_id,
		"clan_name": clan_name,
		"clan_palette": clan_palette,
		"clan_rune": clan_rune,
		"owned_clan_logos": owned_clan_logos.duplicate(),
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
	return payload


func load_save() -> void:
	if _writer != null:
		_writer.join()
	var parsed: Variant = SafeSave.read_json(SAVE_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	_apply_save_dict(parsed as Dictionary)


func export_cloud_payload() -> Dictionary:
	return _build_save_payload().duplicate(true)


## Buluttan gelen kaydı güvenli biçimde uygular; ücretli haklar (VIP, No Ads, Başlangıç Paketi) korunur.
func import_cloud_payload(data: Dictionary) -> void:
	if data.is_empty():
		return
	var keep_vip: bool = vip
	var keep_no_ads: bool = no_ads
	var keep_starter: bool = starter_pack_bought
	var keep_last_seen: int = last_seen_unix
	_apply_save_dict(data)
	last_seen_unix = maxi(keep_last_seen, last_seen_unix)
	if keep_vip:
		vip = true
		no_ads = true
	elif keep_no_ads:
		no_ads = true
	if keep_starter:
		starter_pack_bought = true
	if ThemeManager.THEMES.has(active_theme):
		ThemeManager.apply_theme(active_theme)
	save_game_now()
	state_updated.emit()


func _apply_save_dict(data: Dictionary) -> void:
	var receipts: Variant = data.get("purchase_receipts", {})
	purchase_receipts = receipts.duplicate() if receipts is Dictionary else {}

	unlocked_stage = clampi(SafeSave.as_int(data, "unlocked_stage", 1), 1, MAX_CAMPAIGN_STAGE)
	var legacy_endless: int = maxi(0, SafeSave.as_int(data, "endless_high_score", 0))
	best_normal_endless = maxi(0, SafeSave.as_int(data, "best_normal_endless", legacy_endless))
	best_special_endless = maxi(0, SafeSave.as_int(data, "best_special_endless", 0))
	endless_high_score = maxi(best_normal_endless, best_special_endless)

	coins = clampi(SafeSave.as_int(data, "coins", 50), 0, MAX_COINS)
	last_seen_unix = maxi(0, SafeSave.as_int(data, "last_seen_unix", 0))
	_rekey_coin_vault()
	no_ads = SafeSave.as_bool(data, "no_ads", false)
	vip = SafeSave.as_bool(data, "vip", false)
	vip_wheel_day = SafeSave.as_str(data, "vip_wheel_day", "")
	daily_wheel_day = SafeSave.as_str(data, "daily_wheel_day", "")
	if vip:
		no_ads = true
	install_day_key = SafeSave.as_str(data, "install_day_key", "")
	starter_pack_bought = SafeSave.as_bool(data, "starter_pack_bought", false)
	starter_last_shown_key = SafeSave.as_str(data, "starter_last_shown_key", "")

	var default_boosters: Dictionary = {"hammer": 2, "rotate": 2, "refresh": 2, "bomb": 1}
	var raw_boosters: Variant = data.get("boosters", {})
	if typeof(raw_boosters) == TYPE_DICTIONARY:
		var bd: Dictionary = raw_boosters
		boosters = {
			"hammer": clampi(SafeSave.as_int(bd, "hammer", 2), 0, MAX_BOOSTER_COUNT),
			"rotate": clampi(SafeSave.as_int(bd, "rotate", 2), 0, MAX_BOOSTER_COUNT),
			"refresh": clampi(SafeSave.as_int(bd, "refresh", 2), 0, MAX_BOOSTER_COUNT),
			"bomb": clampi(SafeSave.as_int(bd, "bomb", 1), 0, MAX_BOOSTER_COUNT)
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

	unlocked_skins = ["faceted"]
	var raw_skins: Variant = data.get("unlocked_skins", ["faceted"])
	if typeof(raw_skins) == TYPE_ARRAY:
		for s in raw_skins:
			if typeof(s) == TYPE_STRING:
				var ss: String = str(s)
				if ss != "" and not unlocked_skins.has(ss):
					unlocked_skins.append(ss)
	var saved_skin: String = SafeSave.as_str(data, "active_skin", "faceted")
	active_skin = saved_skin if is_skin_unlocked(saved_skin) else "faceted"
	var PL_load = load("res://scripts/PieceLibrary.gd")
	PL_load.apply_skin(active_skin)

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
	cohort_demotion_shield_week = SafeSave.as_str(data, "cohort_demotion_shield_week", "")
	cohort_trial_week = SafeSave.as_str(data, "cohort_trial_week", "")
	player_title = SafeSave.as_str(data, "player_title", "")
	var ws: Variant = data.get("week_summary", {})
	week_summary = ws if ws is Dictionary else {}
	player_callsign = SafeSave.as_str(data, "player_callsign", "Mistik Mimar")
	player_name_last_changed_day = SafeSave.as_str(data, "player_name_last_changed_day", "")
	taken_callsigns = []
	var raw_tk: Variant = data.get("taken_callsigns", [])
	if typeof(raw_tk) == TYPE_ARRAY:
		for t in raw_tk:
			if typeof(t) == TYPE_STRING and str(t) != "" and not taken_callsigns.has(str(t)):
				taken_callsigns.append(str(t))
	friends = []
	var raw_fr: Variant = data.get("friends", [])
	if typeof(raw_fr) == TYPE_ARRAY:
		for f in raw_fr:
			if typeof(f) == TYPE_DICTIONARY and friends.size() < MAX_FRIENDS:
				friends.append(f)
	var saved_vb: String = SafeSave.as_str(data, "active_vip_banner", "default")
	active_vip_banner = saved_vb if VIP_BANNERS.has(saved_vb) else "default"
	vip_banner_last_changed_day = SafeSave.as_str(data, "vip_banner_last_changed_day", "")
	clan_id = SafeSave.as_str(data, "clan_id", "")
	clan_name = SafeSave.as_str(data, "clan_name", "")
	clan_palette = SafeSave.as_str(data, "clan_palette", "jade")
	owned_clan_logos.clear()
	var logos: Variant = data.get("owned_clan_logos", [])
	if logos is Array:
		for id in logos:
			if (id is int or id is float) and int(id) >= FREE_CLAN_LOGOS and int(id) < CLAN_LOGO_NAMES.size() and not owned_clan_logos.has(int(id)):
				owned_clan_logos.append(int(id))
	clan_rune = SafeSave.as_int(data, "clan_rune", 0)
	if not owns_clan_logo(clan_rune):
		clan_rune = 0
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
