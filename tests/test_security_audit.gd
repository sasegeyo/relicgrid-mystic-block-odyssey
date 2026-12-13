extends SceneTree
## Siber Güvenlik & Anti-Tamper Test Paketi:
## HMAC-SHA256 kayıt imzası, XOR+Base64 gizleme, tek bayt kurcalama, dosya takası,
## release düz-JSON reddi, RAM gölge kasa (GameGuardian simülasyonu), negatif maliyet
## ve BillingManager sahte SKU / boş jeton saldırılarını doğrular.

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var SafeSaveCls = load("res://scripts/SafeSave.gd")
	var TestModeCls = load("res://scripts/TestMode.gd")
	var GS = root.get_node_or_null("/root/GameState")
	var BM = root.get_node_or_null("/root/BillingManager")

	var p1: String = TestModeCls.p("user://sec_test_save.json")
	var p2: String = TestModeCls.p("user://sec_test_other.json")
	SafeSaveCls.remove(p1)
	SafeSaveCls.remove(p2)

	# 1) Düz metin gizleme: "coins" ve "98765" diskte düz metin görünmez
	_assert(SafeSaveCls.write_json(p1, {"coins": 98765, "vip": true}), "İmzalı kayıt başarıyla yazıldı")
	var raw_txt: String = FileAccess.get_file_as_string(p1)
	_assert(raw_txt.find("98765") == -1 and raw_txt.find("coins") == -1 and raw_txt.find("_sig") != -1, "Kayıt dosyası düz metin altın/vip alanı sızdırmaz ve HMAC _sig taşır")
	var rd_ok: Variant = SafeSaveCls.read_json(p1)
	_assert(rd_ok is Dictionary and int((rd_ok as Dictionary).get("coins", 0)) == 98765, "İmzalı kayıt doğru okunur")

	# 2) Tek bayt kurcalama (HMAC saldırısı) reddedilir
	var parsed_env: Dictionary = JSON.parse_string(raw_txt)
	var b64: String = str(parsed_env["_p"])
	var flipped_ch: String = "A" if b64.substr(0, 1) != "A" else "B"
	parsed_env["_p"] = flipped_ch + b64.substr(1)
	var f_t := FileAccess.open(p1, FileAccess.WRITE)
	f_t.store_string(JSON.stringify(parsed_env))
	f_t.close()
	var rd_tamp: Variant = SafeSaveCls.read_json(p1)
	_assert(rd_tamp == null, "1 bayt kurcalanan imzalı dosya HMAC-SHA256 tarafından reddedildi")

	# 3) Dosya takas (cross-file swap) saldırısı reddedilir
	SafeSaveCls.remove(p1)
	SafeSaveCls.write_json(p1, {"coins": 500})
	var swap_raw: String = FileAccess.get_file_as_string(p1)
	var f_s := FileAccess.open(p2, FileAccess.WRITE)
	f_s.store_string(swap_raw)
	f_s.close()
	_assert(SafeSaveCls.read_json(p2) == null, "Başka dosya adından kopyalanan imzalı kayıt reddedildi")

	# 4) Release sürümünde imzasız düz JSON ({"coins": 999999}) kesinlikle reddedilir
	SafeSaveCls.remove(p1)
	var f_plain := FileAccess.open(p1, FileAccess.WRITE)
	f_plain.store_string('{"coins": 999999, "vip": true}')
	f_plain.close()
	SafeSaveCls._test_strict_release = true
	var rd_plain: Variant = SafeSaveCls.read_json(p1)
	SafeSaveCls._test_strict_release = false
	_assert(rd_plain == null, "Yayın (release) sürümünde imzasız düz JSON altın hilesi reddedildi")

	# 5) RAM Gölge Kasa (GameGuardian bellek değiştirme simülasyonu)
	var prev_coins: int = GS.coins
	GS.memory_tamper_detected = false
	GS.coins = 120
	GS._coins_raw = 999999  # Bellek hilesi simülasyonu
	var read_back: int = GS.coins
	_assert(GS.memory_tamper_detected and read_back == 120, "RAM altın manipülasyonu yakalandı ve güvenli gölge kasaya geri çekildi")
	GS.memory_tamper_detected = false

	# 6) Negatif maliyet ve tek seferde aşırı altın enjeksiyonu engellenir
	GS.coins = 100
	_assert(not GS.unlock_and_equip_theme("obsidian_gold", -5000), "Negatif tema maliyeti ile altın hilesi engellendi")
	_assert(not GS.unlock_and_equip_skin("gold_leaf", -5000), "Negatif kaplama maliyeti ile altın hilesi engellendi")
	_assert(GS.coins == 100, "Reddedilen negatif alımlar bakiyeyi değiştirmedi")
	var granted: int = GS.add_coins(99999999, false, false)
	_assert(granted <= GS.MAX_SINGLE_COIN_GRANT, "Tek seferlik aşırı altın enjeksiyonu tavanla sınırlandı")
	GS.coins = prev_coins

	# 7) BillingManager: sahte SKU ve boş purchase_token saldırısı reddedilir
	var fake_cb_ok: Array = [true]
	BM.purchase_product("free_999999_coins", func(ok: bool) -> void: fake_cb_ok[0] = ok)
	_assert(not bool(fake_cb_ok[0]), "Bilinmeyen/sahte SKU satın alımı reddedildi")
	var prev_vip: bool = GS.vip
	GS.vip = false
	BM._on_purchases_updated([{"sku": BM.SKU_VIP, "purchase_token": "", "purchase_state": 1}])
	_assert(not GS.vip, "Boş purchase_token ile sahte VIP aktivasyonu reddedildi")
	GS.vip = prev_vip

	# 8) Saat geri alma (clock-rollback) ile sonsuz VIP/Günlük Çark & Giriş sömürüsü engellenir
	var prev_last_seen: int = GS.last_seen_unix
	var prev_vip_day: String = GS.vip_wheel_day
	var prev_daily_day: String = GS.daily_wheel_day
	var prev_login_day: String = GS.last_login_reward_key
	GS.vip = true
	GS.vip_wheel_day = "2026-12-20"
	GS.daily_wheel_day = "2026-12-20"
	GS.last_login_reward_key = "2020-01-01"
	# Sistem saatinden 2 gün ileri kaydedilmiş last_seen_unix -> cihaz saati geri alınmış gibi
	GS.last_seen_unix = int(Time.get_unix_time_from_system()) + 2 * 86400
	_assert(GS.is_clock_rolled_back(), "Geri alınmış sistem saati tespit edildi")
	_assert(not GS.is_vip_wheel_available() and GS.vip_wheel_day == "2026-12-20", "Saat geri alınınca VIP çarkı kilitli kalır ve tarihi sıfırlanmaz")
	_assert(not GS.is_daily_wheel_available() and GS.daily_wheel_day == "2026-12-20", "Saat geri alınınca Günlük çark kilitli kalır")
	_assert(not GS.can_claim_daily_login(), "Saat geri alınınca Günlük giriş ödülü verilemez")
	GS.last_seen_unix = prev_last_seen
	GS.vip_wheel_day = prev_vip_day
	GS.daily_wheel_day = prev_daily_day
	GS.last_login_reward_key = prev_login_day
	GS.vip = prev_vip

	SafeSaveCls.remove(p1)
	SafeSaveCls.remove(p2)

	if _failures.is_empty():
		print("ALL SECURITY AUDIT TESTS PASSED")
		quit(0)
	else:
		print("SECURITY AUDIT FAILURES: %d" % _failures.size())
		quit(1)
